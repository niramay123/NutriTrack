import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_client.dart';
import '../../core/database/app_database.dart';
import '../../core/database/local_repositories.dart';
import '../../core/database/screening_draft_store.dart';
import '../../core/security/secure_store.dart';
import '../../core/sync/cloud_backup_service.dart';
import '../../core/sync/http_sync_remote_client.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/utils/duplicate_matcher.dart';
import '../../features/imports/duplicate_review_service.dart';
import '../../features/imports/import_service.dart';
import '../domain/nutritrack_enums.dart';
import '../models/child_registry_models.dart';

/// Root SQLite database provider — overridden in `main.dart` (native file DB)
/// and in tests (`NativeDatabase.memory()`).
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError(
    'appDatabaseProvider must be overridden with an initialized AppDatabase.',
  );
});

final deviceIdProvider = Provider<String>((ref) => 'DEV0-LOCAL');

final localChildrenRepositoryProvider = Provider<LocalChildrenRepository>((ref) {
  return LocalChildrenRepository(
    db: ref.watch(appDatabaseProvider),
    deviceId: ref.watch(deviceIdProvider),
  );
});

final localScreeningRepositoryProvider =
    Provider<LocalScreeningRepository>((ref) {
  return LocalScreeningRepository(
    db: ref.watch(appDatabaseProvider),
    deviceId: ref.watch(deviceIdProvider),
  );
});

final excelImportServiceProvider = Provider<ExcelImportService>((ref) {
  return ExcelImportService(
    db: ref.watch(appDatabaseProvider),
    childrenRepo: ref.watch(localChildrenRepositoryProvider),
    screeningRepo: ref.watch(localScreeningRepositoryProvider),
    deviceId: ref.watch(deviceIdProvider),
  );
});

final duplicateReviewServiceProvider = Provider<DuplicateReviewService>((ref) {
  return DuplicateReviewService(
    db: ref.watch(appDatabaseProvider),
    childrenRepo: ref.watch(localChildrenRepositoryProvider),
    screeningRepo: ref.watch(localScreeningRepositoryProvider),
    deviceId: ref.watch(deviceIdProvider),
  );
});

final pendingDuplicatesProvider =
    FutureProvider<List<DuplicateCandidateDetail>>((ref) {
  ref.watch(registryRevisionProvider);
  return ref.watch(duplicateReviewServiceProvider).listPendingDetails();
});

final screeningDraftStoreProvider = Provider<ScreeningDraftStore>((ref) {
  return ScreeningDraftStore(ref.watch(appDatabaseProvider));
});

class ActiveScreeningDraftNotifier extends Notifier<PersistentScreeningDraft?> {
  @override
  PersistentScreeningDraft? build() => null;

  void setDraft(PersistentScreeningDraft draft) => state = draft;
  void clear() => state = null;
}

final activeScreeningDraftProvider =
    NotifierProvider<ActiveScreeningDraftNotifier, PersistentScreeningDraft?>(
  ActiveScreeningDraftNotifier.new,
);

final pendingSyncCountProvider = FutureProvider<int>((ref) {
  ref.watch(registryRevisionProvider);
  return ref.watch(appDatabaseProvider).syncAndAuditDao.countPending();
});

class LastSavedScreeningSummary {
  const LastSavedScreeningSummary({
    required this.childId,
    required this.childName,
    required this.permanentChildId,
    required this.dateDisplay,
    required this.visitLabel,
    required this.classification,
  });

  final String childId;
  final String childName;
  final String permanentChildId;
  final String dateDisplay;
  final String visitLabel;
  final NutritionalClassification classification;
}

class LastSavedScreeningNotifier extends Notifier<LastSavedScreeningSummary?> {
  @override
  LastSavedScreeningSummary? build() => null;

  void setSummary(LastSavedScreeningSummary summary) => state = summary;
}

final lastSavedScreeningProvider =
    NotifierProvider<LastSavedScreeningNotifier, LastSavedScreeningSummary?>(
  LastSavedScreeningNotifier.new,
);

// --- Phase 6 Follow-up & AWC Context Providers (SQLite-backed) ---

class ActiveAwcIdNotifier extends Notifier<String?> {
  @override
  String? build() => null; // null => auto-picks first available AWC

  void select(String awcId) => state = awcId;
}

final activeAwcIdProvider =
    NotifierProvider<ActiveAwcIdNotifier, String?>(ActiveAwcIdNotifier.new);

class ActiveCycleIdNotifier extends Notifier<String> {
  @override
  String build() => 'cyc-2026-27-v2';

  void select(String cycleId) => state = cycleId;
}

final activeCycleIdProvider =
    NotifierProvider<ActiveCycleIdNotifier, String>(ActiveCycleIdNotifier.new);

final activeAwcProvider = FutureProvider<Location?>((ref) async {
  final awcs = await ref.watch(dbAwcListProvider.future);
  if (awcs.isEmpty) return null;
  final selectedId = ref.watch(activeAwcIdProvider);
  if (selectedId == null) return awcs.first;
  return awcs.firstWhere((a) => a.id == selectedId, orElse: () => awcs.first);
});

class AwcCardStats {
  const AwcCardStats({
    required this.location,
    required this.registeredCount,
    required this.pendingCount,
    required this.completedCount,
    required this.notAvailableCount,
  });

  final Location location;
  final int registeredCount;
  final int pendingCount;
  final int completedCount;
  final int notAvailableCount;
}

final dbAwcStatsListProvider = FutureProvider<List<AwcCardStats>>((ref) async {
  ref.watch(registryRevisionProvider);
  final awcs = await ref.watch(dbAwcListProvider.future);
  final cycleId = ref.watch(activeCycleIdProvider);
  final screeningRepo = ref.watch(localScreeningRepositoryProvider);

  final out = <AwcCardStats>[];
  for (final awc in awcs) {
    final queue = await screeningRepo.loadPrioritisedFollowUpQueue(
      awcId: awc.id,
      cycleId: cycleId,
    );
    final pending = queue
        .where((c) => c.latestOutcome == FollowUpAttendanceOutcome.pending)
        .length;
    final completed = queue
        .where((c) => c.latestOutcome == FollowUpAttendanceOutcome.completed)
        .length;
    final unavailable = queue
        .where((c) =>
            c.latestOutcome != FollowUpAttendanceOutcome.pending &&
            c.latestOutcome != FollowUpAttendanceOutcome.completed)
        .length;
    out.add(
      AwcCardStats(
        location: awc,
        registeredCount: queue.length,
        pendingCount: pending,
        completedCount: completed,
        notAvailableCount: unavailable,
      ),
    );
  }
  return out;
});

final followUpQueueProvider =
    FutureProvider<List<ChildSummaryItem>>((ref) async {
  ref.watch(registryRevisionProvider);
  final awc = await ref.watch(activeAwcProvider.future);
  if (awc == null) return const [];
  final cycleId = ref.watch(activeCycleIdProvider);
  return ref.watch(localScreeningRepositoryProvider).loadPrioritisedFollowUpQueue(
        awcId: awc.id,
        cycleId: cycleId,
      );
});

// --- Phase 8 Sync & Live Home Dashboard Providers (SQLite-backed) ---

const _apiBaseUrl = String.fromEnvironment('NUTRITRACK_API_BASE_URL');

final apiBaseUrlProvider = Provider<String>(
  (ref) => _apiBaseUrl.replaceAll(RegExp(r'/+$'), ''),
);

final secureStoreProvider = Provider<SecureStore>((ref) => SecureStore());

final authClientProvider = Provider<AuthClient>((ref) {
  return AuthClient(
    baseUrl: ref.watch(apiBaseUrlProvider),
    secureStore: ref.watch(secureStoreProvider),
  );
});

final authSessionProvider = FutureProvider<AuthSessionInfo?>((ref) async {
  final store = ref.watch(secureStoreProvider);
  final userId = await store.readSessionUserId();
  if (userId == null || userId.isEmpty) return null;
  final staffId = await store.readSessionStaffId() ?? 'STAFF';
  final fullName = await store.readSessionFullName() ?? staffId;
  final role = await store.readSessionRole() ?? 'FIELD_WORKER';
  return AuthSessionInfo(
    userId: userId,
    staffId: staffId,
    fullName: fullName,
    role: role,
  );
});

final syncRemoteClientProvider = Provider<SyncRemoteClient>((ref) {
  final baseUrl = ref.watch(apiBaseUrlProvider);
  if (baseUrl.isEmpty) {
    return const OfflineUnconfiguredSyncClient();
  }
  return HttpSyncRemoteClient(
    baseUrl: baseUrl,
    secureStore: ref.watch(secureStoreProvider),
    authClient: ref.watch(authClientProvider),
  );
});

final cloudBackupServiceProvider = Provider<CloudBackupService>((ref) {
  return CloudBackupService(
    db: ref.watch(appDatabaseProvider),
    deviceId: ref.watch(deviceIdProvider),
    remote: ref.watch(syncRemoteClientProvider),
  );
});

final syncEngineProvider = Provider<SyncEngine>((ref) {
  return SyncEngine(
    db: ref.watch(appDatabaseProvider),
    remote: ref.watch(syncRemoteClientProvider),
  );
});

final syncStatusProvider = FutureProvider<SyncStatusSnapshot>((ref) {
  ref.watch(registryRevisionProvider);
  return ref.watch(syncEngineProvider).getStatusSnapshot();
});

final connectivityStatusProvider = StreamProvider<bool>((ref) {
  return Connectivity().onConnectivityChanged.map(
        (results) => results.any((r) => r != ConnectivityResult.none),
      );
});

class DashboardKpiSummary {
  const DashboardKpiSummary({
    required this.visitType,
    required this.totalRegisteredChildren,
    required this.totalChildren,
    required this.samCount,
    required this.mamCount,
    required this.normalCount,
    required this.notAssessedCount,
    required this.completedFollowUps,
    required this.pendingFollowUps,
    required this.awcsVisitedCount,
    required this.totalAwcsCount,
    required this.recentChild,
  });

  final String visitType; // 'VISIT_1' | 'VISIT_2'
  final int totalRegisteredChildren;
  final int totalChildren; // unique children screened IN this visit cycle
  final int samCount;
  final int mamCount;
  final int normalCount;
  final int notAssessedCount;
  final int completedFollowUps;
  final int pendingFollowUps;
  final int awcsVisitedCount;
  final int totalAwcsCount;
  final ChildSummaryItem? recentChild;
}

final dbDashboardSummaryProvider =
    FutureProvider<DashboardKpiSummary>((ref) async {
  ref.watch(registryRevisionProvider);
  final rawCycleId = ref.watch(activeCycleIdProvider);
  // Keep Home KPIs strictly 2-visit (VISIT_1 or VISIT_2).
  final isVisit1 = rawCycleId == 'cyc-2026-27-v1';
  final visitType = isVisit1 ? 'VISIT_1' : 'VISIT_2';
  final effectiveCycleId = isVisit1 ? 'cyc-2026-27-v1' : 'cyc-2026-27-v2';

  final children = await ref
      .watch(localChildrenRepositoryProvider)
      .querySummaries(const ChildRegistryFilter());
  final db = ref.watch(appDatabaseProvider);
  final awcs = await db.locationsDao.listByType(LocationType.awc.code);
  final activeIds = children.map((c) => c.id).toSet();

  final visitScreenings = await (db.select(db.screeningRecords)
        ..where((s) =>
            s.isSuperseded.equals(false) & s.visitType.equals(visitType))
        ..orderBy([
          (s) => OrderingTerm.desc(s.screeningDate),
          (s) => OrderingTerm.desc(s.createdAt),
        ]))
      .get();

  final latestClassByChild = <String, NutritionalClassification>{};
  final visitedAwcs = <String>{};
  for (final s in visitScreenings) {
    if (!activeIds.contains(s.childId)) continue;
    visitedAwcs.add(s.awcId);
    latestClassByChild.putIfAbsent(
      s.childId,
      () => NutritionalClassification.fromCode(s.classification),
    );
  }

  var sam = 0, mam = 0, normal = 0, notAssessed = 0;
  for (final cls in latestClassByChild.values) {
    switch (cls) {
      case NutritionalClassification.sam:
        sam++;
      case NutritionalClassification.mam:
        mam++;
      case NutritionalClassification.normal:
        normal++;
      case NutritionalClassification.notAssessed:
        notAssessed++;
    }
  }

  final outcomes = await (db.select(db.followUpOutcomes)
        ..where((f) => f.cycleId.equals(effectiveCycleId)))
      .get();
  final completedIds = {
    ...latestClassByChild.keys,
    ...outcomes
        .where((o) => o.outcome == FollowUpAttendanceOutcome.completed.code)
        .map((o) => o.childId),
  }.intersection(activeIds);
  final completed = completedIds.length;
  final pending = (children.length - completed).clamp(0, children.length);

  final withScreenings = children
      .where((c) => c.lastScreeningDate != null)
      .toList()
    ..sort((a, b) => b.lastScreeningDate!.compareTo(a.lastScreeningDate!));

  return DashboardKpiSummary(
    visitType: visitType,
    totalRegisteredChildren: children.length,
    totalChildren: latestClassByChild.length,
    samCount: sam,
    mamCount: mam,
    normalCount: normal,
    notAssessedCount: notAssessed,
    completedFollowUps: completed,
    pendingFollowUps: pending,
    awcsVisitedCount: visitedAwcs.length,
    totalAwcsCount: awcs.length,
    recentChild: withScreenings.isNotEmpty
        ? withScreenings.first
        : (children.isNotEmpty ? children.first : null),
  );
});

/// Incremented after local DB mutations so FutureProviders watching SQLite
/// refresh immediately without relying on platform-specific stream triggers.
class RegistryRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final registryRevisionProvider =
    NotifierProvider<RegistryRevisionNotifier, int>(
  RegistryRevisionNotifier.new,
);

final dbAwcListProvider = FutureProvider<List<Location>>((ref) {
  ref.watch(registryRevisionProvider);
  return ref.watch(localChildrenRepositoryProvider).listAwcs();
});

class ChildRegistryFilterNotifier extends Notifier<ChildRegistryFilter> {
  @override
  ChildRegistryFilter build() => const ChildRegistryFilter();

  void update(ChildRegistryFilter next) => state = next;
  void reset() => state = const ChildRegistryFilter();
}

final childRegistryFilterProvider =
    NotifierProvider<ChildRegistryFilterNotifier, ChildRegistryFilter>(
  ChildRegistryFilterNotifier.new,
);

final dbChildSummariesProvider =
    FutureProvider<List<ChildSummaryItem>>((ref) {
  ref.watch(registryRevisionProvider);
  final filter = ref.watch(childRegistryFilterProvider);
  return ref.watch(localChildrenRepositoryProvider).querySummaries(filter);
});

final dbChildSearchQueryProvider =
    NotifierProvider<DbChildSearchQueryNotifier, String>(
  DbChildSearchQueryNotifier.new,
);

class DbChildSearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';
  void setQuery(String value) => state = value;
}

final dbChildSearchChipProvider =
    NotifierProvider<DbChildSearchChipNotifier, String>(
  DbChildSearchChipNotifier.new,
);

class DbChildSearchChipNotifier extends Notifier<String> {
  @override
  String build() => 'All';
  void setChip(String value) => state = value;
}

final dbChildSearchResultsProvider =
    FutureProvider<List<ChildSummaryItem>>((ref) {
  ref.watch(registryRevisionProvider);
  final query = ref.watch(dbChildSearchQueryProvider);
  final chip = ref.watch(dbChildSearchChipProvider);
  final filter = ChildRegistryFilter(
    query: query,
    classification: switch (chip) {
      'SAM' => NutritionalClassification.sam,
      'MAM' => NutritionalClassification.mam,
      'Normal' => NutritionalClassification.normal,
      _ => null,
    },
    outcome: chip == 'Pending' ? FollowUpAttendanceOutcome.pending : null,
  );
  return ref.watch(localChildrenRepositoryProvider).querySummaries(filter);
});

final dbChildProfileProvider =
    FutureProvider.family<ChildProfileDetail?, String>((ref, childId) {
  ref.watch(registryRevisionProvider);
  return ref.watch(localChildrenRepositoryProvider).getProfileDetail(childId);
});

class DbRegistrationDraft {
  const DbRegistrationDraft({
    this.displayName = '',
    this.dobRaw = '',
    this.dob,
    this.gender = Gender.unknown,
    this.awcId,
    this.awcName = '',
    this.guardianName = '',
    this.guardianRelation = 'Mother',
    this.guardianContact = '',
  });

  final String displayName;
  final String dobRaw;
  final DateTime? dob;
  final Gender gender;
  final String? awcId;
  final String awcName;
  final String guardianName;
  final String guardianRelation;
  final String guardianContact;

  DbRegistrationDraft copyWith({
    String? displayName,
    String? dobRaw,
    DateTime? dob,
    bool clearDob = false,
    Gender? gender,
    String? awcId,
    String? awcName,
    String? guardianName,
    String? guardianRelation,
    String? guardianContact,
  }) {
    return DbRegistrationDraft(
      displayName: displayName ?? this.displayName,
      dobRaw: dobRaw ?? this.dobRaw,
      dob: clearDob ? null : (dob ?? this.dob),
      gender: gender ?? this.gender,
      awcId: awcId ?? this.awcId,
      awcName: awcName ?? this.awcName,
      guardianName: guardianName ?? this.guardianName,
      guardianRelation: guardianRelation ?? this.guardianRelation,
      guardianContact: guardianContact ?? this.guardianContact,
    );
  }
}

class DbRegistrationDraftNotifier extends Notifier<DbRegistrationDraft> {
  @override
  DbRegistrationDraft build() => const DbRegistrationDraft();

  void update(DbRegistrationDraft next) => state = next;
  void reset() => state = const DbRegistrationDraft();
}

final dbRegistrationDraftProvider =
    NotifierProvider<DbRegistrationDraftNotifier, DbRegistrationDraft>(
  DbRegistrationDraftNotifier.new,
);

final registrationDuplicateCheckProvider =
    FutureProvider<List<DuplicateCandidateResult>>((ref) {
  ref.watch(registryRevisionProvider);
  final draft = ref.watch(dbRegistrationDraftProvider);
  if (draft.displayName.trim().isEmpty) return Future.value(const []);
  return ref.watch(localChildrenRepositoryProvider).findDuplicateCandidates(
        MatchSubject(
          name: draft.displayName,
          dob: draft.dob,
          genderCode: draft.gender.code,
          guardianName:
              draft.guardianName.trim().isEmpty ? null : draft.guardianName,
          guardianContact: draft.guardianContact.trim().isEmpty
              ? null
              : draft.guardianContact,
          awcId: draft.awcId,
          awcNameRaw: draft.awcName.trim().isEmpty ? null : draft.awcName,
        ),
      );
});

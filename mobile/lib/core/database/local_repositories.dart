import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../shared/domain/nutritrack_enums.dart';
import '../../shared/models/child_registry_models.dart';
import '../utils/child_id_generator.dart';
import '../utils/duplicate_matcher.dart';
import '../utils/normaliser.dart';
import '../utils/transition_engine.dart';
import 'app_database.dart';
import 'awc_master_list.dart';

/// Atomic local-first repositories wrapping Drift DAOs.
///
/// Every mutating method runs inside a single SQLite transaction that writes:
/// 1. The domain row(s)
/// 2. An immutable `audit_records` entry
/// 3. A `sync_queue` entry with unique `client_mutation_id` + `idempotency_key`
class LocalChildrenRepository {
  LocalChildrenRepository({
    required this.db,
    required this.deviceId,
    this.uuid = const Uuid(),
  });

  final AppDatabase db;
  final String deviceId;
  final Uuid uuid;

  String get _devicePrefix => ChildIdGenerator.sanitiseDevicePrefix(deviceId);

  Future<Location> ensureAwc({
    required String name,
    String? code,
    String? parentId,
  }) async {
    final trimmed = name.trim();
    final canonical = resolveCanonicalAwc(trimmed);
    if (canonical != null) {
      final master = await db.locationsDao.findById(canonical.id);
      if (master != null) return master;
    }
    final existing = await db.locationsDao.resolveByRawLabel(
      type: LocationType.awc.code,
      rawLabel: trimmed,
      parentId: parentId,
    );
    if (existing != null) return existing;

    final now = DateTime.now().toUtc();
    final id = uuid.v4();
    await db.locationsDao.insertLocation(
      LocationsCompanion.insert(
        id: id,
        code: Value(code?.trim().isEmpty ?? true ? null : code!.trim()),
        type: LocationType.awc.code,
        name: trimmed,
        normalisedName: normaliseLocationForComparison(trimmed),
        parentId: Value(parentId),
        createdAt: now,
        updatedAt: now,
      ),
    );
    return (await db.locationsDao.findById(id))!;
  }

  Future<List<Location>> listAwcs() =>
      db.locationsDao.listByType(LocationType.awc.code);

  Future<Child> registerChild({
    required String displayName,
    required String currentAwcId,
    required DateTime registrationDate,
    RegistrationSource source = RegistrationSource.fieldApp,
    DateTime? dob,
    bool dobIsEstimated = false,
    Gender gender = Gender.unknown,
    String? guardianName,
    String? guardianRelation,
    String? guardianContact,
    String? actorUserId,
    String? actorRole,
  }) async {
    return db.transaction(() async {
      final now = DateTime.now().toUtc();
      final childUuid = uuid.v4();
      final mutationId = uuid.v4();
      final seq = await db.nextSequence('child_id:$_devicePrefix');
      final permanentId = ChildIdGenerator.format(
        devicePrefix: _devicePrefix,
        sequence: seq,
      );
      final cleanName = displayName.trim();
      final normName = normaliseNameForComparison(cleanName);
      final cleanGuardian =
          guardianName?.trim().isEmpty ?? true ? null : guardianName!.trim();
      final normGuardian = cleanGuardian == null
          ? null
          : normaliseNameForComparison(cleanGuardian);
      final cleanContact = guardianContact?.trim().isEmpty ?? true
          ? null
          : normaliseContact(guardianContact!.trim());

      await db.childrenDao.insertChild(
        ChildrenCompanion.insert(
          id: childUuid,
          permanentChildId: permanentId,
          displayName: cleanName,
          normalisedName: normName,
          dob: Value(dob),
          dobIsEstimated: Value(dobIsEstimated),
          gender: Value(gender.code),
          guardianName: Value(cleanGuardian),
          guardianNormalisedName: Value(normGuardian),
          guardianRelation: Value(
            guardianRelation?.trim().isEmpty ?? true
                ? null
                : guardianRelation!.trim(),
          ),
          guardianContact: Value(cleanContact),
          currentAwcId: currentAwcId,
          registrationDate: registrationDate,
          registrationSource: source.code,
          createdBy: Value(actorUserId),
          createdDeviceId: deviceId,
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Register canonical name as alias for unified alias search.
      await db.childrenDao.insertAlias(
        ChildNameAliasesCompanion.insert(
          id: uuid.v4(),
          childId: childUuid,
          aliasName: cleanName,
          normalisedAlias: normName,
          aliasType: AliasType.canonical.code,
          createdBy: Value(actorUserId),
          createdAt: now,
        ),
      );

      await db.childrenDao.insertLocationHistory(
        ChildLocationHistoryCompanion.insert(
          id: uuid.v4(),
          childId: childUuid,
          toAwcId: currentAwcId,
          effectiveDate: registrationDate,
          reason: const Value('Initial registration'),
          recordedBy: Value(actorUserId),
          createdAt: now,
        ),
      );

      await db.syncAndAuditDao.appendAudit(
        AuditRecordsCompanion.insert(
          id: uuid.v4(),
          actorUserId: Value(actorUserId),
          actorRole: Value(actorRole),
          deviceId: deviceId,
          source: 'MOBILE_APP',
          action: 'CHILD_CREATED',
          entityType: 'CHILD',
          entityId: childUuid,
          newValuesJson: Value(jsonEncode({
            'permanentChildId': permanentId,
            'awcId': currentAwcId,
            'registrationSource': source.code,
          })),
          occurredAt: now,
        ),
      );

      final awcRow = await db.locationsDao.findById(currentAwcId);
      await db.syncAndAuditDao.enqueueSync(
        SyncQueueCompanion.insert(
          id: uuid.v4(),
          clientMutationId: mutationId,
          deviceId: deviceId,
          userId: Value(actorUserId),
          entityType: 'CHILD',
          entityId: childUuid,
          operationType: SyncOperationType.create.code,
          payloadJson: jsonEncode({
            'id': childUuid,
            'permanentChildId': permanentId,
            'displayName': cleanName,
            'dob': dob?.toIso8601String().substring(0, 10),
            'dobIsEstimated': dobIsEstimated,
            'gender': gender.code,
            'guardianName': cleanGuardian,
            'guardianRelation': guardianRelation?.trim().isEmpty ?? true
                ? null
                : guardianRelation!.trim(),
            'guardianContact': cleanContact,
            'currentAwcId': currentAwcId,
            'awcName': awcRow?.name,
            'registrationDate': registrationDate.toIso8601String().substring(0, 10),
            'registrationSource': source.code,
          }),
          idempotencyKey: mutationId,
          syncState: SyncQueueState.pending.code,
          createdAt: now,
          updatedAt: now,
        ),
      );

      return (await db.childrenDao.findById(childUuid))!;
    });
  }

  /// Controlled basic-info correction using optimistic version locking.
  Future<Child> updateBasicInfo({
    required String childId,
    required int expectedVersion,
    required String displayName,
    required String reason,
    DateTime? dob,
    Gender? gender,
    String? guardianName,
    String? guardianRelation,
    String? guardianContact,
    String? actorUserId,
    String? actorRole,
  }) async {
    if (reason.trim().isEmpty) {
      throw ArgumentError.value(reason, 'reason', 'Correction reason required');
    }
    return db.transaction(() async {
      final existing = await db.childrenDao.findById(childId);
      if (existing == null) {
        throw StateError('Child not found: $childId');
      }
      final now = DateTime.now().toUtc();
      final cleanName = displayName.trim();
      final normName = normaliseNameForComparison(cleanName);
      final cleanGuardian =
          guardianName?.trim().isEmpty ?? true ? null : guardianName!.trim();
      final cleanContact = guardianContact?.trim().isEmpty ?? true
          ? null
          : normaliseContact(guardianContact!.trim());

      final updatedRows = await db.childrenDao.updateChildBasicInfo(
        id: childId,
        expectedVersion: expectedVersion,
        update: ChildrenCompanion(
          displayName: Value(cleanName),
          normalisedName: Value(normName),
          dob: Value(dob ?? existing.dob),
          gender: Value((gender ?? Gender.fromCode(existing.gender)).code),
          guardianName: Value(cleanGuardian ?? existing.guardianName),
          guardianNormalisedName: Value(
            cleanGuardian == null
                ? existing.guardianNormalisedName
                : normaliseNameForComparison(cleanGuardian),
          ),
          guardianRelation: Value(
            guardianRelation?.trim().isEmpty ?? true
                ? existing.guardianRelation
                : guardianRelation!.trim(),
          ),
          guardianContact: Value(cleanContact ?? existing.guardianContact),
          version: Value(expectedVersion + 1),
          updatedAt: Value(now),
        ),
      );
      if (updatedRows != 1) {
        throw StateError(
          'Version conflict updating child $childId (expected $expectedVersion)',
        );
      }

      // Keep old spelling searchable as an alias if name changed.
      if (existing.normalisedName != normName) {
        await db.childrenDao.insertAlias(
          ChildNameAliasesCompanion.insert(
            id: uuid.v4(),
            childId: childId,
            aliasName: cleanName,
            normalisedAlias: normName,
            aliasType: AliasType.manual.code,
            createdBy: Value(actorUserId),
            createdAt: now,
          ),
        );
      }

      final mutationId = uuid.v4();
      await db.syncAndAuditDao.appendAudit(
        AuditRecordsCompanion.insert(
          id: uuid.v4(),
          actorUserId: Value(actorUserId),
          actorRole: Value(actorRole),
          deviceId: deviceId,
          source: 'MOBILE_APP',
          action: 'CHILD_UPDATED',
          entityType: 'CHILD',
          entityId: childId,
          previousValuesJson: Value(jsonEncode({
            'version': existing.version,
            'gender': existing.gender,
          })),
          newValuesJson: Value(jsonEncode({
            'version': expectedVersion + 1,
            'gender': (gender ?? Gender.fromCode(existing.gender)).code,
          })),
          reason: Value(reason.trim()),
          occurredAt: now,
        ),
      );

      await db.syncAndAuditDao.enqueueSync(
        SyncQueueCompanion.insert(
          id: uuid.v4(),
          clientMutationId: mutationId,
          deviceId: deviceId,
          userId: Value(actorUserId),
          entityType: 'CHILD',
          entityId: childId,
          operationType: SyncOperationType.update.code,
          payloadJson: jsonEncode({
            'id': childId,
            'expectedVersion': expectedVersion,
            'displayName': cleanName,
            'dob': (dob ?? existing.dob)?.toIso8601String().substring(0, 10),
            'gender': (gender ?? Gender.fromCode(existing.gender)).code,
            'guardianName': cleanGuardian ?? existing.guardianName,
            'guardianRelation': guardianRelation?.trim().isEmpty ?? true
                ? existing.guardianRelation
                : guardianRelation!.trim(),
            'guardianContact': cleanContact ?? existing.guardianContact,
            'reason': reason.trim(),
          }),
          idempotencyKey: mutationId,
          syncState: SyncQueueState.pending.code,
          createdAt: now,
          updatedAt: now,
        ),
      );

      return (await db.childrenDao.findById(childId))!;
    });
  }

  /// Soft archive (never deletes child or screening history!).
  Future<void> setArchived({
    required String childId,
    required bool archived,
    required String reason,
    String? actorUserId,
    String? actorRole,
  }) async {
    if (reason.trim().isEmpty) {
      throw ArgumentError.value(reason, 'reason', 'Reason is required');
    }
    await db.transaction(() async {
      final existing = await db.childrenDao.findById(childId);
      if (existing == null) throw StateError('Child not found: $childId');
      final now = DateTime.now().toUtc();
      await (db.update(db.children)..where((c) => c.id.equals(childId))).write(
        ChildrenCompanion(
          isArchived: Value(archived),
          archivedAt: Value(archived ? now : null),
          archivedBy: Value(archived ? actorUserId : null),
          archiveReason: Value(archived ? reason.trim() : null),
          version: Value(existing.version + 1),
          updatedAt: Value(now),
        ),
      );

      final mutationId = uuid.v4();
      await db.syncAndAuditDao.appendAudit(
        AuditRecordsCompanion.insert(
          id: uuid.v4(),
          actorUserId: Value(actorUserId),
          actorRole: Value(actorRole),
          deviceId: deviceId,
          source: 'MOBILE_APP',
          action: archived ? 'CHILD_ARCHIVED' : 'CHILD_RESTORED',
          entityType: 'CHILD',
          entityId: childId,
          reason: Value(reason.trim()),
          occurredAt: now,
        ),
      );
      await db.syncAndAuditDao.enqueueSync(
        SyncQueueCompanion.insert(
          id: uuid.v4(),
          clientMutationId: mutationId,
          deviceId: deviceId,
          userId: Value(actorUserId),
          entityType: 'CHILD',
          entityId: childId,
          operationType: (archived
                  ? SyncOperationType.archive
                  : SyncOperationType.restore)
              .code,
          payloadJson: jsonEncode({
            'id': childId,
            'archived': archived,
            'reason': reason.trim(),
          }),
          idempotencyKey: mutationId,
          syncState: SyncQueueState.pending.code,
          createdAt: now,
          updatedAt: now,
        ),
      );
    });
  }

  Future<void> addAlias({
    required String childId,
    required String aliasName,
    required AliasType type,
    String? sourceImportRowId,
    String? actorUserId,
    String? actorRole,
  }) async {
    await db.transaction(() async {
      final now = DateTime.now().toUtc();
      await db.childrenDao.insertAlias(
        ChildNameAliasesCompanion.insert(
          id: uuid.v4(),
          childId: childId,
          aliasName: aliasName.trim(),
          normalisedAlias: normaliseNameForComparison(aliasName),
          aliasType: type.code,
          sourceImportRowId: Value(sourceImportRowId),
          createdBy: Value(actorUserId),
          createdAt: now,
        ),
      );
      await db.syncAndAuditDao.appendAudit(
        AuditRecordsCompanion.insert(
          id: uuid.v4(),
          actorUserId: Value(actorUserId),
          actorRole: Value(actorRole),
          deviceId: deviceId,
          source: 'MOBILE_APP',
          action: 'CHILD_ALIAS_ADDED',
          entityType: 'CHILD',
          entityId: childId,
          newValuesJson: Value(jsonEncode({'aliasType': type.code})),
          occurredAt: now,
        ),
      );
    });
  }

  /// Runs the pure multi-signal DuplicateMatcher against all non-merged
  /// children in SQLite during registration (never auto-merges!).
  Future<List<DuplicateCandidateResult>> findDuplicateCandidates(
    MatchSubject source, {
    DuplicateMatcher matcher = const DuplicateMatcher(),
  }) async {
    final rows = await (db.select(db.children)
          ..where((c) => c.mergedIntoChildId.isNull()))
        .get();
    final awcs = {for (final l in await listAwcs()) l.id: l};
    final targets = <ExistingMatchTarget>[];
    for (final c in rows) {
      final aliases = await db.childrenDao.listAliasesForChild(c.id);
      final latest = await db.screeningDao.getLatestActiveForChild(c.id);
      final awc = awcs[c.currentAwcId];
      targets.add(
        ExistingMatchTarget(
          childId: c.id,
          permanentChildId: c.permanentChildId,
          displayName: c.displayName,
          awcLabel: awc?.name,
          latestClassification: latest?.classification,
          subject: MatchSubject(
            name: c.displayName,
            aliases: aliases.map((a) => a.aliasName).toList(),
            dob: c.dob,
            genderCode: c.gender,
            guardianName: c.guardianName,
            guardianContact: c.guardianContact,
            awcId: c.currentAwcId,
            awcNameRaw: awc?.name,
          ),
        ),
      );
    }
    return matcher.findCandidates(source: source, existingTargets: targets);
  }

  /// Combinable offline registry query returning child summaries hydrated with
  /// latest/previous screenings, outcome, referral flag, and aliases.
  Future<List<ChildSummaryItem>> querySummaries(
    ChildRegistryFilter filter,
  ) async {
    final matchedChildren = await db.childrenDao.searchOffline(
      filter.query,
      awcId: filter.awcId,
      includeArchived: filter.includeArchived,
    );
    final locations = {
      for (final l in await db.select(db.locations).get()) l.id: l,
    };

    final items = <ChildSummaryItem>[];
    for (final c in matchedChildren) {
      if (filter.gender != null && c.gender != filter.gender!.code) continue;

      final history = await db.screeningDao.listHistoryForChild(c.id);
      final latest = history.isNotEmpty ? history.first : null;
      final prev = history.length > 1 ? history[1] : null;
      final currentClass = latest == null
          ? NutritionalClassification.notAssessed
          : NutritionalClassification.fromCode(latest.classification);

      if (filter.classification != null &&
          currentClass != filter.classification) {
        continue;
      }

      final outcomes = await (db.select(db.followUpOutcomes)
            ..where((o) => o.childId.equals(c.id))
            ..orderBy([(o) => OrderingTerm.desc(o.updatedAt)])
            ..limit(1))
          .get();
      final latestOutcome = outcomes.isEmpty
          ? FollowUpAttendanceOutcome.pending
          : FollowUpAttendanceOutcome.values.firstWhere(
              (e) => e.code == outcomes.first.outcome,
              orElse: () => FollowUpAttendanceOutcome.pending,
            );
      if (filter.outcome != null && latestOutcome != filter.outcome) continue;

      if (filter.transitionCategory != null) {
        if (latest == null) continue;
        final tr = await (db.select(db.statusTransitions)
              ..where((t) => t.currentScreeningId.equals(latest.id)))
            .getSingleOrNull();
        if (tr == null ||
            tr.transitionCategory != filter.transitionCategory!.code) {
          continue;
        }
      }

      var hasReferral = false;
      if (latest != null) {
        final refs = await db.screeningDao.listReferrals(latest.id);
        hasReferral = refs.any((r) =>
            r.isReferred == 'YES' ||
            (r.referredLocationRaw?.trim().isNotEmpty ?? false));
      }
      if (filter.onlyReferred && !hasReferral) continue;

      final aliases = await db.childrenDao.listAliasesForChild(c.id);
      final awc = locations[c.currentAwcId];

      items.add(
        ChildSummaryItem(
          id: c.id,
          permanentChildId: c.permanentChildId,
          displayName: c.displayName,
          dob: c.dob,
          gender: Gender.fromCode(c.gender),
          guardianName: c.guardianName,
          awcId: c.currentAwcId,
          awcCode: awc?.code,
          awcName: awc?.name ?? 'Unknown AWC',
          currentClassification: currentClass,
          previousClassification: prev == null
              ? null
              : NutritionalClassification.fromCode(prev.classification),
          lastScreeningDate: latest?.screeningDate,
          lastScreeningMonthLabel: latest?.screeningDatePrecision == 'MONTH'
              ? latest?.screeningMonthLabel
              : null,
          latestOutcome: latestOutcome,
          isArchived: c.isArchived,
          hasReferral: hasReferral,
          aliases: aliases.map((a) => a.aliasName).toList(),
        ),
      );
    }

    items.sort((a, b) => filter.sortAscending
        ? a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase())
        : b.displayName.toLowerCase().compareTo(a.displayName.toLowerCase()));
    return items;
  }

  Future<ChildProfileDetail?> getProfileDetail(String childId) async {
    final child = await db.childrenDao.findById(childId);
    if (child == null) return null;

    final locations = {
      for (final l in await db.select(db.locations).get()) l.id: l,
    };
    final awc = locations[child.currentAwcId];
    final breadcrumbParts = <String>[];
    var cursor = awc;
    while (cursor != null) {
      breadcrumbParts.add(cursor.name);
      cursor = cursor.parentId == null ? null : locations[cursor.parentId];
    }
    final breadcrumb = breadcrumbParts.reversed.join(' › ');

    final aliases = await db.childrenDao.listAliasesForChild(child.id);
    final rawScreenings = await db.screeningDao.listHistoryForChild(child.id);

    final history = <ScreeningHistoryItem>[];
    for (final s in rawScreenings) {
      final treats = await db.screeningDao.listTreatments(s.id);
      final refs = await db.screeningDao.listReferrals(s.id);
      final treatText = treats
          .map((t) => t.description?.trim().isNotEmpty == true
              ? t.description!.trim()
              : (t.treatmentGiven == 'YES' ? 'Treatment given' : ''))
          .where((v) => v.isNotEmpty)
          .join(', ');
      final refText = refs
          .map((r) => r.referredLocationRaw?.trim().isNotEmpty == true
              ? r.referredLocationRaw!.trim()
              : (r.isReferred == 'YES' ? 'Referred' : ''))
          .where((v) => v.isNotEmpty)
          .join(', ');
      final tr = await (db.select(db.statusTransitions)
            ..where((t) => t.currentScreeningId.equals(s.id)))
          .getSingleOrNull();
      final trCategory = tr == null
          ? null
          : StatusTransitionCategory.values.firstWhere(
              (e) => e.code == tr.transitionCategory,
              orElse: () => StatusTransitionCategory.nonComparable,
            );
      history.add(
        ScreeningHistoryItem(
          id: s.id,
          screeningDate: s.screeningDate,
          screeningDatePrecision: s.screeningDatePrecision,
          screeningMonthLabel: s.screeningMonthLabel,
          screeningYear: s.screeningYear,
          visitType: s.visitType,
          classification: NutritionalClassification.fromCode(s.classification),
          awcName: locations[s.awcId]?.name ?? 'Unknown AWC',
          weightKg: s.weightKg,
          heightCm: s.heightCm,
          muacCm: s.muacCm,
          headCircumferenceCm: s.headCircumferenceCm,
          sdScoreRaw: s.sdScoreRaw,
          oedemaCode: s.bilateralPittingOedema,
          immunizationCode: s.immunizationStatus,
          defectsCode: s.defectsAtBirthCode,
          deficienciesCode: s.deficienciesCode,
          diseasesCode: s.diseasesCode,
          delaysCode: s.developmentalDelaysCode,
          otherObservations: s.otherObservations,
          isReferredCode:
              refs.isNotEmpty ? refs.first.isReferred : TriStateFlag.unknown.code,
          feedbackStatus: refs.isNotEmpty ? refs.first.feedbackStatus : null,
          treatmentSummary: treatText.isEmpty ? null : treatText,
          referralSummary: refText.isEmpty ? null : refText,
          remarks: s.remarks,
          correctionReason: s.correctionReason,
          sourceType: s.sourceType,
          transitionCode: tr?.transitionCode,
          transitionCategory: trCategory,
        ),
      );
    }

    final rawOutcomes = await (db.select(db.followUpOutcomes)
          ..where((o) => o.childId.equals(child.id))
          ..orderBy([(o) => OrderingTerm.desc(o.outcomeDate)]))
        .get();
    final visitOutcomes = [
      for (final o in rawOutcomes)
        FollowUpOutcomeRecordItem(
          id: o.id,
          cycleId: o.cycleId,
          visitType: o.cycleId.endsWith('-v1')
              ? ScreeningCycleType.visit1.code
              : (o.cycleId.endsWith('-v2')
                  ? ScreeningCycleType.visit2.code
                  : ScreeningCycleType.additional.code),
          outcome: FollowUpAttendanceOutcome.fromCode(o.outcome),
          outcomeDate: o.outcomeDate,
          notes: o.notes,
        ),
    ];

    return ChildProfileDetail(
      id: child.id,
      permanentChildId: child.permanentChildId,
      displayName: child.displayName,
      dob: child.dob,
      dobIsEstimated: child.dobIsEstimated,
      gender: Gender.fromCode(child.gender),
      guardianName: child.guardianName,
      guardianRelation: child.guardianRelation,
      guardianContact: child.guardianContact,
      currentAwcId: child.currentAwcId,
      currentAwcCode: awc?.code,
      currentAwcName: awc?.name ?? 'Unknown AWC',
      locationBreadcrumb: breadcrumb.isEmpty ? 'Unknown AWC' : breadcrumb,
      registrationDate: child.registrationDate,
      registrationSource: child.registrationSource,
      isArchived: child.isArchived,
      archiveReason: child.archiveReason,
      version: child.version,
      aliases: aliases.map((a) => a.aliasName).toList(),
      screenings: history,
      visitOutcomes: visitOutcomes,
    );
  }

  Future<List<Child>> search(String query, {String? awcId}) =>
      db.childrenDao.searchOffline(query, awcId: awcId);

  Future<Child?> findByPermanentId(String permanentId) =>
      db.childrenDao.findByPermanentId(permanentId);

  /// Transfers a child to a new AWC without losing permanent ID or historical
  /// screening `awc_id` snapshots (ADR-011).
  Future<Child> transferChildAwc({
    required String childId,
    required String toAwcId,
    required DateTime effectiveDate,
    String? reason,
    String? actorUserId,
    String? actorRole,
  }) async {
    return db.transaction(() async {
      final existing = await db.childrenDao.findById(childId);
      if (existing == null) throw StateError('Child not found: $childId');
      final now = DateTime.now().toUtc();
      final fromAwcId = existing.currentAwcId;

      await db.childrenDao.insertLocationHistory(
        ChildLocationHistoryCompanion.insert(
          id: uuid.v4(),
          childId: childId,
          fromAwcId: Value(fromAwcId),
          toAwcId: toAwcId,
          effectiveDate: effectiveDate,
          reason: Value(
            reason?.trim().isEmpty ?? true ? 'AWC transfer' : reason!.trim(),
          ),
          recordedBy: Value(actorUserId),
          createdAt: now,
        ),
      );

      await (db.update(db.children)..where((c) => c.id.equals(childId))).write(
        ChildrenCompanion(
          currentAwcId: Value(toAwcId),
          version: Value(existing.version + 1),
          updatedAt: Value(now),
        ),
      );

      final mutationId = uuid.v4();
      await db.syncAndAuditDao.appendAudit(
        AuditRecordsCompanion.insert(
          id: uuid.v4(),
          actorUserId: Value(actorUserId),
          actorRole: Value(actorRole),
          deviceId: deviceId,
          source: 'MOBILE_APP',
          action: 'CHILD_TRANSFERRED_AWC',
          entityType: 'CHILD',
          entityId: childId,
          previousValuesJson: Value(jsonEncode({'awcId': fromAwcId})),
          newValuesJson: Value(jsonEncode({'awcId': toAwcId})),
          reason: Value(reason?.trim()),
          occurredAt: now,
        ),
      );
      final destAwc = await db.locationsDao.findById(toAwcId);
      await db.syncAndAuditDao.enqueueSync(
        SyncQueueCompanion.insert(
          id: uuid.v4(),
          clientMutationId: mutationId,
          deviceId: deviceId,
          userId: Value(actorUserId),
          entityType: 'CHILD',
          entityId: childId,
          operationType: SyncOperationType.transfer.code,
          payloadJson: jsonEncode({
            'id': childId,
            'fromAwcId': fromAwcId,
            'toAwcId': toAwcId,
            'toAwcName': destAwc?.name,
            'effectiveDate': effectiveDate.toIso8601String().substring(0, 10),
            'reason': reason?.trim().isEmpty ?? true ? 'AWC transfer' : reason!.trim(),
          }),
          idempotencyKey: mutationId,
          syncState: SyncQueueState.pending.code,
          createdAt: now,
          updatedAt: now,
        ),
      );
      return (await db.childrenDao.findById(childId))!;
    });
  }
}

class LocalScreeningRepository {
  LocalScreeningRepository({
    required this.db,
    required this.deviceId,
    this.uuid = const Uuid(),
  });

  final AppDatabase db;
  final String deviceId;
  final Uuid uuid;

  /// Appends a brand-new screening record. Never overwrites prior screenings.
  Future<ScreeningRecord> addScreening({
    required String childId,
    required String awcId,
    required String cycleId,
    required String screeningYear,
    required ScreeningCycleType visitType,
    required DateTime screeningDate,
    required NutritionalClassification classification,
    String screeningDatePrecision = 'DAY',
    String? screeningMonthLabel,
    ScreeningSourceType sourceType = ScreeningSourceType.fieldApp,
    String? reportedAgeRaw,
    double? heightCm,
    double? weightKg,
    double? muacCm,
    double? headCircumferenceCm,
    String? sdScoreRaw,
    TriStateFlag bilateralPittingOedema = TriStateFlag.unknown,
    TriStateFlag immunizationStatus = TriStateFlag.unknown,
    String? defectsAtBirthCode,
    String? deficienciesCode,
    String? diseasesCode,
    String? developmentalDelaysCode,
    String? otherObservations,
    String? remarks,
    TriStateFlag? treatmentGiven,
    String? treatmentDescription,
    TriStateFlag? isReferred,
    String? referredLocationRaw,
    String? feedbackStatus,
    String? sourceImportRowId,
    String? clientMutationId,
    String? actorUserId,
    String? actorRole,
  }) async {
    return db.transaction(() async {
      final now = DateTime.now().toUtc();
      final screeningId = uuid.v4();
      final mutationId = clientMutationId ?? uuid.v4();

      // Fetch previous active screening strictly BEFORE inserting the new row
      // so we can record an immutable StatusTransition link without altering
      // either screening record.
      final priorActive = await db.screeningDao.getLatestActiveForChild(childId);

      await db.screeningDao.insertScreening(
        ScreeningRecordsCompanion.insert(
          id: screeningId,
          childId: childId,
          awcId: awcId,
          cycleId: cycleId,
          screeningYear: screeningYear,
          visitType: visitType.code,
          screeningDate: screeningDate,
          screeningDatePrecision: Value(screeningDatePrecision),
          screeningMonthLabel: Value(screeningMonthLabel),
          reportedAgeRaw: Value(reportedAgeRaw),
          heightCm: Value(heightCm),
          weightKg: Value(weightKg),
          muacCm: Value(muacCm),
          headCircumferenceCm: Value(headCircumferenceCm),
          sdScoreRaw: Value(sdScoreRaw),
          bilateralPittingOedema: Value(bilateralPittingOedema.code),
          classification: classification.code,
          classificationConfirmedBy: Value(actorUserId),
          classificationConfirmedAt: Value(now),
          immunizationStatus: Value(immunizationStatus.code),
          defectsAtBirthCode: Value(defectsAtBirthCode),
          deficienciesCode: Value(deficienciesCode),
          diseasesCode: Value(diseasesCode),
          developmentalDelaysCode: Value(developmentalDelaysCode),
          otherObservations: Value(otherObservations),
          remarks: Value(remarks),
          sourceType: sourceType.code,
          sourceImportRowId: Value(sourceImportRowId),
          clientMutationId: mutationId,
          createdBy: Value(actorUserId),
          createdDeviceId: deviceId,
          createdAt: now,
        ),
      );

      final prevClass = priorActive == null
          ? null
          : NutritionalClassification.fromCode(priorActive.classification);
      final transition = StatusTransitionEngine.compute(
        previous: prevClass,
        current: classification,
      );
      await db.screeningDao.insertTransition(
        StatusTransitionsCompanion.insert(
          id: uuid.v4(),
          childId: childId,
          previousScreeningId: Value(priorActive?.id),
          currentScreeningId: screeningId,
          previousClassification: Value(prevClass?.code),
          currentClassification: classification.code,
          transitionCode: transition.transitionCode,
          transitionCategory: transition.category.code,
          computedAt: now,
        ),
      );

      final hasTreatment = (treatmentGiven != null &&
              treatmentGiven != TriStateFlag.unknown) ||
          (treatmentDescription?.trim().isNotEmpty ?? false);
      if (hasTreatment) {
        await db.screeningDao.insertTreatment(
          TreatmentRecordsCompanion.insert(
            id: uuid.v4(),
            screeningRecordId: screeningId,
            treatmentGiven: Value(
              (treatmentGiven ?? TriStateFlag.yes).code,
            ),
            description: Value(
              treatmentDescription?.trim().isEmpty ?? true
                  ? null
                  : treatmentDescription!.trim(),
            ),
            createdBy: Value(actorUserId),
            createdAt: now,
          ),
        );
      }

      final hasReferral =
          (isReferred != null && isReferred != TriStateFlag.unknown) ||
              (referredLocationRaw?.trim().isNotEmpty ?? false) ||
              (feedbackStatus?.trim().isNotEmpty ?? false);
      if (hasReferral) {
        final locClean = referredLocationRaw?.trim().isEmpty ?? true
            ? null
            : referredLocationRaw!.trim();
        await db.screeningDao.insertReferral(
          ReferralRecordsCompanion.insert(
            id: uuid.v4(),
            screeningRecordId: screeningId,
            isReferred: Value(
              (isReferred ??
                      (locClean != null
                          ? TriStateFlag.yes
                          : TriStateFlag.unknown))
                  .code,
            ),
            referredLocationRaw: Value(locClean),
            referredFacilityNormalised: Value(
              locClean == null ? null : normaliseNameForComparison(locClean),
            ),
            feedbackStatus: Value(
              feedbackStatus?.trim().isEmpty ?? true
                  ? null
                  : feedbackStatus!.trim(),
            ),
            createdBy: Value(actorUserId),
            createdAt: now,
          ),
        );
      }

      // Update attendance outcome for the cycle (strictly separate from classification).
      await db.screeningDao.upsertFollowUpOutcome(
        FollowUpOutcomesCompanion.insert(
          id: uuid.v4(),
          childId: childId,
          awcId: awcId,
          cycleId: cycleId,
          outcome: FollowUpAttendanceOutcome.completed.code,
          screeningRecordId: Value(screeningId),
          outcomeDate: screeningDate,
          recordedBy: Value(actorUserId),
          updatedAt: now,
        ),
      );

      await db.syncAndAuditDao.appendAudit(
        AuditRecordsCompanion.insert(
          id: uuid.v4(),
          actorUserId: Value(actorUserId),
          actorRole: Value(actorRole),
          deviceId: deviceId,
          source: 'MOBILE_APP',
          action: 'SCREENING_CREATED',
          entityType: 'SCREENING',
          entityId: screeningId,
          newValuesJson: Value(jsonEncode({
            'childId': childId,
            'cycleId': cycleId,
            'classification': classification.code,
            'sourceType': sourceType.code,
          })),
          occurredAt: now,
        ),
      );

      final scrAwc = await db.locationsDao.findById(awcId);
      await db.syncAndAuditDao.enqueueSync(
        SyncQueueCompanion.insert(
          id: uuid.v4(),
          clientMutationId: mutationId,
          deviceId: deviceId,
          userId: Value(actorUserId),
          entityType: 'SCREENING',
          entityId: screeningId,
          operationType: SyncOperationType.create.code,
          payloadJson: jsonEncode({
            'id': screeningId,
            'childId': childId,
            'awcId': awcId,
            'awcName': scrAwc?.name,
            'cycleId': cycleId,
            'screeningYear': screeningYear,
            'visitType': visitType.code,
            'screeningDate': screeningDate.toIso8601String().substring(0, 10),
            'screeningDatePrecision': screeningDatePrecision,
            'screeningMonthLabel': screeningMonthLabel,
            'reportedAgeRaw': reportedAgeRaw,
            'heightCm': heightCm,
            'weightKg': weightKg,
            'muacCm': muacCm,
            'headCircumferenceCm': headCircumferenceCm,
            'sdScoreRaw': sdScoreRaw,
            'bilateralPittingOedema': bilateralPittingOedema.code,
            'classification': classification.code,
            'immunizationStatus': immunizationStatus.code,
            'defectsAtBirthCode': defectsAtBirthCode,
            'deficienciesCode': deficienciesCode,
            'diseasesCode': diseasesCode,
            'developmentalDelaysCode': developmentalDelaysCode,
            'otherObservations': otherObservations,
            'remarks': remarks,
            'sourceType': sourceType.code,
            if (treatmentGiven != null) 'treatmentGiven': treatmentGiven.code,
            'treatmentDescription': treatmentDescription,
            if (isReferred != null) 'isReferred': isReferred.code,
            'referredLocationRaw': referredLocationRaw,
            'feedbackStatus': feedbackStatus,
          }),
          idempotencyKey: mutationId,
          syncState: SyncQueueState.pending.code,
          createdAt: now,
          updatedAt: now,
        ),
      );

      return (await db.screeningDao.findById(screeningId))!;
    });
  }

  /// Controlled audited correction: preserves the original record intact,
  /// inserts a new superseding row with updated fields, updates referral/outcome
  /// links, recomputes transitions chronologically, and logs the reason.
  Future<ScreeningRecord> correctScreening({
    required String originalScreeningId,
    required NutritionalClassification classification,
    required String reason,
    DateTime? screeningDate,
    String? screeningDatePrecision,
    String? screeningMonthLabel,
    bool clearMonthLabel = false,
    ScreeningCycleType? visitType,
    double? heightCm,
    double? weightKg,
    double? muacCm,
    double? headCircumferenceCm,
    String? sdScoreRaw,
    TriStateFlag? bilateralPittingOedema,
    TriStateFlag? immunizationStatus,
    String? defectsAtBirthCode,
    String? deficienciesCode,
    String? diseasesCode,
    String? developmentalDelaysCode,
    String? otherObservations,
    String? remarks,
    TriStateFlag? isReferred,
    String? referredLocationRaw,
    String? feedbackStatus,
    String? actorUserId,
    String? actorRole,
  }) async {
    if (reason.trim().isEmpty) {
      throw ArgumentError.value(reason, 'reason', 'Correction reason required');
    }
    return db.transaction(() async {
      final original = await db.screeningDao.findById(originalScreeningId);
      if (original == null) {
        throw StateError('Screening record not found: $originalScreeningId');
      }
      final now = DateTime.now().toUtc();
      final newId = uuid.v4();
      final mutationId = uuid.v4();
      final nextVisitType = visitType?.code ?? original.visitType;
      final nextCycleId = visitType == null
          ? original.cycleId
          : (visitType == ScreeningCycleType.visit1
              ? 'cyc-${original.screeningYear}-v1'
              : (visitType == ScreeningCycleType.visit2
                  ? 'cyc-${original.screeningYear}-v2'
                  : 'cyc-${original.screeningYear}-add'));
      final nextDate = screeningDate ?? original.screeningDate;
      final nextPrecision =
          screeningDatePrecision ?? original.screeningDatePrecision;
      final nextMonthLabel = clearMonthLabel
          ? null
          : (screeningMonthLabel ?? original.screeningMonthLabel);

      await db.screeningDao.markSuperseded(original.id);

      await db.screeningDao.insertScreening(
        ScreeningRecordsCompanion.insert(
          id: newId,
          childId: original.childId,
          awcId: original.awcId,
          cycleId: nextCycleId,
          screeningYear: original.screeningYear,
          visitType: nextVisitType,
          screeningDate: nextDate,
          screeningDatePrecision: Value(nextPrecision),
          screeningMonthLabel: Value(nextMonthLabel),
          reportedAgeRaw: Value(original.reportedAgeRaw),
          heightCm: Value(heightCm ?? original.heightCm),
          weightKg: Value(weightKg ?? original.weightKg),
          muacCm: Value(muacCm ?? original.muacCm),
          headCircumferenceCm:
              Value(headCircumferenceCm ?? original.headCircumferenceCm),
          sdScoreRaw: Value(sdScoreRaw ?? original.sdScoreRaw),
          bilateralPittingOedema: Value(
            bilateralPittingOedema?.code ?? original.bilateralPittingOedema,
          ),
          classification: classification.code,
          classificationConfirmedBy: Value(actorUserId),
          classificationConfirmedAt: Value(now),
          immunizationStatus: Value(
            immunizationStatus?.code ?? original.immunizationStatus,
          ),
          defectsAtBirthCode:
              Value(defectsAtBirthCode ?? original.defectsAtBirthCode),
          deficienciesCode:
              Value(deficienciesCode ?? original.deficienciesCode),
          diseasesCode: Value(diseasesCode ?? original.diseasesCode),
          developmentalDelaysCode:
              Value(developmentalDelaysCode ?? original.developmentalDelaysCode),
          otherObservations:
              Value(otherObservations ?? original.otherObservations),
          remarks: Value(remarks ?? original.remarks),
          sourceType: ScreeningSourceType.correction.code,
          supersedesRecordId: Value(original.id),
          correctionReason: Value(reason.trim()),
          clientMutationId: mutationId,
          createdBy: Value(actorUserId),
          createdDeviceId: deviceId,
          createdAt: now,
        ),
      );

      final hasReferral = (isReferred != null &&
              isReferred != TriStateFlag.unknown) ||
          (referredLocationRaw?.trim().isNotEmpty ?? false) ||
          (feedbackStatus?.trim().isNotEmpty ?? false);
      if (hasReferral) {
        final locClean = referredLocationRaw?.trim().isEmpty ?? true
            ? null
            : referredLocationRaw!.trim();
        await db.screeningDao.insertReferral(
          ReferralRecordsCompanion.insert(
            id: uuid.v4(),
            screeningRecordId: newId,
            isReferred: Value(
              (isReferred ??
                      (locClean != null
                          ? TriStateFlag.yes
                          : TriStateFlag.unknown))
                  .code,
            ),
            referredLocationRaw: Value(locClean),
            referredFacilityNormalised: Value(
              locClean == null ? null : normaliseNameForComparison(locClean),
            ),
            feedbackStatus: Value(
              feedbackStatus?.trim().isEmpty ?? true
                  ? null
                  : feedbackStatus!.trim(),
            ),
            createdBy: Value(actorUserId),
            createdAt: now,
          ),
        );
      }

      // Recompute status_transitions chronologically across ALL active records
      // for this child so editing Visit 1 cleanly updates Visit 2's transition!
      final activeChrono = await (db.select(db.screeningRecords)
            ..where((s) =>
                s.childId.equals(original.childId) &
                s.isSuperseded.equals(false))
            ..orderBy([
              (s) => OrderingTerm.asc(s.screeningDate),
              (s) => OrderingTerm.asc(s.createdAt),
            ]))
          .get();
      ScreeningRecord? prev;
      for (final rec in activeChrono) {
        final prevClass = prev == null
            ? null
            : NutritionalClassification.fromCode(prev.classification);
        final curClass = NutritionalClassification.fromCode(rec.classification);
        final recomputed = StatusTransitionEngine.compute(
          previous: prevClass,
          current: curClass,
        );
        final existingTr = await (db.select(db.statusTransitions)
              ..where((t) => t.currentScreeningId.equals(rec.id)))
            .getSingleOrNull();
        await db.screeningDao.insertTransition(
          StatusTransitionsCompanion.insert(
            id: existingTr?.id ?? uuid.v4(),
            childId: original.childId,
            previousScreeningId: Value(prev?.id),
            currentScreeningId: rec.id,
            previousClassification: Value(prevClass?.code),
            currentClassification: curClass.code,
            transitionCode: recomputed.transitionCode,
            transitionCategory: recomputed.category.code,
            computedAt: now,
          ),
        );
        prev = rec;
      }

      // Keep cycle attendance outcome pointing at the active record.
      await db.screeningDao.upsertFollowUpOutcome(
        FollowUpOutcomesCompanion.insert(
          id: uuid.v4(),
          childId: original.childId,
          awcId: original.awcId,
          cycleId: nextCycleId,
          outcome: FollowUpAttendanceOutcome.completed.code,
          screeningRecordId: Value(newId),
          outcomeDate: nextDate,
          recordedBy: Value(actorUserId),
          updatedAt: now,
        ),
      );

      await db.syncAndAuditDao.appendAudit(
        AuditRecordsCompanion.insert(
          id: uuid.v4(),
          actorUserId: Value(actorUserId),
          actorRole: Value(actorRole),
          deviceId: deviceId,
          source: 'MOBILE_APP',
          action: 'SCREENING_CORRECTED',
          entityType: 'SCREENING',
          entityId: newId,
          previousValuesJson: Value(jsonEncode({
            'id': original.id,
            'classification': original.classification,
          })),
          newValuesJson: Value(jsonEncode({
            'id': newId,
            'classification': classification.code,
          })),
          reason: Value(reason.trim()),
          occurredAt: now,
        ),
      );

      return (await db.screeningDao.findById(newId))!;
    });
  }

  /// Queries the 3x3 comparable transition matrix + non-comparable count
  /// across non-superseded screenings (never alters screening records).
  Future<TransitionMatrixSummary> queryTransitionMatrix({
    String? screeningYear,
    String? visitType,
    String? awcId,
  }) async {
    final screenings = await (db.select(db.screeningRecords)
          ..where((s) {
            Expression<bool> p = s.isSuperseded.equals(false);
            if (screeningYear != null) {
              p = p & s.screeningYear.equals(screeningYear);
            }
            if (visitType != null) p = p & s.visitType.equals(visitType);
            if (awcId != null) p = p & s.awcId.equals(awcId);
            return p;
          }))
        .get();
    final ids = screenings.map((s) => s.id).toSet();
    final counts = <String, int>{
      'SAM_TO_SAM': 0,
      'SAM_TO_MAM': 0,
      'SAM_TO_NORMAL': 0,
      'MAM_TO_SAM': 0,
      'MAM_TO_MAM': 0,
      'MAM_TO_NORMAL': 0,
      'NORMAL_TO_SAM': 0,
      'NORMAL_TO_MAM': 0,
      'NORMAL_TO_NORMAL': 0,
      'NON_COMPARABLE': 0,
    };
    var improved = 0;
    var deteriorated = 0;
    var unchanged = 0;
    var nonComparable = 0;

    if (ids.isNotEmpty) {
      final rows = await (db.select(db.statusTransitions)
            ..where((t) => t.currentScreeningId.isIn(ids)))
          .get();
      for (final tr in rows) {
        counts[tr.transitionCode] = (counts[tr.transitionCode] ?? 0) + 1;
        switch (tr.transitionCategory) {
          case 'IMPROVED':
            improved++;
          case 'DETERIORATED':
            deteriorated++;
          case 'UNCHANGED':
            unchanged++;
          default:
            nonComparable++;
        }
      }
    }

    return TransitionMatrixSummary(
      countsByCode: counts,
      improved: improved,
      deteriorated: deteriorated,
      unchanged: unchanged,
      nonComparable: nonComparable,
    );
  }

  Future<List<ScreeningRecord>> getHistory(
    String childId, {
    bool includeSuperseded = false,
  }) =>
      db.screeningDao.listHistoryForChild(
        childId,
        includeSuperseded: includeSuperseded,
      );

  /// Records a follow-up attendance/workflow outcome strictly separate from
  /// nutritional classification (never coerces missed visits into Normal).
  Future<void> recordFollowUpOutcome({
    required String childId,
    required String awcId,
    required String cycleId,
    required FollowUpAttendanceOutcome outcome,
    String? notes,
    DateTime? outcomeDate,
    String? actorUserId,
    String? actorRole,
  }) async {
    await db.transaction(() async {
      final now = DateTime.now().toUtc();
      final effectiveDate = outcomeDate ?? now;
      final existing = await (db.select(db.followUpOutcomes)
            ..where((f) =>
                f.childId.equals(childId) & f.cycleId.equals(cycleId)))
          .getSingleOrNull();
      final id = existing?.id ?? uuid.v4();
      await db.screeningDao.upsertFollowUpOutcome(
        FollowUpOutcomesCompanion.insert(
          id: id,
          childId: childId,
          awcId: awcId,
          cycleId: cycleId,
          outcome: outcome.code,
          screeningRecordId: Value(existing?.screeningRecordId),
          outcomeDate: effectiveDate,
          notes: Value(notes?.trim().isEmpty ?? true ? null : notes!.trim()),
          recordedBy: Value(actorUserId),
          updatedAt: now,
        ),
      );
      final mutationId = uuid.v4();
      await db.syncAndAuditDao.appendAudit(
        AuditRecordsCompanion.insert(
          id: uuid.v4(),
          actorUserId: Value(actorUserId),
          actorRole: Value(actorRole),
          deviceId: deviceId,
          source: 'MOBILE_APP',
          action: 'FOLLOW_UP_OUTCOME_RECORDED',
          entityType: 'FOLLOW_UP_OUTCOME',
          entityId: id,
          newValuesJson: Value(jsonEncode({
            'childId': childId,
            'cycleId': cycleId,
            'outcome': outcome.code,
          })),
          reason: Value(notes?.trim()),
          occurredAt: now,
        ),
      );
      final fuAwc = await db.locationsDao.findById(awcId);
      await db.syncAndAuditDao.enqueueSync(
        SyncQueueCompanion.insert(
          id: uuid.v4(),
          clientMutationId: mutationId,
          deviceId: deviceId,
          userId: Value(actorUserId),
          entityType: 'FOLLOW_UP_OUTCOME',
          entityId: id,
          operationType: SyncOperationType.update.code,
          payloadJson: jsonEncode({
            'id': id,
            'childId': childId,
            'awcId': awcId,
            'awcName': fuAwc?.name,
            'cycleId': cycleId,
            'outcome': outcome.code,
            'screeningRecordId': existing?.screeningRecordId,
            'outcomeDate': effectiveDate.toIso8601String().substring(0, 10),
            'notes': notes?.trim().isEmpty ?? true ? null : notes!.trim(),
          }),
          idempotencyKey: mutationId,
          syncState: SyncQueueState.pending.code,
          createdAt: now,
          updatedAt: now,
        ),
      );
    });
  }

  /// Loads an AWC's follow-up queue for [cycleId], strictly prioritising
  /// prior SAM and MAM cases while keeping all children accessible.
  Future<List<ChildSummaryItem>> loadPrioritisedFollowUpQueue({
    required String awcId,
    required String cycleId,
  }) async {
    final children = await db.childrenDao.searchOffline('', awcId: awcId);
    final locations = {
      for (final l in await db.select(db.locations).get()) l.id: l,
    };
    final awc = locations[awcId];

    final out = <ChildSummaryItem>[];
    for (final c in children) {
      final history = await db.screeningDao.listHistoryForChild(c.id);
      final latest = history.isNotEmpty ? history.first : null;
      final prev = history.length > 1 ? history[1] : null;
      final fu = await (db.select(db.followUpOutcomes)
            ..where((f) => f.childId.equals(c.id) & f.cycleId.equals(cycleId)))
          .getSingleOrNull();
      final outcome = fu == null
          ? FollowUpAttendanceOutcome.pending
          : FollowUpAttendanceOutcome.values.firstWhere(
              (e) => e.code == fu.outcome,
              orElse: () => FollowUpAttendanceOutcome.pending,
            );
      final currentClass = latest == null
          ? NutritionalClassification.notAssessed
          : NutritionalClassification.fromCode(latest.classification);
      out.add(
        ChildSummaryItem(
          id: c.id,
          permanentChildId: c.permanentChildId,
          displayName: c.displayName,
          dob: c.dob,
          gender: Gender.fromCode(c.gender),
          guardianName: c.guardianName,
          awcId: c.currentAwcId,
          awcCode: awc?.code,
          awcName: awc?.name ?? 'Unknown AWC',
          currentClassification: currentClass,
          previousClassification: prev == null
              ? latest == null
                  ? null
                  : NutritionalClassification.fromCode(latest.classification)
              : NutritionalClassification.fromCode(prev.classification),
          lastScreeningDate: latest?.screeningDate,
          lastScreeningMonthLabel: latest?.screeningDatePrecision == 'MONTH'
              ? latest?.screeningMonthLabel
              : null,
          latestOutcome: outcome,
          isArchived: c.isArchived,
          hasReferral: false,
          aliases: const [],
        ),
      );
    }

    int priorityRank(ChildSummaryItem item) {
      if (item.latestOutcome == FollowUpAttendanceOutcome.completed) return 5;
      if (item.latestOutcome != FollowUpAttendanceOutcome.pending) return 4;
      final basis = item.previousClassification ?? item.currentClassification;
      return switch (basis) {
        NutritionalClassification.sam => 0,
        NutritionalClassification.mam => 1,
        NutritionalClassification.notAssessed => 2,
        NutritionalClassification.normal => 3,
      };
    }

    out.sort((a, b) {
      final pCmp = priorityRank(a).compareTo(priorityRank(b));
      if (pCmp != 0) return pCmp;
      return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
    });
    return out;
  }
}

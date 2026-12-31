// PREVIEW-ONLY RIVERPOD STATE (Phase 1 UI Foundation)
// Uses Riverpod 3.x Notifier / NotifierProvider API.
// Mutations live in memory only for interactive Figma previewing — NOT persisted.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/preview_data.dart';
import '../models/preview_models.dart';

/// Optional preview UI state switcher so reviewers can inspect Loading / Empty /
/// Error / Offline shells without hiding the real Figma layouts.
enum PreviewSurfaceMode { normal, loading, empty, error }

class SelectedAwcNotifier extends Notifier<String> {
  @override
  String build() => 'awc-01';

  void select(String awcId) => state = awcId;
}

final selectedAwcIdProvider =
    NotifierProvider<SelectedAwcNotifier, String>(SelectedAwcNotifier.new);

final selectedAwcProvider = Provider<PreviewAwc>((ref) {
  final id = ref.watch(selectedAwcIdProvider);
  return kPreviewAwcs.firstWhere(
    (awc) => awc.id == id,
    orElse: () => kPreviewAwcs.first,
  );
});

final awcListProvider = Provider<List<PreviewAwc>>((ref) => kPreviewAwcs);

class PreviewChildrenNotifier extends Notifier<List<PreviewChild>> {
  @override
  List<PreviewChild> build() => kPreviewChildren;

  void addChild(PreviewChild child) {
    state = [child, ...state];
  }

  void recordScreening({
    required String childId,
    required PreviewScreening screening,
  }) {
    state = [
      for (final c in state)
        if (c.id == childId)
          PreviewChild(
            id: c.id,
            permanentChildId: c.permanentChildId,
            name: c.name,
            dobLabel: c.dobLabel,
            ageLabel: c.ageLabel,
            gender: c.gender,
            guardianName: c.guardianName,
            guardianRelation: c.guardianRelation,
            awcId: c.awcId,
            awcCode: c.awcCode,
            awcName: c.awcName,
            currentStatus: screening.classification,
            previousStatus: c.currentStatus,
            lastScreenedLabel: screening.dateLabel,
            outcome: FollowUpOutcome.completed,
            history: [screening, ...c.history],
          )
        else
          c,
    ];
  }
}

final previewChildrenProvider =
    NotifierProvider<PreviewChildrenNotifier, List<PreviewChild>>(
        PreviewChildrenNotifier.new);

class OfflineModeNotifier extends Notifier<bool> {
  @override
  bool build() => true; // Matches Figma `03 · Home` default offline banner

  void setOffline(bool value) => state = value;
}

final isOfflineProvider =
    NotifierProvider<OfflineModeNotifier, bool>(OfflineModeNotifier.new);

class SyncQueueNotifier extends Notifier<List<PreviewSyncItem>> {
  @override
  List<PreviewSyncItem> build() => kPreviewSyncItems;

  void enqueue(PreviewSyncItem item) => state = [item, ...state];

  void markAllSynced() {
    state = const [];
    ref.read(isOfflineProvider.notifier).setOffline(false);
  }
}

final syncQueueProvider =
    NotifierProvider<SyncQueueNotifier, List<PreviewSyncItem>>(
        SyncQueueNotifier.new);

class ScreeningDraftNotifier extends Notifier<ScreeningDraft> {
  @override
  ScreeningDraft build() => const ScreeningDraft(
        childId: 'child-0264',
        weightKg: '10.6',
        heightCm: '91.2',
        muacCm: '12.1',
        sdScore: '−2.5',
        classification: NutritionStatus.mam,
      );

  void startForChild(String childId) {
    if (childId == 'child-0264') {
      state = const ScreeningDraft(
        childId: 'child-0264',
        weightKg: '10.6',
        heightCm: '91.2',
        muacCm: '12.1',
        sdScore: '−2.5',
        classification: NutritionStatus.mam,
      );
      return;
    }
    state = ScreeningDraft(childId: childId, classification: NutritionStatus.mam);
  }

  void update(ScreeningDraft next) => state = next;
}

final screeningDraftProvider =
    NotifierProvider<ScreeningDraftNotifier, ScreeningDraft>(
        ScreeningDraftNotifier.new);

class RegistrationDraftNotifier extends Notifier<RegistrationDraft> {
  @override
  RegistrationDraft build() => const RegistrationDraft();

  void update(RegistrationDraft next) => state = next;
  void reset() => state = const RegistrationDraft();
}

final registrationDraftProvider =
    NotifierProvider<RegistrationDraftNotifier, RegistrationDraft>(
        RegistrationDraftNotifier.new);

class LastRegisteredIdNotifier extends Notifier<String> {
  @override
  String build() => 'NT-0321';

  void setId(String id) => state = id;
}

final lastRegisteredIdProvider =
    NotifierProvider<LastRegisteredIdNotifier, String>(
        LastRegisteredIdNotifier.new);

class ReportFilterNotifier extends Notifier<ReportFilterState> {
  @override
  ReportFilterState build() => const ReportFilterState();

  void update(ReportFilterState next) => state = next;
  void reset() => state = const ReportFilterState();
}

final reportFilterProvider =
    NotifierProvider<ReportFilterNotifier, ReportFilterState>(
        ReportFilterNotifier.new);

class PreviewSurfaceModeNotifier extends Notifier<PreviewSurfaceMode> {
  @override
  PreviewSurfaceMode build() => PreviewSurfaceMode.normal;

  void setMode(PreviewSurfaceMode mode) => state = mode;
}

final previewSurfaceModeProvider =
    NotifierProvider<PreviewSurfaceModeNotifier, PreviewSurfaceMode>(
        PreviewSurfaceModeNotifier.new);

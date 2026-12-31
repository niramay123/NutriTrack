// PREVIEW-ONLY DATA MODELS (Phase 1 UI Foundation)
// These immutable models exist solely to drive the Phase 1 Figma preview UI.
// They are NOT backed by Drift/SQLite persistence yet (scheduled for Phase 2).

enum NutritionStatus {
  sam('SAM'),
  mam('MAM'),
  normal('Normal'),
  notAssessed('Not assessed');

  const NutritionStatus(this.label);
  final String label;
}

enum FollowUpOutcome {
  pending('Pending'),
  completed('Completed'),
  notAvailable('Not available'),
  notFound('Not found'),
  transferred('Transferred'),
  notConducted('Not conducted');

  const FollowUpOutcome(this.label);
  final String label;
}

enum TransitionCategory {
  improved('Improved'),
  deteriorated('Deteriorated'),
  unchanged('Unchanged'),
  nonComparable('Non-comparable');

  const TransitionCategory(this.label);
  final String label;
}

enum ScreeningVisitType {
  visit1('Visit 1', 'Apr–Sep'),
  visit2('Visit 2', 'Oct–Mar'),
  additional('Additional', 'Extra follow-up');

  const ScreeningVisitType(this.label, this.shortWindow);
  final String label;
  final String shortWindow;
}

enum SyncItemStatus { pending, synced, failed, conflict }

class PreviewAwc {
  const PreviewAwc({
    required this.id,
    required this.code,
    required this.name,
    required this.areaLabel,
    required this.registeredCount,
    required this.pendingCount,
    required this.samCount,
    required this.mamCount,
    required this.normalCount,
    required this.notAssessedCount,
    required this.completedCount,
    required this.notAvailableCount,
  });

  final String id;
  final String code;
  final String name;
  final String areaLabel;
  final int registeredCount;
  final int pendingCount;
  final int samCount;
  final int mamCount;
  final int normalCount;
  final int notAssessedCount;
  final int completedCount;
  final int notAvailableCount;
}

class PreviewScreening {
  const PreviewScreening({
    required this.id,
    required this.dateLabel,
    required this.cycleLabel,
    required this.screeningYear,
    required this.visitLabel,
    required this.classification,
    this.weightKg,
    this.heightCm,
    this.muacCm,
    this.sdScore,
    this.headCircumferenceCm,
    this.oedema = 'No',
    this.immunization = 'Yes',
    this.defectsCode = '',
    this.deficienciesCode = '',
    this.diseasesCode = '',
    this.delaysCode = '',
    this.otherObservations = '',
    this.treatment = '',
    this.referral = '',
    this.feedbackStatus = '',
    this.remarks = '',
  });

  final String id;
  final String dateLabel;
  final String cycleLabel;
  final String screeningYear;
  final String visitLabel;
  final NutritionStatus classification;
  final String? weightKg;
  final String? heightCm;
  final String? muacCm;
  final String? sdScore;
  final String? headCircumferenceCm;
  final String oedema;
  final String immunization;
  final String defectsCode;
  final String deficienciesCode;
  final String diseasesCode;
  final String delaysCode;
  final String otherObservations;
  final String treatment;
  final String referral;
  final String feedbackStatus;
  final String remarks;
}

class PreviewChild {
  const PreviewChild({
    required this.id,
    required this.permanentChildId,
    required this.name,
    required this.dobLabel,
    required this.ageLabel,
    required this.gender,
    required this.guardianName,
    required this.guardianRelation,
    required this.awcId,
    required this.awcCode,
    required this.awcName,
    required this.currentStatus,
    required this.previousStatus,
    required this.lastScreenedLabel,
    required this.outcome,
    required this.history,
  });

  final String id;
  final String permanentChildId;
  final String name;
  final String dobLabel;
  final String ageLabel;
  final String gender;
  final String guardianName;
  final String guardianRelation;
  final String awcId;
  final String awcCode;
  final String awcName;
  final NutritionStatus currentStatus;
  final NutritionStatus? previousStatus;
  final String lastScreenedLabel;
  final FollowUpOutcome outcome;
  final List<PreviewScreening> history;

  PreviewScreening? get latestScreening =>
      history.isNotEmpty ? history.first : null;
}

class PreviewSyncItem {
  const PreviewSyncItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.status,
  });

  final String id;
  final String title;
  final String subtitle;
  final SyncItemStatus status;
}

class ScreeningDraft {
  const ScreeningDraft({
    this.childId = '',
    this.dateLabel = '19 Nov 2026',
    this.cycleBadge = '2026–27 · Visit 2',
    this.weightKg = '',
    this.heightCm = '',
    this.muacCm = '',
    this.sdScore = '',
    this.classification = NutritionStatus.mam,
    this.headCircumferenceCm = '',
    this.oedema = 'No',
    this.immunization = 'Yes',
    this.defectsCode = '',
    this.deficienciesCode = '',
    this.diseasesCode = '',
    this.delaysCode = '',
    this.otherObservations = '',
    this.treatment = '',
    this.referral = '',
    this.feedbackStatus = '',
    this.remarks = '',
  });

  final String childId;
  final String dateLabel;
  final String cycleBadge;
  final String weightKg;
  final String heightCm;
  final String muacCm;
  final String sdScore;
  final NutritionStatus classification;
  final String headCircumferenceCm;
  final String oedema;
  final String immunization;
  final String defectsCode;
  final String deficienciesCode;
  final String diseasesCode;
  final String delaysCode;
  final String otherObservations;
  final String treatment;
  final String referral;
  final String feedbackStatus;
  final String remarks;

  ScreeningDraft copyWith({
    String? childId,
    String? dateLabel,
    String? cycleBadge,
    String? weightKg,
    String? heightCm,
    String? muacCm,
    String? sdScore,
    NutritionStatus? classification,
    String? headCircumferenceCm,
    String? oedema,
    String? immunization,
    String? defectsCode,
    String? deficienciesCode,
    String? diseasesCode,
    String? delaysCode,
    String? otherObservations,
    String? treatment,
    String? referral,
    String? feedbackStatus,
    String? remarks,
  }) {
    return ScreeningDraft(
      childId: childId ?? this.childId,
      dateLabel: dateLabel ?? this.dateLabel,
      cycleBadge: cycleBadge ?? this.cycleBadge,
      weightKg: weightKg ?? this.weightKg,
      heightCm: heightCm ?? this.heightCm,
      muacCm: muacCm ?? this.muacCm,
      sdScore: sdScore ?? this.sdScore,
      classification: classification ?? this.classification,
      headCircumferenceCm: headCircumferenceCm ?? this.headCircumferenceCm,
      oedema: oedema ?? this.oedema,
      immunization: immunization ?? this.immunization,
      defectsCode: defectsCode ?? this.defectsCode,
      deficienciesCode: deficienciesCode ?? this.deficienciesCode,
      diseasesCode: diseasesCode ?? this.diseasesCode,
      delaysCode: delaysCode ?? this.delaysCode,
      otherObservations: otherObservations ?? this.otherObservations,
      treatment: treatment ?? this.treatment,
      referral: referral ?? this.referral,
      feedbackStatus: feedbackStatus ?? this.feedbackStatus,
      remarks: remarks ?? this.remarks,
    );
  }
}

class RegistrationDraft {
  const RegistrationDraft({
    this.name = '',
    this.dob = '',
    this.gender = 'Girl',
    this.guardianName = '',
    this.guardianRelation = 'Mother',
    this.guardianContact = '',
    this.awcId = 'awc-01',
    this.initialStatus = NutritionStatus.notAssessed,
  });

  final String name;
  final String dob;
  final String gender;
  final String guardianName;
  final String guardianRelation;
  final String guardianContact;
  final String awcId;
  final NutritionStatus initialStatus;

  RegistrationDraft copyWith({
    String? name,
    String? dob,
    String? gender,
    String? guardianName,
    String? guardianRelation,
    String? guardianContact,
    String? awcId,
    NutritionStatus? initialStatus,
  }) {
    return RegistrationDraft(
      name: name ?? this.name,
      dob: dob ?? this.dob,
      gender: gender ?? this.gender,
      guardianName: guardianName ?? this.guardianName,
      guardianRelation: guardianRelation ?? this.guardianRelation,
      guardianContact: guardianContact ?? this.guardianContact,
      awcId: awcId ?? this.awcId,
      initialStatus: initialStatus ?? this.initialStatus,
    );
  }
}

class ReportFilterState {
  const ReportFilterState({
    this.screeningYear = '2026–27',
    this.visit = 'Visit 2',
    this.awcId,
  });

  final String screeningYear;
  final String visit;
  final String? awcId; // null => All AWCs

  ReportFilterState copyWith({
    String? screeningYear,
    String? visit,
    String? awcId,
    bool clearAwc = false,
  }) {
    return ReportFilterState(
      screeningYear: screeningYear ?? this.screeningYear,
      visit: visit ?? this.visit,
      awcId: clearAwc ? null : (awcId ?? this.awcId),
    );
  }
}

/// Pure UI-preview transition helper mirroring docs/SCREENING_WORKFLOW.md §6.
/// Never auto-diagnoses; strictly compares two confirmed classifications.
TransitionCategory computePreviewTransition(
  NutritionStatus? previous,
  NutritionStatus current,
) {
  if (previous == null ||
      previous == NutritionStatus.notAssessed ||
      current == NutritionStatus.notAssessed) {
    return TransitionCategory.nonComparable;
  }
  int severity(NutritionStatus s) => switch (s) {
        NutritionStatus.sam => 2,
        NutritionStatus.mam => 1,
        NutritionStatus.normal => 0,
        NutritionStatus.notAssessed => -1,
      };
  final prev = severity(previous);
  final curr = severity(current);
  if (curr < prev) return TransitionCategory.improved;
  if (curr > prev) return TransitionCategory.deteriorated;
  return TransitionCategory.unchanged;
}

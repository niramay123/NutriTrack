import '../../shared/domain/nutritrack_enums.dart';

/// Database-backed view models for Phase 3 Child Registry, Search & Profile.

class ChildRegistryFilter {
  const ChildRegistryFilter({
    this.query = '',
    this.awcId,
    this.classification,
    this.outcome,
    this.gender,
    this.transitionCategory,
    this.onlyReferred = false,
    this.includeArchived = false,
    this.sortAscending = true,
  });

  final String query;
  final String? awcId;
  final NutritionalClassification? classification;
  final FollowUpAttendanceOutcome? outcome;
  final Gender? gender;
  final StatusTransitionCategory? transitionCategory;
  final bool onlyReferred;
  final bool includeArchived;
  final bool sortAscending;

  bool get hasAdvancedFilters =>
      awcId != null ||
      gender != null ||
      transitionCategory != null ||
      onlyReferred ||
      includeArchived ||
      (outcome != null && outcome != FollowUpAttendanceOutcome.pending);

  ChildRegistryFilter copyWith({
    String? query,
    String? awcId,
    bool clearAwc = false,
    NutritionalClassification? classification,
    bool clearClassification = false,
    FollowUpAttendanceOutcome? outcome,
    bool clearOutcome = false,
    Gender? gender,
    bool clearGender = false,
    StatusTransitionCategory? transitionCategory,
    bool clearTransitionCategory = false,
    bool? onlyReferred,
    bool? includeArchived,
    bool? sortAscending,
  }) {
    return ChildRegistryFilter(
      query: query ?? this.query,
      awcId: clearAwc ? null : (awcId ?? this.awcId),
      classification: clearClassification
          ? null
          : (classification ?? this.classification),
      outcome: clearOutcome ? null : (outcome ?? this.outcome),
      gender: clearGender ? null : (gender ?? this.gender),
      transitionCategory: clearTransitionCategory
          ? null
          : (transitionCategory ?? this.transitionCategory),
      onlyReferred: onlyReferred ?? this.onlyReferred,
      includeArchived: includeArchived ?? this.includeArchived,
      sortAscending: sortAscending ?? this.sortAscending,
    );
  }
}

class ChildSummaryItem {
  const ChildSummaryItem({
    required this.id,
    required this.permanentChildId,
    required this.displayName,
    required this.dob,
    required this.gender,
    required this.guardianName,
    required this.awcId,
    required this.awcCode,
    required this.awcName,
    required this.currentClassification,
    required this.previousClassification,
    required this.lastScreeningDate,
    this.lastScreeningMonthLabel,
    required this.latestOutcome,
    required this.isArchived,
    required this.hasReferral,
    required this.aliases,
  });

  final String id;
  final String permanentChildId;
  final String displayName;
  final DateTime? dob;
  final Gender gender;
  final String? guardianName;
  final String awcId;
  final String? awcCode;
  final String awcName;
  final NutritionalClassification currentClassification;
  final NutritionalClassification? previousClassification;
  final DateTime? lastScreeningDate;
  final String? lastScreeningMonthLabel;
  final FollowUpAttendanceOutcome latestOutcome;
  final bool isArchived;
  final bool hasReferral;
  final List<String> aliases;
}

class FollowUpOutcomeRecordItem {
  const FollowUpOutcomeRecordItem({
    required this.id,
    required this.cycleId,
    required this.visitType,
    required this.outcome,
    required this.outcomeDate,
    this.notes,
  });

  final String id;
  final String cycleId;
  final String visitType; // VISIT_1 | VISIT_2 | ADDITIONAL
  final FollowUpAttendanceOutcome outcome;
  final DateTime outcomeDate;
  final String? notes;
}

class ScreeningHistoryItem {
  const ScreeningHistoryItem({
    required this.id,
    required this.screeningDate,
    this.screeningDatePrecision = 'DAY',
    this.screeningMonthLabel,
    required this.screeningYear,
    required this.visitType,
    required this.classification,
    required this.awcName,
    this.weightKg,
    this.heightCm,
    this.muacCm,
    this.headCircumferenceCm,
    this.sdScoreRaw,
    this.oedemaCode = 'UNKNOWN',
    this.immunizationCode = 'UNKNOWN',
    this.defectsCode,
    this.deficienciesCode,
    this.diseasesCode,
    this.delaysCode,
    this.otherObservations,
    this.isReferredCode = 'UNKNOWN',
    this.feedbackStatus,
    this.treatmentSummary,
    this.referralSummary,
    this.remarks,
    this.correctionReason,
    this.sourceType = 'FIELD_APP',
    this.transitionCode,
    this.transitionCategory,
  });

  final String id;
  final DateTime screeningDate;
  final String screeningDatePrecision;
  final String? screeningMonthLabel;
  final String screeningYear;
  final String visitType;
  final NutritionalClassification classification;
  final String awcName;
  final double? weightKg;
  final double? heightCm;
  final double? muacCm;
  final double? headCircumferenceCm;
  final String? sdScoreRaw;
  final String oedemaCode;
  final String immunizationCode;
  final String? defectsCode;
  final String? deficienciesCode;
  final String? diseasesCode;
  final String? delaysCode;
  final String? otherObservations;
  final String isReferredCode;
  final String? feedbackStatus;
  final String? treatmentSummary;
  final String? referralSummary;
  final String? remarks;
  final String? correctionReason;
  final String sourceType;
  final String? transitionCode;
  final StatusTransitionCategory? transitionCategory;
}

class TransitionMatrixSummary {
  const TransitionMatrixSummary({
    required this.countsByCode,
    required this.improved,
    required this.deteriorated,
    required this.unchanged,
    required this.nonComparable,
  });

  final Map<String, int> countsByCode;
  final int improved;
  final int deteriorated;
  final int unchanged;
  final int nonComparable;

  int get comparableTotal => improved + deteriorated + unchanged;
}

class ChildProfileDetail {
  const ChildProfileDetail({
    required this.id,
    required this.permanentChildId,
    required this.displayName,
    required this.dob,
    required this.dobIsEstimated,
    required this.gender,
    required this.guardianName,
    required this.guardianRelation,
    required this.guardianContact,
    required this.currentAwcId,
    required this.currentAwcCode,
    required this.currentAwcName,
    required this.locationBreadcrumb,
    required this.registrationDate,
    required this.registrationSource,
    required this.isArchived,
    required this.archiveReason,
    required this.version,
    required this.aliases,
    required this.screenings,
    this.visitOutcomes = const [],
  });

  final String id;
  final String permanentChildId;
  final String displayName;
  final DateTime? dob;
  final bool dobIsEstimated;
  final Gender gender;
  final String? guardianName;
  final String? guardianRelation;
  final String? guardianContact;
  final String currentAwcId;
  final String? currentAwcCode;
  final String currentAwcName;
  final String locationBreadcrumb;
  final DateTime registrationDate;
  final String registrationSource;
  final bool isArchived;
  final String? archiveReason;
  final int version;
  final List<String> aliases;
  final List<ScreeningHistoryItem> screenings;
  final List<FollowUpOutcomeRecordItem> visitOutcomes;

  ScreeningHistoryItem? get latestScreening =>
      screenings.isNotEmpty ? screenings.first : null;
  ScreeningHistoryItem? get previousScreening =>
      screenings.length > 1 ? screenings[1] : null;
}

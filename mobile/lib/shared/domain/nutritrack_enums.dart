/// Canonical domain enumerations shared across local DB, repositories, and
/// future backend sync DTOs.
///
/// Strictly separates follow-up attendance outcomes from nutritional
/// classifications per docs/SCREENING_WORKFLOW.md §4.
library;

enum LocationType {
  block('BLOCK'),
  beet('BEET'),
  phc('PHC'),
  subcenter('SUBCENTER'),
  awc('AWC');

  const LocationType(this.code);
  final String code;

  static LocationType fromCode(String code) =>
      values.firstWhere((e) => e.code == code);
}

enum Gender {
  male('MALE'),
  female('FEMALE'),
  other('OTHER'),
  unknown('UNKNOWN');

  const Gender(this.code);
  final String code;

  static Gender fromCode(String code) =>
      values.firstWhere((e) => e.code == code, orElse: () => Gender.unknown);
}

enum TriStateFlag {
  yes('YES'),
  no('NO'),
  unknown('UNKNOWN');

  const TriStateFlag(this.code);
  final String code;

  static TriStateFlag fromCode(String code) => values.firstWhere(
        (e) => e.code == code,
        orElse: () => TriStateFlag.unknown,
      );
}

enum RegistrationSource {
  fieldApp('FIELD_APP'),
  excelImport('EXCEL_IMPORT'),
  adminEntry('ADMIN_ENTRY');

  const RegistrationSource(this.code);
  final String code;
}

enum AliasType {
  canonical('CANONICAL'),
  importVariant('IMPORT_VARIANT'),
  manual('MANUAL'),
  oldChildId('OLD_CHILD_ID');

  const AliasType(this.code);
  final String code;
}

enum ScreeningCycleType {
  visit1('VISIT_1'),
  visit2('VISIT_2'),
  additional('ADDITIONAL');

  const ScreeningCycleType(this.code);
  final String code;
}

enum NutritionalClassification {
  sam('SAM', 'SAM'),
  mam('MAM', 'MAM'),
  normal('NORMAL', 'Normal'),
  notAssessed('NOT_ASSESSED', 'Not assessed');

  const NutritionalClassification(this.code, this.label);
  final String code;
  final String label;

  static NutritionalClassification fromCode(String code) => values.firstWhere(
        (e) => e.code == code,
        orElse: () => NutritionalClassification.notAssessed,
      );
}

enum ScreeningSourceType {
  fieldApp('FIELD_APP'),
  excelImport('EXCEL_IMPORT'),
  correction('CORRECTION');

  const ScreeningSourceType(this.code);
  final String code;
}

enum FollowUpAttendanceOutcome {
  pending('PENDING', 'Pending'),
  completed('COMPLETED', 'Completed'),
  notAvailable('NOT_AVAILABLE', 'Not available'),
  notFound('NOT_FOUND', 'Not found'),
  transferred('TRANSFERRED', 'Transferred'),
  notConducted('NOT_CONDUCTED', 'Follow-up not conducted');

  const FollowUpAttendanceOutcome(this.code, this.label);
  final String code;
  final String label;

  static FollowUpAttendanceOutcome fromCode(String code) => values.firstWhere(
        (e) => e.code == code,
        orElse: () => FollowUpAttendanceOutcome.pending,
      );
}

enum StatusTransitionCategory {
  improved('IMPROVED'),
  deteriorated('DETERIORATED'),
  unchanged('UNCHANGED'),
  nonComparable('NON_COMPARABLE');

  const StatusTransitionCategory(this.code);
  final String code;

  static StatusTransitionCategory fromCode(String code) => values.firstWhere(
        (e) => e.code == code,
        orElse: () => StatusTransitionCategory.nonComparable,
      );
}

enum ImportBatchStatus {
  preview('PREVIEW'),
  reviewRequired('REVIEW_REQUIRED'),
  importing('IMPORTING'),
  completed('COMPLETED'),
  partial('PARTIAL'),
  failed('FAILED');

  const ImportBatchStatus(this.code);
  final String code;
}

enum ImportRowStatus {
  validNew('VALID_NEW'),
  existingSkipped('EXISTING_SKIPPED'),
  duplicatePending('DUPLICATE_PENDING'),
  matchedSame('MATCHED_SAME'),
  confirmedDifferent('CONFIRMED_DIFFERENT'),
  invalid('INVALID'),
  unresolved('UNRESOLVED');

  const ImportRowStatus(this.code);
  final String code;
}

enum DuplicateConfidenceTier {
  high('HIGH'),
  medium('MEDIUM'),
  low('LOW');

  const DuplicateConfidenceTier(this.code);
  final String code;
}

enum DuplicateCandidateStatus {
  pending('PENDING'),
  resolvedSame('RESOLVED_SAME'),
  resolvedDifferent('RESOLVED_DIFFERENT'),
  reviewLater('REVIEW_LATER');

  const DuplicateCandidateStatus(this.code);
  final String code;
}

enum DuplicateDecisionType {
  sameChild('SAME_CHILD'),
  differentChildren('DIFFERENT_CHILDREN'),
  reviewLater('REVIEW_LATER');

  const DuplicateDecisionType(this.code);
  final String code;
}

enum SyncQueueState {
  pending('PENDING'),
  syncing('SYNCING'),
  synced('SYNCED'),
  failed('FAILED'),
  conflict('CONFLICT');

  const SyncQueueState(this.code);
  final String code;
}

enum SyncOperationType {
  create('CREATE'),
  update('UPDATE'),
  archive('ARCHIVE'),
  restore('RESTORE'),
  transfer('TRANSFER'),
  merge('MERGE'),
  resolveDuplicate('RESOLVE_DUPLICATE');

  const SyncOperationType(this.code);
  final String code;
}

enum UserRoleCode {
  administrator('ADMINISTRATOR'),
  fieldWorker('FIELD_WORKER'),
  supervisor('SUPERVISOR'),
  readOnlyViewer('READ_ONLY_VIEWER');

  const UserRoleCode(this.code);
  final String code;
}

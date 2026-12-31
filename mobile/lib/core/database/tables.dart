import 'package:drift/drift.dart';

/// Core Drift/SQLite schema matching docs/DATABASE_DESIGN.md.
///
/// Key invariants:
/// - Client-generated UUID string primary keys for offline-safe sync.
/// - Historical screening records are append-only (`isSuperseded` +
///   `supersedesRecordId` correction chain; never overwritten in normal flow).
/// - `locations` + `location_aliases` preserve AWC hierarchies & spelling maps.
/// - `children.permanentChildId` is immutable once assigned (`NT-<DEV4>-<SEQ4>`).
/// - `import_rows.rawPayloadJson` preserves original Excel values immutably.

class AppMeta extends Table {
  @override
  String get tableName => 'app_meta';

  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {key};
}

class IdSequences extends Table {
  @override
  String get tableName => 'id_sequences';

  TextColumn get scopeKey => text()(); // e.g. 'child_id:A1B2'
  IntColumn get lastValue => integer().withDefault(const Constant(0))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {scopeKey};
}

class Roles extends Table {
  @override
  String get tableName => 'roles';

  TextColumn get id => text()();
  TextColumn get code => text().unique()(); // ADMINISTRATOR, FIELD_WORKER, ...
  TextColumn get displayName => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cached local user metadata for FK attribution (NO passwords stored here!).
class LocalUsers extends Table {
  @override
  String get tableName => 'local_users';

  TextColumn get id => text()();
  TextColumn get staffId => text().unique()();
  TextColumn get fullName => text()();
  TextColumn get roleId => text().references(Roles, #id)();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get lastLoginAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_locations_type_norm', columns: {#type, #normalisedName})
@TableIndex(name: 'idx_locations_parent', columns: {#parentId})
class Locations extends Table {
  @override
  String get tableName => 'locations';

  TextColumn get id => text()();
  TextColumn get code => text().nullable()();
  TextColumn get type => text()(); // BLOCK | BEET | PHC | SUBCENTER | AWC
  TextColumn get name => text()();
  TextColumn get normalisedName => text()();
  TextColumn get parentId => text().nullable().references(Locations, #id)();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Added in schema v2 migration: persists confirmed AWC spelling/format variants
/// across future imports without auto-merging numbered centres.
@DataClassName('LocationAlias')
@TableIndex(name: 'idx_location_aliases_norm', columns: {#normalisedAlias})
class LocationAliases extends Table {
  @override
  String get tableName => 'location_aliases';

  TextColumn get id => text()();
  TextColumn get locationId => text().references(Locations, #id)();
  TextColumn get aliasName => text()();
  TextColumn get normalisedAlias => text()();
  TextColumn get sourceImportBatchId => text().nullable()();
  TextColumn get confirmedBy => text().nullable().references(LocalUsers, #id)();
  DateTimeColumn get confirmedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {locationId, normalisedAlias},
      ];
}

@DataClassName('Child')
@TableIndex(name: 'idx_children_awc_archived', columns: {#currentAwcId, #isArchived})
@TableIndex(name: 'idx_children_norm_name', columns: {#normalisedName})
@TableIndex(name: 'idx_children_dob', columns: {#dob})
@TableIndex(name: 'idx_children_guardian_contact', columns: {#guardianContact})
class Children extends Table {
  @override
  String get tableName => 'children';

  TextColumn get id => text()();
  TextColumn get permanentChildId => text().unique()();
  TextColumn get displayName => text()();
  TextColumn get normalisedName => text()();
  DateTimeColumn get dob => dateTime().nullable()();
  BoolColumn get dobIsEstimated => boolean().withDefault(const Constant(false))();
  TextColumn get gender => text().withDefault(const Constant('UNKNOWN'))();
  TextColumn get guardianName => text().nullable()();
  TextColumn get guardianNormalisedName => text().nullable()();
  TextColumn get guardianRelation => text().nullable()();
  TextColumn get guardianContact => text().nullable()();
  TextColumn get currentAwcId => text().references(Locations, #id)();
  DateTimeColumn get registrationDate => dateTime()();
  TextColumn get registrationSource => text()(); // FIELD_APP | EXCEL_IMPORT | ADMIN_ENTRY
  TextColumn get mergedIntoChildId => text().nullable().references(Children, #id)();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get archivedAt => dateTime().nullable()();
  TextColumn get archivedBy => text().nullable().references(LocalUsers, #id)();
  TextColumn get archiveReason => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  TextColumn get createdBy => text().nullable().references(LocalUsers, #id)();
  TextColumn get createdDeviceId => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ImportBatch')
class ImportBatches extends Table {
  @override
  String get tableName => 'import_batches';

  TextColumn get id => text()();
  TextColumn get fileName => text()();
  TextColumn get fileSha256 => text()();
  IntColumn get fileSizeBytes => integer()();
  TextColumn get screeningYear => text()();
  TextColumn get columnMappingsJson => text()();
  TextColumn get status => text()();
  IntColumn get totalRows => integer().withDefault(const Constant(0))();
  IntColumn get newRecords => integer().withDefault(const Constant(0))();
  IntColumn get existingDetected => integer().withDefault(const Constant(0))();
  IntColumn get potentialDuplicates => integer().withDefault(const Constant(0))();
  IntColumn get confirmedMatches => integer().withDefault(const Constant(0))();
  IntColumn get invalidRows => integer().withDefault(const Constant(0))();
  IntColumn get unresolvedRows => integer().withDefault(const Constant(0))();
  TextColumn get importedBy => text().nullable().references(LocalUsers, #id)();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get completedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_import_rows_fingerprint', columns: {#sheetName, #rowFingerprint})
class ImportRows extends Table {
  @override
  String get tableName => 'import_rows';

  TextColumn get id => text()();
  TextColumn get batchId => text().references(ImportBatches, #id)();
  TextColumn get sheetName => text()();
  IntColumn get rowNumber => integer()();
  TextColumn get rowFingerprint => text()();
  TextColumn get rawPayloadJson => text()(); // verbatim source cells + types
  TextColumn get rowStatus => text()();
  TextColumn get validationErrorsJson => text().nullable()();
  TextColumn get linkedChildId => text().nullable().references(Children, #id)();
  TextColumn get linkedScreeningId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {batchId, sheetName, rowNumber},
      ];
}

@DataClassName('ChildNameAlias')
@TableIndex(name: 'idx_child_aliases_norm', columns: {#normalisedAlias})
class ChildNameAliases extends Table {
  @override
  String get tableName => 'child_name_aliases';

  TextColumn get id => text()();
  TextColumn get childId => text().references(Children, #id)();
  TextColumn get aliasName => text()();
  TextColumn get normalisedAlias => text()();
  TextColumn get aliasType => text()(); // CANONICAL | IMPORT_VARIANT | MANUAL | OLD_CHILD_ID
  TextColumn get sourceImportRowId =>
      text().nullable().references(ImportRows, #id)();
  TextColumn get createdBy => text().nullable().references(LocalUsers, #id)();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {childId, normalisedAlias},
      ];
}

class ChildLocationHistory extends Table {
  @override
  String get tableName => 'child_location_history';

  TextColumn get id => text()();
  TextColumn get childId => text().references(Children, #id)();
  TextColumn get fromAwcId => text().nullable().references(Locations, #id)();
  TextColumn get toAwcId => text().references(Locations, #id)();
  DateTimeColumn get effectiveDate => dateTime()();
  TextColumn get reason => text().nullable()();
  TextColumn get recordedBy => text().nullable().references(LocalUsers, #id)();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class ScreeningCycles extends Table {
  @override
  String get tableName => 'screening_cycles';

  TextColumn get id => text()();
  TextColumn get screeningYear => text()(); // e.g. '2026-27'
  TextColumn get cycleType => text()(); // VISIT_1 | VISIT_2 | ADDITIONAL
  TextColumn get label => text()();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get endDate => dateTime()();
  BoolColumn get isActive => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {screeningYear, cycleType},
      ];
}

@TableIndex(
  name: 'idx_screening_child_date',
  columns: {#childId, #screeningDate, #isSuperseded},
)
@TableIndex(
  name: 'idx_screening_cycle_awc_class',
  columns: {#cycleId, #awcId, #classification, #isSuperseded},
)
@TableIndex(
  name: 'idx_screening_year_visit',
  columns: {#screeningYear, #visitType, #isSuperseded},
)
class ScreeningRecords extends Table {
  @override
  String get tableName => 'screening_records';

  TextColumn get id => text()();
  TextColumn get childId => text().references(Children, #id)();
  TextColumn get awcId => text().references(Locations, #id)(); // snapshot at visit time
  TextColumn get cycleId => text().references(ScreeningCycles, #id)();
  TextColumn get screeningYear => text()();
  TextColumn get visitType => text()(); // VISIT_1 | VISIT_2 | ADDITIONAL
  DateTimeColumn get screeningDate => dateTime()();
  TextColumn get screeningDatePrecision =>
      text().withDefault(const Constant('DAY'))(); // DAY | MONTH (ADR-012)
  TextColumn get screeningMonthLabel => text().nullable()(); // e.g. 'Oct 2026'
  TextColumn get reportedAgeRaw => text().nullable()();
  RealColumn get heightCm => real().nullable()();
  RealColumn get weightKg => real().nullable()();
  RealColumn get muacCm => real().nullable()();
  RealColumn get headCircumferenceCm => real().nullable()();
  TextColumn get sdScoreRaw => text().nullable()();
  TextColumn get bilateralPittingOedema =>
      text().withDefault(const Constant('UNKNOWN'))();
  TextColumn get classification => text()(); // SAM | MAM | NORMAL | NOT_ASSESSED
  TextColumn get classificationConfirmedBy =>
      text().nullable().references(LocalUsers, #id)();
  DateTimeColumn get classificationConfirmedAt => dateTime().nullable()();
  TextColumn get immunizationStatus =>
      text().withDefault(const Constant('UNKNOWN'))();
  TextColumn get defectsAtBirthCode => text().nullable()();
  TextColumn get deficienciesCode => text().nullable()();
  TextColumn get diseasesCode => text().nullable()();
  TextColumn get developmentalDelaysCode => text().nullable()();
  TextColumn get otherObservations => text().nullable()();
  TextColumn get remarks => text().nullable()();
  TextColumn get sourceType => text()(); // FIELD_APP | EXCEL_IMPORT | CORRECTION
  TextColumn get sourceImportRowId =>
      text().nullable().unique().references(ImportRows, #id)();
  TextColumn get supersedesRecordId =>
      text().nullable().references(ScreeningRecords, #id)();
  TextColumn get correctionReason => text().nullable()();
  BoolColumn get isSuperseded => boolean().withDefault(const Constant(false))();
  TextColumn get clientMutationId => text().unique()();
  TextColumn get createdBy => text().nullable().references(LocalUsers, #id)();
  TextColumn get createdDeviceId => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class StatusTransitions extends Table {
  @override
  String get tableName => 'status_transitions';

  TextColumn get id => text()();
  TextColumn get childId => text().references(Children, #id)();
  TextColumn get previousScreeningId =>
      text().nullable().references(ScreeningRecords, #id)();
  TextColumn get currentScreeningId =>
      text().unique().references(ScreeningRecords, #id)();
  TextColumn get previousClassification => text().nullable()();
  TextColumn get currentClassification => text()();
  TextColumn get transitionCode => text()(); // e.g. SAM_TO_MAM | NON_COMPARABLE
  TextColumn get transitionCategory => text()(); // IMPROVED | DETERIORATED | UNCHANGED | NON_COMPARABLE
  DateTimeColumn get computedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class FollowUpOutcomes extends Table {
  @override
  String get tableName => 'follow_up_outcomes';

  TextColumn get id => text()();
  TextColumn get childId => text().references(Children, #id)();
  TextColumn get awcId => text().references(Locations, #id)();
  TextColumn get cycleId => text().references(ScreeningCycles, #id)();
  TextColumn get outcome => text()(); // PENDING | COMPLETED | NOT_AVAILABLE | NOT_FOUND | TRANSFERRED | NOT_CONDUCTED
  TextColumn get screeningRecordId =>
      text().nullable().references(ScreeningRecords, #id)();
  DateTimeColumn get outcomeDate => dateTime()();
  TextColumn get notes => text().nullable()();
  TextColumn get recordedBy => text().nullable().references(LocalUsers, #id)();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {childId, cycleId},
      ];
}

class TreatmentRecords extends Table {
  @override
  String get tableName => 'treatment_records';

  TextColumn get id => text()();
  TextColumn get screeningRecordId =>
      text().references(ScreeningRecords, #id)();
  TextColumn get treatmentGiven =>
      text().withDefault(const Constant('UNKNOWN'))();
  TextColumn get description => text().nullable()();
  TextColumn get createdBy => text().nullable().references(LocalUsers, #id)();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class ReferralRecords extends Table {
  @override
  String get tableName => 'referral_records';

  TextColumn get id => text()();
  TextColumn get screeningRecordId =>
      text().references(ScreeningRecords, #id)();
  TextColumn get isReferred =>
      text().withDefault(const Constant('UNKNOWN'))();
  TextColumn get referredLocationRaw => text().nullable()();
  TextColumn get referredFacilityNormalised => text().nullable()();
  TextColumn get feedbackStatus => text().nullable()();
  TextColumn get notes => text().nullable()();
  TextColumn get createdBy => text().nullable().references(LocalUsers, #id)();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_dup_candidates_status_tier', columns: {#status, #confidenceTier})
class DuplicateMatchCandidates extends Table {
  @override
  String get tableName => 'duplicate_match_candidates';

  TextColumn get id => text()();
  TextColumn get sourceType => text()(); // IMPORT_ROW | NEW_CHILD_REGISTRATION | EXISTING_CHILD_SCAN
  TextColumn get importRowId => text().nullable().references(ImportRows, #id)();
  TextColumn get sourceChildId => text().nullable().references(Children, #id)();
  TextColumn get candidateChildId => text().references(Children, #id)();
  TextColumn get confidenceTier => text()(); // HIGH | MEDIUM | LOW
  RealColumn get compositeScore => real()();
  TextColumn get signalScoresJson => text()();
  TextColumn get matchingReasonsJson => text()();
  TextColumn get status => text()(); // PENDING | RESOLVED_SAME | RESOLVED_DIFFERENT | REVIEW_LATER
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class DuplicateReviewDecisions extends Table {
  @override
  String get tableName => 'duplicate_review_decisions';

  TextColumn get id => text()();
  TextColumn get candidateId =>
      text().unique().references(DuplicateMatchCandidates, #id)();
  TextColumn get decision => text()(); // SAME_CHILD | DIFFERENT_CHILDREN | REVIEW_LATER
  TextColumn get evidenceSnapshotJson => text()();
  TextColumn get notes => text().nullable()();
  TextColumn get decidedBy => text().nullable().references(LocalUsers, #id)();
  DateTimeColumn get decidedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class ChildMergeHistory extends Table {
  @override
  String get tableName => 'child_merge_history';

  TextColumn get id => text()();
  TextColumn get sourceChildId => text().references(Children, #id)();
  TextColumn get targetChildId => text().references(Children, #id)();
  TextColumn get oldPermanentChildId => text()();
  TextColumn get movedScreeningIdsJson => text()();
  TextColumn get movedFollowupIdsJson => text()();
  TextColumn get movedAliasIdsJson => text()();
  TextColumn get reason => text()();
  TextColumn get mergedBy => text().nullable().references(LocalUsers, #id)();
  DateTimeColumn get mergedAt => dateTime()();
  BoolColumn get isReversed => boolean().withDefault(const Constant(false))();
  DateTimeColumn get reversedAt => dateTime().nullable()();
  TextColumn get reversedBy => text().nullable().references(LocalUsers, #id)();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_sync_queue_state', columns: {#syncState, #createdAt})
class SyncQueue extends Table {
  @override
  String get tableName => 'sync_queue';

  TextColumn get id => text()();
  TextColumn get clientMutationId => text().unique()();
  TextColumn get deviceId => text()();
  TextColumn get userId => text().nullable()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operationType => text()();
  TextColumn get payloadJson => text()();
  TextColumn get idempotencyKey => text().unique()();
  TextColumn get syncState => text()(); // PENDING | SYNCING | SYNCED | FAILED | CONFLICT
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get nextRetryAt => dateTime().nullable()();
  TextColumn get lastErrorCode => text().nullable()();
  TextColumn get lastErrorSummary => text().nullable()(); // sanitised — zero PII
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_audit_entity', columns: {#entityType, #entityId, #occurredAt})
class AuditRecords extends Table {
  @override
  String get tableName => 'audit_records';

  TextColumn get id => text()();
  TextColumn get actorUserId => text().nullable().references(LocalUsers, #id)();
  TextColumn get actorRole => text().nullable()();
  TextColumn get deviceId => text()();
  TextColumn get source => text()(); // MOBILE_APP | WEB_ADMIN | EXCEL_IMPORT | SYNC
  TextColumn get action => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get previousValuesJson => text().nullable()();
  TextColumn get newValuesJson => text().nullable()();
  TextColumn get reason => text().nullable()();
  DateTimeColumn get occurredAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

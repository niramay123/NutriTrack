// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'screening_dao.dart';

// ignore_for_file: type=lint
mixin _$ScreeningDaoMixin on DatabaseAccessor<AppDatabase> {
  $ScreeningCyclesTable get screeningCycles => attachedDatabase.screeningCycles;
  $LocationsTable get locations => attachedDatabase.locations;
  $RolesTable get roles => attachedDatabase.roles;
  $LocalUsersTable get localUsers => attachedDatabase.localUsers;
  $ChildrenTable get children => attachedDatabase.children;
  $ImportBatchesTable get importBatches => attachedDatabase.importBatches;
  $ImportRowsTable get importRows => attachedDatabase.importRows;
  $ScreeningRecordsTable get screeningRecords =>
      attachedDatabase.screeningRecords;
  $StatusTransitionsTable get statusTransitions =>
      attachedDatabase.statusTransitions;
  $FollowUpOutcomesTable get followUpOutcomes =>
      attachedDatabase.followUpOutcomes;
  $TreatmentRecordsTable get treatmentRecords =>
      attachedDatabase.treatmentRecords;
  $ReferralRecordsTable get referralRecords => attachedDatabase.referralRecords;
  ScreeningDaoManager get managers => ScreeningDaoManager(this);
}

class ScreeningDaoManager {
  final _$ScreeningDaoMixin _db;
  ScreeningDaoManager(this._db);
  $$ScreeningCyclesTableTableManager get screeningCycles =>
      $$ScreeningCyclesTableTableManager(
        _db.attachedDatabase,
        _db.screeningCycles,
      );
  $$LocationsTableTableManager get locations =>
      $$LocationsTableTableManager(_db.attachedDatabase, _db.locations);
  $$RolesTableTableManager get roles =>
      $$RolesTableTableManager(_db.attachedDatabase, _db.roles);
  $$LocalUsersTableTableManager get localUsers =>
      $$LocalUsersTableTableManager(_db.attachedDatabase, _db.localUsers);
  $$ChildrenTableTableManager get children =>
      $$ChildrenTableTableManager(_db.attachedDatabase, _db.children);
  $$ImportBatchesTableTableManager get importBatches =>
      $$ImportBatchesTableTableManager(_db.attachedDatabase, _db.importBatches);
  $$ImportRowsTableTableManager get importRows =>
      $$ImportRowsTableTableManager(_db.attachedDatabase, _db.importRows);
  $$ScreeningRecordsTableTableManager get screeningRecords =>
      $$ScreeningRecordsTableTableManager(
        _db.attachedDatabase,
        _db.screeningRecords,
      );
  $$StatusTransitionsTableTableManager get statusTransitions =>
      $$StatusTransitionsTableTableManager(
        _db.attachedDatabase,
        _db.statusTransitions,
      );
  $$FollowUpOutcomesTableTableManager get followUpOutcomes =>
      $$FollowUpOutcomesTableTableManager(
        _db.attachedDatabase,
        _db.followUpOutcomes,
      );
  $$TreatmentRecordsTableTableManager get treatmentRecords =>
      $$TreatmentRecordsTableTableManager(
        _db.attachedDatabase,
        _db.treatmentRecords,
      );
  $$ReferralRecordsTableTableManager get referralRecords =>
      $$ReferralRecordsTableTableManager(
        _db.attachedDatabase,
        _db.referralRecords,
      );
}

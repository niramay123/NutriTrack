// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sync_dao.dart';

// ignore_for_file: type=lint
mixin _$SyncAndAuditDaoMixin on DatabaseAccessor<AppDatabase> {
  $SyncQueueTable get syncQueue => attachedDatabase.syncQueue;
  $RolesTable get roles => attachedDatabase.roles;
  $LocalUsersTable get localUsers => attachedDatabase.localUsers;
  $AuditRecordsTable get auditRecords => attachedDatabase.auditRecords;
  $ImportBatchesTable get importBatches => attachedDatabase.importBatches;
  $LocationsTable get locations => attachedDatabase.locations;
  $ChildrenTable get children => attachedDatabase.children;
  $ImportRowsTable get importRows => attachedDatabase.importRows;
  SyncAndAuditDaoManager get managers => SyncAndAuditDaoManager(this);
}

class SyncAndAuditDaoManager {
  final _$SyncAndAuditDaoMixin _db;
  SyncAndAuditDaoManager(this._db);
  $$SyncQueueTableTableManager get syncQueue =>
      $$SyncQueueTableTableManager(_db.attachedDatabase, _db.syncQueue);
  $$RolesTableTableManager get roles =>
      $$RolesTableTableManager(_db.attachedDatabase, _db.roles);
  $$LocalUsersTableTableManager get localUsers =>
      $$LocalUsersTableTableManager(_db.attachedDatabase, _db.localUsers);
  $$AuditRecordsTableTableManager get auditRecords =>
      $$AuditRecordsTableTableManager(_db.attachedDatabase, _db.auditRecords);
  $$ImportBatchesTableTableManager get importBatches =>
      $$ImportBatchesTableTableManager(_db.attachedDatabase, _db.importBatches);
  $$LocationsTableTableManager get locations =>
      $$LocationsTableTableManager(_db.attachedDatabase, _db.locations);
  $$ChildrenTableTableManager get children =>
      $$ChildrenTableTableManager(_db.attachedDatabase, _db.children);
  $$ImportRowsTableTableManager get importRows =>
      $$ImportRowsTableTableManager(_db.attachedDatabase, _db.importRows);
}

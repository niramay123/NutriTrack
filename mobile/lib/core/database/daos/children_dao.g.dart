// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'children_dao.dart';

// ignore_for_file: type=lint
mixin _$ChildrenDaoMixin on DatabaseAccessor<AppDatabase> {
  $LocationsTable get locations => attachedDatabase.locations;
  $RolesTable get roles => attachedDatabase.roles;
  $LocalUsersTable get localUsers => attachedDatabase.localUsers;
  $ChildrenTable get children => attachedDatabase.children;
  $ImportBatchesTable get importBatches => attachedDatabase.importBatches;
  $ImportRowsTable get importRows => attachedDatabase.importRows;
  $ChildNameAliasesTable get childNameAliases =>
      attachedDatabase.childNameAliases;
  $ChildLocationHistoryTable get childLocationHistory =>
      attachedDatabase.childLocationHistory;
  ChildrenDaoManager get managers => ChildrenDaoManager(this);
}

class ChildrenDaoManager {
  final _$ChildrenDaoMixin _db;
  ChildrenDaoManager(this._db);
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
  $$ChildNameAliasesTableTableManager get childNameAliases =>
      $$ChildNameAliasesTableTableManager(
        _db.attachedDatabase,
        _db.childNameAliases,
      );
  $$ChildLocationHistoryTableTableManager get childLocationHistory =>
      $$ChildLocationHistoryTableTableManager(
        _db.attachedDatabase,
        _db.childLocationHistory,
      );
}

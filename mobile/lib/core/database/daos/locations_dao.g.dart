// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'locations_dao.dart';

// ignore_for_file: type=lint
mixin _$LocationsDaoMixin on DatabaseAccessor<AppDatabase> {
  $LocationsTable get locations => attachedDatabase.locations;
  $RolesTable get roles => attachedDatabase.roles;
  $LocalUsersTable get localUsers => attachedDatabase.localUsers;
  $LocationAliasesTable get locationAliases => attachedDatabase.locationAliases;
  LocationsDaoManager get managers => LocationsDaoManager(this);
}

class LocationsDaoManager {
  final _$LocationsDaoMixin _db;
  LocationsDaoManager(this._db);
  $$LocationsTableTableManager get locations =>
      $$LocationsTableTableManager(_db.attachedDatabase, _db.locations);
  $$RolesTableTableManager get roles =>
      $$RolesTableTableManager(_db.attachedDatabase, _db.roles);
  $$LocalUsersTableTableManager get localUsers =>
      $$LocalUsersTableTableManager(_db.attachedDatabase, _db.localUsers);
  $$LocationAliasesTableTableManager get locationAliases =>
      $$LocationAliasesTableTableManager(
        _db.attachedDatabase,
        _db.locationAliases,
      );
}

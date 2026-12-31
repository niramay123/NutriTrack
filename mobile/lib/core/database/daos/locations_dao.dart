import 'package:drift/drift.dart';

import '../../utils/normaliser.dart';
import '../app_database.dart';
import '../tables.dart';

part 'locations_dao.g.dart';

@DriftAccessor(tables: [Locations, LocationAliases])
class LocationsDao extends DatabaseAccessor<AppDatabase>
    with _$LocationsDaoMixin {
  LocationsDao(super.db);

  Future<void> insertLocation(LocationsCompanion entry) =>
      into(locations).insert(entry);

  Future<Location?> findById(String id) =>
      (select(locations)..where((l) => l.id.equals(id))).getSingleOrNull();

  Future<List<Location>> listByType(String type) =>
      (select(locations)
            ..where((l) => l.type.equals(type) & l.isActive.equals(true))
            ..orderBy([(l) => OrderingTerm.asc(l.name)]))
          .get();

  /// Resolves a raw AWC/location label first via canonical normalised name,
  /// then via user-confirmed `location_aliases`. Returns null if unknown.
  Future<Location?> resolveByRawLabel({
    required String type,
    required String rawLabel,
    String? parentId,
  }) async {
    final norm = normaliseLocationForComparison(rawLabel);

    final directQuery = select(locations)
      ..where((l) {
        final base = l.type.equals(type) & l.normalisedName.equals(norm);
        if (parentId != null) return base & l.parentId.equals(parentId);
        return base;
      });
    final direct = await directQuery.getSingleOrNull();
    if (direct != null) return direct;

    final aliasMatch = await (select(locationAliases).join([
      innerJoin(locations, locations.id.equalsExp(locationAliases.locationId)),
    ])
          ..where(
            locations.type.equals(type) &
                locationAliases.normalisedAlias.equals(norm),
          ))
        .getSingleOrNull();

    return aliasMatch?.readTable(locations);
  }

  Future<void> upsertLocationAlias(LocationAliasesCompanion entry) =>
      into(locationAliases).insertOnConflictUpdate(entry);

  Future<List<LocationAlias>> listAliasesForLocation(String locationId) =>
      (select(locationAliases)
            ..where((a) => a.locationId.equals(locationId))
            ..orderBy([(a) => OrderingTerm.asc(a.aliasName)]))
          .get();
}

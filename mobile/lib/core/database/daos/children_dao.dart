import 'package:drift/drift.dart';

import '../../utils/normaliser.dart';
import '../app_database.dart';
import '../tables.dart';

part 'children_dao.g.dart';

@DriftAccessor(tables: [Children, ChildNameAliases, ChildLocationHistory])
class ChildrenDao extends DatabaseAccessor<AppDatabase>
    with _$ChildrenDaoMixin {
  ChildrenDao(super.db);

  Future<void> insertChild(ChildrenCompanion entry) =>
      into(children).insert(entry);

  Future<void> insertAlias(ChildNameAliasesCompanion entry) =>
      into(childNameAliases).insertOnConflictUpdate(entry);

  Future<void> insertLocationHistory(ChildLocationHistoryCompanion entry) =>
      into(childLocationHistory).insert(entry);

  Future<Child?> findById(String id) =>
      (select(children)..where((c) => c.id.equals(id))).getSingleOrNull();

  Future<Child?> findByPermanentId(String permanentId) async {
    final direct = await (select(children)
          ..where((c) => c.permanentChildId.equals(permanentId)))
        .getSingleOrNull();
    if (direct != null) {
      // Follow audited merge redirect so legacy IDs always resolve to the
      // surviving canonical child identity.
      if (direct.mergedIntoChildId != null) {
        return findById(direct.mergedIntoChildId!);
      }
      return direct;
    }

    // Also resolve legacy merged IDs saved as OLD_CHILD_ID aliases.
    final norm = normaliseNameForComparison(permanentId);
    final aliasRow = await (select(childNameAliases).join([
      innerJoin(children, children.id.equalsExp(childNameAliases.childId)),
    ])
          ..where(
            childNameAliases.aliasType.equals('OLD_CHILD_ID') &
                childNameAliases.normalisedAlias.equals(norm),
          ))
        .getSingleOrNull();
    return aliasRow?.readTable(children);
  }

  /// Fast offline search by permanent Child ID, partial canonical name,
  /// guardian name, or any stored alias (`Lacky Patil` -> `Lucky Patil`).
  Future<List<Child>> searchOffline(
    String rawQuery, {
    String? awcId,
    bool includeArchived = false,
  }) async {
    final trimmed = rawQuery.trim();
    final norm = normaliseNameForComparison(trimmed);
    final upperId = trimmed.toUpperCase();

    final aliasChildIds = norm.isEmpty
        ? <String>[]
        : (await (select(childNameAliases)
                  ..where((a) => a.normalisedAlias.like('%$norm%')))
                .get())
            .map((a) => a.childId)
            .toSet()
            .toList();

    final query = select(children)
      ..where((c) {
        Expression<bool> predicate = const Constant(true);
        if (!includeArchived) {
          predicate = predicate &
              c.isArchived.equals(false) &
              c.mergedIntoChildId.isNull();
        }
        if (awcId != null) {
          predicate = predicate & c.currentAwcId.equals(awcId);
        }
        if (norm.isNotEmpty) {
          Expression<bool> match = c.normalisedName.like('%$norm%') |
              c.permanentChildId.like('%$upperId%') |
              c.guardianNormalisedName.like('%$norm%');
          if (aliasChildIds.isNotEmpty) {
            match = match | c.id.isIn(aliasChildIds);
          }
          predicate = predicate & match;
        }
        return predicate;
      })
      ..orderBy([(c) => OrderingTerm.asc(c.displayName)]);

    return query.get();
  }

  Future<List<ChildNameAlias>> listAliasesForChild(String childId) =>
      (select(childNameAliases)
            ..where((a) => a.childId.equals(childId))
            ..orderBy([(a) => OrderingTerm.asc(a.aliasName)]))
          .get();

  Future<List<ChildLocationHistoryData>> listLocationHistory(String childId) =>
      (select(childLocationHistory)
            ..where((h) => h.childId.equals(childId))
            ..orderBy([(h) => OrderingTerm.desc(h.effectiveDate)]))
          .get();

  Future<int> updateChildBasicInfo({
    required String id,
    required int expectedVersion,
    required ChildrenCompanion update,
  }) =>
      (this.update(children)
            ..where(
              (c) => c.id.equals(id) & c.version.equals(expectedVersion),
            ))
          .write(update);
}

import 'package:drift/drift.dart';

import 'daos/children_dao.dart';
import 'daos/locations_dao.dart';
import 'daos/screening_dao.dart';
import 'daos/sync_dao.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// NutriTrack local SQLite database (Drift).
///
/// Schema history:
/// - v1: Core operational schema (all master-spec entities except location_aliases).
/// - v2: Adds `location_aliases` table + `idx_location_aliases_norm` and
///       `idx_screening_year_visit` indexes (verified by non-destructive
///       v1 -> v2 migration test).
/// - v3: Adds `screening_date_precision` (`DAY` | `MONTH`) and
///       `screening_month_label` on `screening_records` (ADR-012).
@DriftDatabase(
  tables: [
    AppMeta,
    IdSequences,
    Roles,
    LocalUsers,
    Locations,
    LocationAliases,
    Children,
    ImportBatches,
    ImportRows,
    ChildNameAliases,
    ChildLocationHistory,
    ScreeningCycles,
    ScreeningRecords,
    StatusTransitions,
    FollowUpOutcomes,
    TreatmentRecords,
    ReferralRecords,
    DuplicateMatchCandidates,
    DuplicateReviewDecisions,
    ChildMergeHistory,
    SyncQueue,
    AuditRecords,
  ],
  daos: [
    LocationsDao,
    ChildrenDao,
    ScreeningDao,
    SyncAndAuditDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.createTable(locationAliases);
            await m.createIndex(idxLocationAliasesNorm);
            await m.createIndex(idxScreeningYearVisit);
          }
          if (from < 3) {
            await m.addColumn(
              screeningRecords,
              screeningRecords.screeningDatePrecision,
            );
            await m.addColumn(
              screeningRecords,
              screeningRecords.screeningMonthLabel,
            );
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON;');
        },
      );

  /// Atomically increments and returns the next sequence integer for [scopeKey].
  Future<int> nextSequence(String scopeKey) async {
    return transaction(() async {
      final existing = await (select(idSequences)
            ..where((s) => s.scopeKey.equals(scopeKey)))
          .getSingleOrNull();
      final next = (existing?.lastValue ?? 0) + 1;
      await into(idSequences).insertOnConflictUpdate(
        IdSequencesCompanion.insert(
          scopeKey: scopeKey,
          lastValue: Value(next),
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      return next;
    });
  }
}

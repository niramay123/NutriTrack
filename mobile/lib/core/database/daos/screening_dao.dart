import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'screening_dao.g.dart';

@DriftAccessor(tables: [
  ScreeningCycles,
  ScreeningRecords,
  StatusTransitions,
  FollowUpOutcomes,
  TreatmentRecords,
  ReferralRecords,
])
class ScreeningDao extends DatabaseAccessor<AppDatabase>
    with _$ScreeningDaoMixin {
  ScreeningDao(super.db);

  Future<void> upsertCycle(ScreeningCyclesCompanion entry) =>
      into(screeningCycles).insertOnConflictUpdate(entry);

  Future<ScreeningCycle?> findCycle(String year, String cycleType) =>
      (select(screeningCycles)
            ..where((c) =>
                c.screeningYear.equals(year) & c.cycleType.equals(cycleType)))
          .getSingleOrNull();

  Future<void> insertScreening(ScreeningRecordsCompanion entry) =>
      into(screeningRecords).insert(entry);

  Future<void> insertTreatment(TreatmentRecordsCompanion entry) =>
      into(treatmentRecords).insert(entry);

  Future<void> insertReferral(ReferralRecordsCompanion entry) =>
      into(referralRecords).insert(entry);

  Future<void> insertTransition(StatusTransitionsCompanion entry) =>
      into(statusTransitions).insertOnConflictUpdate(entry);

  Future<void> upsertFollowUpOutcome(FollowUpOutcomesCompanion entry) async {
    if (entry.childId.present && entry.cycleId.present) {
      final existing = await (select(followUpOutcomes)
            ..where((o) =>
                o.childId.equals(entry.childId.value) &
                o.cycleId.equals(entry.cycleId.value)))
          .getSingleOrNull();
      if (existing != null) {
        await (update(followUpOutcomes)
              ..where((o) => o.id.equals(existing.id)))
            .write(entry.copyWith(id: const Value.absent()));
        return;
      }
    }
    await into(followUpOutcomes).insertOnConflictUpdate(entry);
  }

  Future<ScreeningRecord?> findById(String id) =>
      (select(screeningRecords)..where((s) => s.id.equals(id)))
          .getSingleOrNull();

  /// Returns chronological screening history (latest first by default).
  /// Excludes superseded records unless [includeSuperseded] is true.
  Future<List<ScreeningRecord>> listHistoryForChild(
    String childId, {
    bool includeSuperseded = false,
  }) {
    final query = select(screeningRecords)
      ..where((s) {
        final base = s.childId.equals(childId);
        return includeSuperseded ? base : base & s.isSuperseded.equals(false);
      })
      ..orderBy([
        (s) => OrderingTerm.desc(s.screeningDate),
        (s) => OrderingTerm.desc(s.createdAt),
      ]);
    return query.get();
  }

  Future<ScreeningRecord?> getLatestActiveForChild(String childId) async {
    final rows = await (select(screeningRecords)
          ..where((s) =>
              s.childId.equals(childId) & s.isSuperseded.equals(false))
          ..orderBy([
            (s) => OrderingTerm.desc(s.screeningDate),
            (s) => OrderingTerm.desc(s.createdAt),
          ])
          ..limit(1))
        .get();
    return rows.isEmpty ? null : rows.first;
  }

  /// Marks an old record superseded strictly as part of an audited correction
  /// chain — never called by normal screening entry.
  Future<int> markSuperseded(String recordId) =>
      (update(screeningRecords)..where((s) => s.id.equals(recordId)))
          .write(const ScreeningRecordsCompanion(isSuperseded: Value(true)));

  Future<List<TreatmentRecord>> listTreatments(String screeningId) =>
      (select(treatmentRecords)
            ..where((t) => t.screeningRecordId.equals(screeningId)))
          .get();

  Future<List<ReferralRecord>> listReferrals(String screeningId) =>
      (select(referralRecords)
            ..where((r) => r.screeningRecordId.equals(screeningId)))
          .get();
}

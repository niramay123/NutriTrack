import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'sync_dao.g.dart';

@DriftAccessor(tables: [SyncQueue, AuditRecords, ImportBatches, ImportRows])
class SyncAndAuditDao extends DatabaseAccessor<AppDatabase>
    with _$SyncAndAuditDaoMixin {
  SyncAndAuditDao(super.db);

  Future<void> enqueueSync(SyncQueueCompanion entry) =>
      into(syncQueue).insert(entry);

  Future<List<SyncQueueData>> listByState(String state) =>
      (select(syncQueue)
            ..where((q) => q.syncState.equals(state))
            ..orderBy([(q) => OrderingTerm.asc(q.createdAt)]))
          .get();

  Future<int> countPending() async {
    final rows = await (select(syncQueue)
          ..where((q) => q.syncState.equals('PENDING')))
        .get();
    return rows.length;
  }

  Future<int> resetStrandedSyncingToPending(DateTime now) =>
      (update(syncQueue)..where((q) => q.syncState.equals('SYNCING'))).write(
        SyncQueueCompanion(
          syncState: const Value('PENDING'),
          updatedAt: Value(now),
        ),
      );

  Future<void> appendAudit(AuditRecordsCompanion entry) =>
      into(auditRecords).insert(entry);

  Future<List<AuditRecord>> listAuditForEntity(
    String entityType,
    String entityId,
  ) =>
      (select(auditRecords)
            ..where((a) =>
                a.entityType.equals(entityType) & a.entityId.equals(entityId))
            ..orderBy([(a) => OrderingTerm.desc(a.occurredAt)]))
          .get();

  Future<void> insertImportBatch(ImportBatchesCompanion entry) =>
      into(importBatches).insert(entry);

  Future<ImportBatch?> findBatchBySha256(String sha256) =>
      (select(importBatches)..where((b) => b.fileSha256.equals(sha256)))
          .getSingleOrNull();

  Future<void> insertImportRow(ImportRowsCompanion entry) =>
      into(importRows).insert(entry);

  Future<ImportRow?> findImportRowByFingerprint(
    String sheetName,
    String fingerprint,
  ) =>
      (select(importRows)
            ..where((r) =>
                r.sheetName.equals(sheetName) &
                r.rowFingerprint.equals(fingerprint)))
          .getSingleOrNull();
}

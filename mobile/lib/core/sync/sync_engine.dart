import 'package:drift/drift.dart';

import '../../shared/domain/nutritrack_enums.dart';
import '../database/app_database.dart';

enum RemotePushOutcome {
  synced,
  duplicateIgnored,
  recoverableFailure,
  conflict,
  unauthorised,
}

class SyncPushItemResult {
  const SyncPushItemResult({
    required this.idempotencyKey,
    required this.outcome,
    this.errorCode,
    this.errorSummary, // strictly sanitised — zero child PII!
  });

  final String idempotencyKey;
  final RemotePushOutcome outcome;
  final String? errorCode;
  final String? errorSummary;
}

class SyncPullResult {
  const SyncPullResult({
    required this.nextCursor,
    required this.appliedCount,
  });

  final String nextCursor;
  final int appliedCount;
}

/// Abstract sync transport implemented by Spring Boot HTTP client in Phase 9
/// (and deterministic fakes in Phase 8 tests).
abstract interface class SyncRemoteClient {
  Future<List<SyncPushItemResult>> pushBatch(List<SyncQueueData> batch);
  Future<SyncPullResult> pullSince(String? cursor);
}

/// Local-only placeholder transport used before Phase 9 backend deployment.
class OfflineUnconfiguredSyncClient implements SyncRemoteClient {
  const OfflineUnconfiguredSyncClient();

  @override
  Future<List<SyncPushItemResult>> pushBatch(List<SyncQueueData> batch) async {
    return [
      for (final item in batch)
        SyncPushItemResult(
          idempotencyKey: item.idempotencyKey,
          outcome: RemotePushOutcome.recoverableFailure,
          errorCode: 'BACKEND_NOT_CONFIGURED',
          errorSummary:
              'Server endpoint not yet connected (scheduled for Phase 9).',
        ),
    ];
  }

  @override
  Future<SyncPullResult> pullSince(String? cursor) async =>
      SyncPullResult(nextCursor: cursor ?? '', appliedCount: 0);
}

class SyncStatusSnapshot {
  const SyncStatusSnapshot({
    required this.pendingCount,
    required this.failedCount,
    required this.conflictCount,
    required this.syncedCount,
    required this.lastSuccessfulSyncAt,
    required this.items,
    this.waitingChildrenCount = 0,
    this.waitingScreeningsCount = 0,
    this.waitingOutcomesCount = 0,
    this.topFailureCode,
    this.topFailureSummary,
  });

  final int pendingCount;
  final int failedCount;
  final int conflictCount;
  final int syncedCount;
  final DateTime? lastSuccessfulSyncAt;
  final List<SyncQueueData> items;
  final int waitingChildrenCount;
  final int waitingScreeningsCount;
  final int waitingOutcomesCount;
  final String? topFailureCode;
  final String? topFailureSummary;

  int get waitingCount => pendingCount + failedCount;
}

class SyncRunResult {
  const SyncRunResult({
    required this.pushedSynced,
    required this.failed,
    required this.conflicts,
    required this.authExpired,
    required this.pulledCount,
  });

  final int pushedSynced;
  final int failed;
  final int conflicts;
  final bool authExpired;
  final int pulledCount;
}

/// Offline-first persistent sync queue processor (docs/OFFLINE_SYNC_DESIGN.md).
class SyncEngine {
  SyncEngine({
    required this.db,
    required this.remote,
    this.batchSize = 20,
  });

  final AppDatabase db;
  final SyncRemoteClient remote;
  final int batchSize;

  static const _kLastSyncKey = 'last_successful_sync_at';
  static const _kSyncCursorKey = 'sync_cursor';

  /// Resets any items stranded in `SYNCING` after an interrupted app kill.
  Future<int> recoverStrandedItems() {
    return db.syncAndAuditDao
        .resetStrandedSyncingToPending(DateTime.now().toUtc());
  }

  Future<SyncStatusSnapshot> getStatusSnapshot() async {
    final all = await (db.select(db.syncQueue)
          ..orderBy([(q) => OrderingTerm.desc(q.createdAt)]))
        .get();
    final lastSyncRow = await (db.select(db.appMeta)
          ..where((m) => m.key.equals(_kLastSyncKey)))
        .getSingleOrNull();

    final unsynced = all
        .where((i) => i.syncState != SyncQueueState.synced.code)
        .toList();
    int stateRank(String s) => switch (s) {
          'CONFLICT' => 0,
          'FAILED' => 1,
          'SYNCING' => 2,
          _ => 3,
        };
    unsynced.sort((a, b) {
      final rc = stateRank(a.syncState).compareTo(stateRank(b.syncState));
      if (rc != 0) return rc;
      return b.createdAt.compareTo(a.createdAt);
    });
    final firstFailed = unsynced.cast<SyncQueueData?>().firstWhere(
          (i) => i!.syncState == SyncQueueState.failed.code,
          orElse: () => null,
        );

    return SyncStatusSnapshot(
      pendingCount: all
          .where((i) =>
              i.syncState == SyncQueueState.pending.code ||
              i.syncState == SyncQueueState.syncing.code)
          .length,
      failedCount:
          all.where((i) => i.syncState == SyncQueueState.failed.code).length,
      conflictCount:
          all.where((i) => i.syncState == SyncQueueState.conflict.code).length,
      syncedCount:
          all.where((i) => i.syncState == SyncQueueState.synced.code).length,
      lastSuccessfulSyncAt:
          lastSyncRow == null ? null : DateTime.tryParse(lastSyncRow.value),
      items: unsynced,
      waitingChildrenCount:
          unsynced.where((i) => i.entityType == 'CHILD').length,
      waitingScreeningsCount:
          unsynced.where((i) => i.entityType == 'SCREENING').length,
      waitingOutcomesCount:
          unsynced.where((i) => i.entityType == 'FOLLOW_UP_OUTCOME').length,
      topFailureCode: firstFailed?.lastErrorCode,
      topFailureSummary: firstFailed?.lastErrorSummary,
    );
  }

  /// Processes eligible `PENDING` (and backoff-ready `FAILED` or manual retry)
  /// operations in FIFO order using per-item idempotency keys.
  Future<SyncRunResult> runSync({bool forceRetryFailed = false}) async {
    await recoverStrandedItems();
    final now = DateTime.now().toUtc();

    final candidates = await (db.select(db.syncQueue)
          ..where((q) =>
              q.syncState.equals(SyncQueueState.pending.code) |
              q.syncState.equals(SyncQueueState.failed.code))
          ..orderBy([(q) => OrderingTerm.asc(q.createdAt)]))
        .get();

    int entityRank(String t) => switch (t) {
          'CHILD' => 0,
          'SCREENING' => 1,
          'FOLLOW_UP_OUTCOME' => 2,
          _ => 3,
        };
    int opRank(String op) => switch (op) {
          'CREATE' => 0,
          'UPDATE' => 1,
          _ => 2,
        };

    final eligibleList = candidates.where((item) {
      if (item.syncState == SyncQueueState.pending.code) return true;
      if (forceRetryFailed) return true;
      return item.nextRetryAt == null || !item.nextRetryAt!.isAfter(now);
    }).toList()
      ..sort((a, b) {
        final er = entityRank(a.entityType).compareTo(entityRank(b.entityType));
        if (er != 0) return er;
        final or = opRank(a.operationType).compareTo(opRank(b.operationType));
        if (or != 0) return or;
        return a.createdAt.compareTo(b.createdAt);
      });
    final eligible = eligibleList.take(batchSize).toList();

    var pushedSynced = 0;
    var failed = 0;
    var conflicts = 0;
    var authExpired = false;

    if (eligible.isNotEmpty) {
      for (final item in eligible) {
        await (db.update(db.syncQueue)..where((q) => q.id.equals(item.id)))
            .write(
          SyncQueueCompanion(
            syncState: Value(SyncQueueState.syncing.code),
            updatedAt: Value(now),
          ),
        );
      }

      final results = await remote.pushBatch(eligible);
      final byKey = {for (final r in results) r.idempotencyKey: r};

      for (final item in eligible) {
        final res = byKey[item.idempotencyKey];
        if (res == null) {
          failed++;
          await _markFailed(
            item,
            errorCode: 'MISSING_ACK',
            summary: 'Server did not acknowledge item; will retry safely.',
          );
          continue;
        }
        switch (res.outcome) {
          case RemotePushOutcome.synced:
          case RemotePushOutcome.duplicateIgnored:
            pushedSynced++;
            await (db.update(db.syncQueue)..where((q) => q.id.equals(item.id)))
                .write(
              SyncQueueCompanion(
                syncState: Value(SyncQueueState.synced.code),
                lastErrorCode: const Value(null),
                lastErrorSummary: const Value(null),
                updatedAt: Value(DateTime.now().toUtc()),
              ),
            );
          case RemotePushOutcome.conflict:
            conflicts++;
            await (db.update(db.syncQueue)..where((q) => q.id.equals(item.id)))
                .write(
              SyncQueueCompanion(
                syncState: Value(SyncQueueState.conflict.code),
                lastErrorCode: Value(res.errorCode ?? 'VERSION_CONFLICT'),
                lastErrorSummary: Value(
                  res.errorSummary ??
                      'Record changed on another device; manual review needed.',
                ),
                updatedAt: Value(DateTime.now().toUtc()),
              ),
            );
          case RemotePushOutcome.unauthorised:
            authExpired = true;
            // Preserve item untouched in PENDING for post-login sync!
            await (db.update(db.syncQueue)..where((q) => q.id.equals(item.id)))
                .write(
              SyncQueueCompanion(
                syncState: Value(SyncQueueState.pending.code),
                lastErrorCode: const Value('AUTH_EXPIRED'),
                lastErrorSummary: const Value(
                  'Session expired. Sign in again to continue syncing.',
                ),
                updatedAt: Value(DateTime.now().toUtc()),
              ),
            );
          case RemotePushOutcome.recoverableFailure:
            failed++;
            await _markFailed(
              item,
              errorCode: res.errorCode ?? 'NETWORK_ERROR',
              summary:
                  res.errorSummary ?? 'Connection interrupted; retry queued.',
            );
        }
      }
    }

    var pulledCount = 0;
    if (!authExpired && failed == 0) {
      final cursorRow = await (db.select(db.appMeta)
            ..where((m) => m.key.equals(_kSyncCursorKey)))
          .getSingleOrNull();
      final pull = await remote.pullSince(cursorRow?.value);
      pulledCount = pull.appliedCount;
      await db.into(db.appMeta).insertOnConflictUpdate(
            AppMetaCompanion.insert(
              key: _kSyncCursorKey,
              value: pull.nextCursor,
              updatedAt: DateTime.now().toUtc(),
            ),
          );
      await db.into(db.appMeta).insertOnConflictUpdate(
            AppMetaCompanion.insert(
              key: _kLastSyncKey,
              value: DateTime.now().toUtc().toIso8601String(),
              updatedAt: DateTime.now().toUtc(),
            ),
          );
    }

    return SyncRunResult(
      pushedSynced: pushedSynced,
      failed: failed,
      conflicts: conflicts,
      authExpired: authExpired,
      pulledCount: pulledCount,
    );
  }

  /// Exponential backoff: 5s, 15s, 60s, 5m, 15m, capped at 60m.
  Duration _backoffForRetry(int retryCount) {
    const seconds = [5, 15, 60, 300, 900, 3600];
    final idx = (retryCount - 1).clamp(0, seconds.length - 1);
    return Duration(seconds: seconds[idx]);
  }

  Future<void> _markFailed(
    SyncQueueData item, {
    required String errorCode,
    required String summary,
  }) async {
    final nextRetry = item.retryCount + 1;
    final now = DateTime.now().toUtc();
    await (db.update(db.syncQueue)..where((q) => q.id.equals(item.id))).write(
      SyncQueueCompanion(
        syncState: Value(SyncQueueState.failed.code),
        retryCount: Value(nextRetry),
        nextRetryAt: Value(now.add(_backoffForRetry(nextRetry))),
        lastErrorCode: Value(errorCode),
        lastErrorSummary: Value(summary),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> markConflictResolved(String queueItemId) async {
    await (db.update(db.syncQueue)..where((q) => q.id.equals(queueItemId)))
        .write(
      SyncQueueCompanion(
        syncState: Value(SyncQueueState.synced.code),
        lastErrorCode: const Value(null),
        lastErrorSummary: const Value(null),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }
}

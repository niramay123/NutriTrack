import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutritrack_mobile/core/database/app_database.dart';
import 'package:nutritrack_mobile/core/database/bootstrap.dart';
import 'package:nutritrack_mobile/core/database/local_repositories.dart';
import 'package:nutritrack_mobile/core/sync/sync_engine.dart';
import 'package:nutritrack_mobile/shared/domain/nutritrack_enums.dart';
import 'package:nutritrack_mobile/shared/state/app_providers.dart';

class _FakeSyncRemoteClient implements SyncRemoteClient {
  _FakeSyncRemoteClient({
    required this.onPush,
    this.nextCursor = 'cursor-1',
    this.pulledCount = 0,
  });

  final List<SyncPushItemResult> Function(List<SyncQueueData> batch) onPush;
  final String nextCursor;
  final int pulledCount;
  int pullCalls = 0;

  @override
  Future<List<SyncPushItemResult>> pushBatch(List<SyncQueueData> batch) async =>
      onPush(batch);

  @override
  Future<SyncPullResult> pullSince(String? cursor) async {
    pullCalls++;
    return SyncPullResult(nextCursor: nextCursor, appliedCount: pulledCount);
  }
}

Future<(AppDatabase, Location)> _createMemoryDb() async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final db = AppDatabase(NativeDatabase.memory());
  await bootstrapDatabase(db);
  final repo = LocalChildrenRepository(db: db, deviceId: 'P8-DEV1');
  final awc = await repo.ensureAwc(name: 'Dhanpur 3', code: 'AWC-D3');
  return (db, awc);
}

void main() {
  test('Offline child + screening survive SQLite close & reopen as PENDING',
      () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final tmpDir = Directory.systemTemp.createTempSync('nutritrack_p8_');
    addTearDown(() {
      if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
    });
    final dbFile = File('${tmpDir.path}/nutritrack_offline.sqlite');

    // Session 1: write offline child & screening, close database completely.
    final db1 = AppDatabase(NativeDatabase(dbFile));
    await bootstrapDatabase(db1);
    final childRepo1 = LocalChildrenRepository(db: db1, deviceId: 'P8-OFF1');
    final scrRepo1 = LocalScreeningRepository(db: db1, deviceId: 'P8-OFF1');
    final awc = await childRepo1.ensureAwc(name: 'Pratappur 1', code: 'AWC-P1');
    final child = await childRepo1.registerChild(
      displayName: 'Aarav Padvi',
      currentAwcId: awc.id,
      registrationDate: DateTime.utc(2026, 10, 5),
      gender: Gender.male,
    );
    await scrRepo1.addScreening(
      childId: child.id,
      awcId: awc.id,
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 10, 5),
      weightKg: 8.4,
      heightCm: 76.0,
      muacCm: 11.4,
      classification: NutritionalClassification.sam,
    );
    await db1.close();

    // Session 2: reopen fresh instance and verify full persistence + queue.
    final db2 = AppDatabase(NativeDatabase(dbFile));
    addTearDown(db2.close);
    final childRepo2 = LocalChildrenRepository(db: db2, deviceId: 'P8-OFF1');
    final loaded = await childRepo2.getProfileDetail(child.id);
    expect(loaded, isNotNull);
    expect(loaded!.permanentChildId, child.permanentChildId);
    expect(loaded.screenings.length, 1);

    final pending =
        await db2.syncAndAuditDao.listByState(SyncQueueState.pending.code);
    expect(pending.length, greaterThanOrEqualTo(2));
    expect(
      pending.map((q) => q.idempotencyKey).toSet().length,
      pending.length,
    );
  });

  test('recoverStrandedItems resets SYNCING rows back to PENDING', () async {
    final (db, awc) = await _createMemoryDb();
    addTearDown(db.close);
    final childRepo = LocalChildrenRepository(db: db, deviceId: 'P8-DEV1');
    await childRepo.registerChild(
      displayName: 'Stranded Child',
      currentAwcId: awc.id,
      registrationDate: DateTime.utc(2026, 10, 1),
    );

    final pending =
        await db.syncAndAuditDao.listByState(SyncQueueState.pending.code);
    expect(pending, isNotEmpty);
    await (db.update(db.syncQueue)..where((q) => q.id.equals(pending.first.id)))
        .write(
      SyncQueueCompanion(
        syncState: Value(SyncQueueState.syncing.code),
      ),
    );

    final engine = SyncEngine(
      db: db,
      remote: const OfflineUnconfiguredSyncClient(),
    );
    final recovered = await engine.recoverStrandedItems();
    expect(recovered, 1);

    final snap = await engine.getStatusSnapshot();
    expect(snap.pendingCount, pending.length);
  });

  test('Successful push + duplicateIgnored mark SYNCED & save cursor', () async {
    final (db, awc) = await _createMemoryDb();
    addTearDown(db.close);
    final childRepo = LocalChildrenRepository(db: db, deviceId: 'P8-DEV1');
    final scrRepo = LocalScreeningRepository(db: db, deviceId: 'P8-DEV1');
    final child = await childRepo.registerChild(
      displayName: 'Rohan Vasave',
      currentAwcId: awc.id,
      registrationDate: DateTime.utc(2026, 10, 2),
    );
    await scrRepo.addScreening(
      childId: child.id,
      awcId: awc.id,
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 10, 2),
      classification: NutritionalClassification.mam,
    );

    final remote = _FakeSyncRemoteClient(
      nextCursor: 'srv-cur-42',
      pulledCount: 3,
      onPush: (batch) => [
        for (var i = 0; i < batch.length; i++)
          SyncPushItemResult(
            idempotencyKey: batch[i].idempotencyKey,
            outcome: i == 0
                ? RemotePushOutcome.duplicateIgnored
                : RemotePushOutcome.synced,
          ),
      ],
    );

    final engine = SyncEngine(db: db, remote: remote);
    final res = await engine.runSync();
    expect(res.failed, 0);
    expect(res.conflicts, 0);
    expect(res.authExpired, isFalse);
    expect(res.pushedSynced, greaterThanOrEqualTo(2));
    expect(res.pulledCount, 3);
    expect(remote.pullCalls, 1);

    final snap = await engine.getStatusSnapshot();
    expect(snap.pendingCount, 0);
    expect(snap.failedCount, 0);
    expect(snap.conflictCount, 0);
    expect(snap.syncedCount, res.pushedSynced);
    expect(snap.lastSuccessfulSyncAt, isNotNull);

    final cursorRow = await (db.select(db.appMeta)
          ..where((m) => m.key.equals('sync_cursor')))
        .getSingle();
    expect(cursorRow.value, 'srv-cur-42');
  });

  test('Partial failure sets backoff & non-PII summary; forceRetry succeeds',
      () async {
    final (db, awc) = await _createMemoryDb();
    addTearDown(db.close);
    final childRepo = LocalChildrenRepository(db: db, deviceId: 'P8-DEV1');
    final scrRepo = LocalScreeningRepository(db: db, deviceId: 'P8-DEV1');
    final child = await childRepo.registerChild(
      displayName: 'Confidential Name',
      currentAwcId: awc.id,
      registrationDate: DateTime.utc(2026, 10, 3),
    );
    await scrRepo.addScreening(
      childId: child.id,
      awcId: awc.id,
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 10, 3),
      classification: NutritionalClassification.normal,
    );

    var failFirst = true;
    final remote = _FakeSyncRemoteClient(
      nextCursor: 'srv-cur-99',
      onPush: (batch) {
        final out = <SyncPushItemResult>[];
        for (var i = 0; i < batch.length; i++) {
          if (failFirst && i == batch.length - 1) {
            out.add(
              SyncPushItemResult(
                idempotencyKey: batch[i].idempotencyKey,
                outcome: RemotePushOutcome.recoverableFailure,
                errorCode: 'HTTP_503',
                errorSummary: 'Service temporarily unavailable.',
              ),
            );
          } else {
            out.add(
              SyncPushItemResult(
                idempotencyKey: batch[i].idempotencyKey,
                outcome: RemotePushOutcome.synced,
              ),
            );
          }
        }
        return out;
      },
    );

    final engine = SyncEngine(db: db, remote: remote);
    final first = await engine.runSync();
    expect(first.failed, 1);
    expect(first.pushedSynced, greaterThanOrEqualTo(1));
    expect(remote.pullCalls, 0);

    final failedSnap = await engine.getStatusSnapshot();
    expect(failedSnap.failedCount, 1);
    final failedItem = failedSnap.items.single;
    expect(failedItem.retryCount, 1);
    expect(failedItem.nextRetryAt, isNotNull);
    expect(failedItem.lastErrorCode, 'HTTP_503');
    expect(failedItem.lastErrorSummary, isNot(contains('Confidential')));

    // Immediate non-forced retry respects exponential backoff (does not push).
    failFirst = false;
    final skipped = await engine.runSync(forceRetryFailed: false);
    expect(skipped.pushedSynced, 0);
    expect((await engine.getStatusSnapshot()).failedCount, 1);

    // Manual forced retry pushes and clears failure.
    final retried = await engine.runSync(forceRetryFailed: true);
    expect(retried.failed, 0);
    expect(retried.pushedSynced, 1);
    expect((await engine.getStatusSnapshot()).waitingCount, 0);
  });

  test('409 conflict marks CONFLICT until explicitly resolved', () async {
    final (db, awc) = await _createMemoryDb();
    addTearDown(db.close);
    final childRepo = LocalChildrenRepository(db: db, deviceId: 'P8-DEV1');
    await childRepo.registerChild(
      displayName: 'Conflict Child',
      currentAwcId: awc.id,
      registrationDate: DateTime.utc(2026, 10, 4),
    );

    final remote = _FakeSyncRemoteClient(
      onPush: (batch) => [
        for (final item in batch)
          SyncPushItemResult(
            idempotencyKey: item.idempotencyKey,
            outcome: RemotePushOutcome.conflict,
            errorCode: 'HTTP_409',
            errorSummary: 'Record updated on server; manual review required.',
          ),
      ],
    );

    final engine = SyncEngine(db: db, remote: remote);
    final res = await engine.runSync();
    expect(res.conflicts, greaterThanOrEqualTo(1));

    final snap = await engine.getStatusSnapshot();
    expect(snap.conflictCount, res.conflicts);
    expect(snap.failedCount, 0);

    for (final item in snap.items) {
      await engine.markConflictResolved(item.id);
    }
    final after = await engine.getStatusSnapshot();
    expect(after.conflictCount, 0);
    expect(after.syncedCount, res.conflicts);
  });

  test('401 unauthorised keeps queue PENDING and skips cursor update',
      () async {
    final (db, awc) = await _createMemoryDb();
    addTearDown(db.close);
    final childRepo = LocalChildrenRepository(db: db, deviceId: 'P8-DEV1');
    await childRepo.registerChild(
      displayName: 'Auth Retry Child',
      currentAwcId: awc.id,
      registrationDate: DateTime.utc(2026, 10, 6),
    );

    final remote = _FakeSyncRemoteClient(
      onPush: (batch) => [
        for (final item in batch)
          SyncPushItemResult(
            idempotencyKey: item.idempotencyKey,
            outcome: RemotePushOutcome.unauthorised,
          ),
      ],
    );

    final engine = SyncEngine(db: db, remote: remote);
    final res = await engine.runSync();
    expect(res.authExpired, isTrue);
    expect(res.pushedSynced, 0);
    expect(remote.pullCalls, 0);

    final snap = await engine.getStatusSnapshot();
    expect(snap.pendingCount, greaterThanOrEqualTo(1));
    expect(snap.failedCount, 0);
    expect(snap.lastSuccessfulSyncAt, isNull);
    expect(snap.items.first.lastErrorCode, 'AUTH_EXPIRED');
  });

  test('dbDashboardSummaryProvider reconciles live SQLite nutrition counts',
      () async {
    final (db, awc) = await _createMemoryDb();
    addTearDown(db.close);
    final childRepo = LocalChildrenRepository(db: db, deviceId: 'P8-DEV1');
    final scrRepo = LocalScreeningRepository(db: db, deviceId: 'P8-DEV1');

    final cSam = await childRepo.registerChild(
      displayName: 'Child SAM',
      currentAwcId: awc.id,
      registrationDate: DateTime.utc(2026, 4, 1),
    );
    final cMam = await childRepo.registerChild(
      displayName: 'Child MAM',
      currentAwcId: awc.id,
      registrationDate: DateTime.utc(2026, 4, 2),
    );
    final cNormal = await childRepo.registerChild(
      displayName: 'Child Normal',
      currentAwcId: awc.id,
      registrationDate: DateTime.utc(2026, 4, 3),
    );
    await childRepo.registerChild(
      displayName: 'Child Unassessed',
      currentAwcId: awc.id,
      registrationDate: DateTime.utc(2026, 4, 4),
    );

    await scrRepo.addScreening(
      childId: cSam.id,
      awcId: awc.id,
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 10, 10),
      classification: NutritionalClassification.sam,
    );
    await scrRepo.addScreening(
      childId: cMam.id,
      awcId: awc.id,
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 10, 12),
      classification: NutritionalClassification.mam,
    );
    await scrRepo.addScreening(
      childId: cNormal.id,
      awcId: awc.id,
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 10, 15),
      classification: NutritionalClassification.normal,
    );

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        deviceIdProvider.overrideWithValue('P8-DEV1'),
      ],
    );
    addTearDown(container.dispose);

    final kpi = await container.read(dbDashboardSummaryProvider.future);
    expect(kpi.totalRegisteredChildren, 4);
    expect(kpi.totalChildren, 3); // strictly screened in Visit 2
    expect(kpi.samCount, 1);
    expect(kpi.mamCount, 1);
    expect(kpi.normalCount, 1);
    expect(kpi.notAssessedCount, 0);
    expect(kpi.completedFollowUps, 3);
    expect(kpi.pendingFollowUps, 1);
    expect(kpi.recentChild?.id, cNormal.id);
  });

  test('SyncEngine always uploads CHILD before SCREENING before FOLLOW_UP_OUTCOME even with scrambled timestamps',
      () async {
    final (db, _) = await _createMemoryDb();
    addTearDown(db.close);

    final base = DateTime.utc(2026, 12, 31, 10, 0);
    // Intentionally insert FOLLOW_UP_OUTCOME oldest, SCREENING middle, CHILD newest.
    await db.syncAndAuditDao.enqueueSync(
      SyncQueueCompanion.insert(
        id: 'ord-fu',
        clientMutationId: 'mut-fu',
        deviceId: 'DEV',
        entityType: 'FOLLOW_UP_OUTCOME',
        entityId: 'fu-1',
        operationType: 'UPDATE',
        payloadJson: '{}',
        idempotencyKey: 'idem-fu',
        syncState: SyncQueueState.pending.code,
        createdAt: base,
        updatedAt: base,
      ),
    );
    await db.syncAndAuditDao.enqueueSync(
      SyncQueueCompanion.insert(
        id: 'ord-scr',
        clientMutationId: 'mut-scr',
        deviceId: 'DEV',
        entityType: 'SCREENING',
        entityId: 'scr-1',
        operationType: 'CREATE',
        payloadJson: '{}',
        idempotencyKey: 'idem-scr',
        syncState: SyncQueueState.pending.code,
        createdAt: base.add(const Duration(seconds: 5)),
        updatedAt: base,
      ),
    );
    await db.syncAndAuditDao.enqueueSync(
      SyncQueueCompanion.insert(
        id: 'ord-ch',
        clientMutationId: 'mut-ch',
        deviceId: 'DEV',
        entityType: 'CHILD',
        entityId: 'ch-1',
        operationType: 'CREATE',
        payloadJson: '{}',
        idempotencyKey: 'idem-ch',
        syncState: SyncQueueState.pending.code,
        createdAt: base.add(const Duration(seconds: 10)),
        updatedAt: base,
      ),
    );

    final seenOrder = <String>[];
    final remote = _FakeSyncRemoteClient(
      onPush: (batch) {
        for (final item in batch) {
          seenOrder.add(item.entityType);
        }
        return [
          for (final item in batch)
            SyncPushItemResult(
              idempotencyKey: item.idempotencyKey,
              outcome: RemotePushOutcome.synced,
            ),
        ];
      },
    );

    final engine = SyncEngine(db: db, remote: remote, batchSize: 1);
    await engine.runSync();
    await engine.runSync();
    await engine.runSync();
    expect(seenOrder, ['CHILD', 'SCREENING', 'FOLLOW_UP_OUTCOME']);
  });
}

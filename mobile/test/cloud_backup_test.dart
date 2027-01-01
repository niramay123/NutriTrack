import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutritrack_mobile/core/database/app_database.dart';
import 'package:nutritrack_mobile/core/database/bootstrap.dart';
import 'package:nutritrack_mobile/core/database/local_repositories.dart';
import 'package:nutritrack_mobile/core/sync/cloud_backup_service.dart';
import 'package:nutritrack_mobile/core/sync/sync_engine.dart';
import 'package:nutritrack_mobile/shared/domain/nutritrack_enums.dart';

class _RecordingRemote implements SyncRemoteClient {
  final List<SyncQueueData> received = [];

  @override
  Future<List<SyncPushItemResult>> pushBatch(List<SyncQueueData> batch) async {
    received.addAll(batch);
    return [
      for (final item in batch)
        SyncPushItemResult(
          idempotencyKey: item.idempotencyKey,
          outcome: RemotePushOutcome.synced,
        ),
    ];
  }

  @override
  Future<SyncPullResult> pullSince(String? cursor) async =>
      SyncPullResult(nextCursor: cursor ?? '10', appliedCount: 0);
}

void main() {
  test('queueFullLocalBackfill upgrades legacy minimal payloads and drains cleanly',
      () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await bootstrapDatabase(db);

    final children = LocalChildrenRepository(db: db, deviceId: 'BK-DEV1');
    final screenings = LocalScreeningRepository(db: db, deviceId: 'BK-DEV1');
    final awc = await children.ensureAwc(name: 'Dhanpur No. 1', code: 'AWC-003');
    final child = await children.registerChild(
      displayName: 'Backup Test Child',
      currentAwcId: awc.id,
      registrationDate: DateTime.utc(2026, 5, 10),
      dob: DateTime.utc(2023, 2, 14),
      gender: Gender.female,
    );
    await screenings.addScreening(
      childId: child.id,
      awcId: awc.id,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 5, 10),
      weightKg: 9.1,
      heightCm: 80.5,
      muacCm: 11.8,
      classification: NutritionalClassification.sam,
      treatmentGiven: TriStateFlag.yes,
      treatmentDescription: 'IFA syrup',
      isReferred: TriStateFlag.yes,
      referredLocationRaw: 'NRC Taloda',
    );

    // Simulate legacy minimal payload on the child queue entry.
    await (db.update(db.syncQueue)
          ..where((q) => q.entityType.equals('CHILD')))
        .write(
      const SyncQueueCompanion(
        payloadJson: Value('{"id":"minimal-only"}'),
      ),
    );

    final remote = _RecordingRemote();
    final backup = CloudBackupService(
      db: db,
      deviceId: 'BK-DEV1',
      remote: remote,
    );
    final queued = await backup.queueFullLocalBackfill();
    expect(queued, greaterThanOrEqualTo(3)); // child + screening + outcome

    final res = await backup.syncAllToCloud();
    expect(res.failed, 0);
    expect(res.authExpired, isFalse);
    expect(res.pushedSynced, greaterThanOrEqualTo(3));

    final childPayload = jsonDecode(
      remote.received
          .firstWhere((r) => r.entityType == 'CHILD')
          .payloadJson,
    ) as Map<String, dynamic>;
    expect(childPayload['displayName'], 'Backup Test Child');
    expect(childPayload['dob'], '2023-02-14');
    expect(childPayload['gender'], 'FEMALE');

    final scrPayload = jsonDecode(
      remote.received
          .firstWhere((r) => r.entityType == 'SCREENING')
          .payloadJson,
    ) as Map<String, dynamic>;
    expect(scrPayload['weightKg'], 9.1);
    expect(scrPayload['heightCm'], 80.5);
    expect(scrPayload['muacCm'], 11.8);
    expect(scrPayload['treatmentDescription'], 'IFA syrup');
    expect(scrPayload['referredLocationRaw'], 'NRC Taloda');

    // Re-running backfill after everything is SYNCED queues 0 duplicates!
    expect(await backup.queueFullLocalBackfill(), 0);
  });
}

import 'dart:convert';

import 'package:drift/drift.dart';

import '../../shared/domain/nutritrack_enums.dart';
import '../database/app_database.dart';
import '../utils/normaliser.dart';
import 'http_sync_remote_client.dart';
import 'sync_engine.dart';

class CloudRestoreSummary {
  const CloudRestoreSummary({
    required this.locations,
    required this.children,
    required this.screenings,
    required this.followUps,
  });

  final int locations;
  final int children;
  final int screenings;
  final int followUps;
}

/// Bridges local SQLite and Neon PostgreSQL for:
/// 1. Backfilling existing on-device records (idempotently, zero duplicates).
/// 2. Draining the entire `sync_queue` in batches with progress callbacks.
/// 3. Restoring a full RBAC-scoped cloud snapshot onto a new/reset phone.
class CloudBackupService {
  CloudBackupService({
    required this.db,
    required this.deviceId,
    required this.remote,
  });

  final AppDatabase db;
  final String deviceId;
  final SyncRemoteClient remote;

  /// Scans local SQLite and ensures every existing child, screening, and
  /// follow-up outcome has a full-payload `sync_queue` entry ready to upload.
  /// Upgrades legacy minimal-ID queue items in place so older local data
  /// (e.g. from before cloud sync was wired) uploads cleanly with all fields.
  Future<int> queueFullLocalBackfill() async {
    final now = DateTime.now().toUtc();
    var queued = 0;

    final locations = {
      for (final l in await db.select(db.locations).get()) l.id: l,
    };
    final allAliases = await db.select(db.childNameAliases).get();
    final aliasesByChild = <String, List<String>>{};
    for (final a in allAliases) {
      aliasesByChild.putIfAbsent(a.childId, () => []).add(a.aliasName);
    }
    final allTreatments = await db.select(db.treatmentRecords).get();
    final treatmentByScr = <String, TreatmentRecord>{};
    for (final t in allTreatments) {
      treatmentByScr.putIfAbsent(t.screeningRecordId, () => t);
    }
    final allReferrals = await db.select(db.referralRecords).get();
    final referralByScr = <String, ReferralRecord>{};
    for (final r in allReferrals) {
      referralByScr.putIfAbsent(r.screeningRecordId, () => r);
    }

    final existingQueue = await db.select(db.syncQueue).get();
    final queueByKey = {for (final q in existingQueue) q.idempotencyKey: q};
    final syncedEntityKeys = <String>{
      for (final q in existingQueue)
        if (q.syncState == SyncQueueState.synced.code)
          '${q.entityType}|${q.entityId}|${q.operationType}',
    };
    final unsyncedByEntity = <String, SyncQueueData>{
      for (final q in existingQueue)
        if (q.syncState != SyncQueueState.synced.code)
          '${q.entityType}|${q.entityId}|${q.operationType}': q,
    };

    Future<void> ensureFullItem({
      required String idempotencyKey,
      required String entityType,
      required String entityId,
      required String operationType,
      required Map<String, dynamic> payload,
      required DateTime createdAt,
    }) async {
      final entityKey = '$entityType|$entityId|$operationType';
      if (syncedEntityKeys.contains(entityKey)) return;
      final json = jsonEncode(payload);

      // Upgrade any legacy minimal-payload item already waiting in sync_queue
      // AND enforce strict FK ordering (CHILD -> SCREENING -> FOLLOW_UP_OUTCOME).
      final existing = unsyncedByEntity[entityKey];
      if (existing != null) {
        await (db.update(db.syncQueue)..where((q) => q.id.equals(existing.id)))
            .write(
          SyncQueueCompanion(
            payloadJson: Value(json),
            syncState: Value(SyncQueueState.pending.code),
            nextRetryAt: const Value(null),
            lastErrorCode: const Value(null),
            lastErrorSummary: const Value(null),
            createdAt: Value(createdAt),
            updatedAt: Value(now),
          ),
        );
        queued++;
        return;
      }

      if (queueByKey.containsKey(idempotencyKey)) return;

      await db.syncAndAuditDao.enqueueSync(
        SyncQueueCompanion.insert(
          id: 'q-$idempotencyKey',
          clientMutationId: idempotencyKey,
          deviceId: deviceId,
          entityType: entityType,
          entityId: entityId,
          operationType: operationType,
          payloadJson: json,
          idempotencyKey: idempotencyKey,
          syncState: SyncQueueState.pending.code,
          createdAt: createdAt,
          updatedAt: now,
        ),
      );
      queued++;
    }

    // 1. Children first (preserves foreign keys for screenings & follow-ups)
    final children = await (db.select(db.children)
          ..orderBy([(c) => OrderingTerm.asc(c.createdAt)]))
        .get();
    for (var i = 0; i < children.length; i++) {
      final c = children[i];
      await ensureFullItem(
        idempotencyKey: 'backfill-child-${c.id}',
        entityType: 'CHILD',
        entityId: c.id,
        operationType: SyncOperationType.create.code,
        createdAt: DateTime.fromMillisecondsSinceEpoch(1000000 + i, isUtc: true),
        payload: {
          'id': c.id,
          'permanentChildId': c.permanentChildId,
          'displayName': c.displayName,
          'dob': c.dob?.toIso8601String().substring(0, 10),
          'dobIsEstimated': c.dobIsEstimated,
          'gender': c.gender,
          'guardianName': c.guardianName,
          'guardianRelation': c.guardianRelation,
          'guardianContact': c.guardianContact,
          'currentAwcId': c.currentAwcId,
          'awcName': locations[c.currentAwcId]?.name,
          'registrationDate':
              c.registrationDate.toIso8601String().substring(0, 10),
          'registrationSource': c.registrationSource,
          'isArchived': c.isArchived,
          'archiveReason': c.archiveReason,
          'aliases': aliasesByChild[c.id] ?? const <String>[],
        },
      );
    }

    // 2. Screenings second (include treatment, referral, 4Ds, ADR-012 precision)
    final screenings = await (db.select(db.screeningRecords)
          ..orderBy([
            (s) => OrderingTerm.asc(s.screeningDate),
            (s) => OrderingTerm.asc(s.createdAt),
          ]))
        .get();
    for (var i = 0; i < screenings.length; i++) {
      final s = screenings[i];
      final tr = treatmentByScr[s.id];
      final rr = referralByScr[s.id];
      await ensureFullItem(
        idempotencyKey: 'backfill-scr-${s.id}',
        entityType: 'SCREENING',
        entityId: s.id,
        operationType: SyncOperationType.create.code,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(20000000 + i, isUtc: true),
        payload: {
          'id': s.id,
          'childId': s.childId,
          'awcId': s.awcId,
          'awcName': locations[s.awcId]?.name,
          'cycleId': s.cycleId,
          'screeningYear': s.screeningYear,
          'visitType': s.visitType,
          'screeningDate': s.screeningDate.toIso8601String().substring(0, 10),
          'screeningDatePrecision': s.screeningDatePrecision,
          'screeningMonthLabel': s.screeningMonthLabel,
          'reportedAgeRaw': s.reportedAgeRaw,
          'heightCm': s.heightCm,
          'weightKg': s.weightKg,
          'muacCm': s.muacCm,
          'headCircumferenceCm': s.headCircumferenceCm,
          'sdScoreRaw': s.sdScoreRaw,
          'bilateralPittingOedema': s.bilateralPittingOedema,
          'classification': s.classification,
          'immunizationStatus': s.immunizationStatus,
          'defectsAtBirthCode': s.defectsAtBirthCode,
          'deficienciesCode': s.deficienciesCode,
          'diseasesCode': s.diseasesCode,
          'developmentalDelaysCode': s.developmentalDelaysCode,
          'otherObservations': s.otherObservations,
          'remarks': s.remarks,
          'sourceType': s.sourceType,
          'isSuperseded': s.isSuperseded,
          'supersedesRecordId': s.supersedesRecordId,
          'correctionReason': s.correctionReason,
          if (tr != null) 'treatmentGiven': tr.treatmentGiven,
          if (tr != null) 'treatmentDescription': tr.description,
          if (rr != null) 'isReferred': rr.isReferred,
          if (rr != null) 'referredLocationRaw': rr.referredLocationRaw,
          if (rr != null) 'feedbackStatus': rr.feedbackStatus,
        },
      );
    }

    // 3. Follow-up outcomes last
    final outcomes = await db.select(db.followUpOutcomes).get();
    for (var i = 0; i < outcomes.length; i++) {
      final f = outcomes[i];
      await ensureFullItem(
        idempotencyKey: 'backfill-fu-${f.id}',
        entityType: 'FOLLOW_UP_OUTCOME',
        entityId: f.id,
        operationType: SyncOperationType.update.code,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(40000000 + i, isUtc: true),
        payload: {
          'id': f.id,
          'childId': f.childId,
          'awcId': f.awcId,
          'awcName': locations[f.awcId]?.name,
          'cycleId': f.cycleId,
          'outcome': f.outcome,
          'screeningRecordId': f.screeningRecordId,
          'outcomeDate': f.outcomeDate.toIso8601String().substring(0, 10),
          'notes': f.notes,
        },
      );
    }

    return queued;
  }

  /// Loops [SyncEngine.runSync] in small Render-friendly batches of 25 until all
  /// pending items are uploaded (or a failure/auth expiry stops the run).
  Future<SyncRunResult> syncAllToCloud({
    void Function(int syncedSoFar, int remaining)? onProgress,
    int batchSize = 25,
  }) async {
    final engine = SyncEngine(db: db, remote: remote, batchSize: batchSize);
    var totalSynced = 0;
    var totalFailed = 0;
    var totalConflicts = 0;
    var pulledCount = 0;
    var authExpired = false;

    for (var round = 0; round < 500; round++) {
      final before = await engine.getStatusSnapshot();
      if (before.waitingCount == 0 && round > 0) break;
      final res = await engine.runSync(forceRetryFailed: true);
      totalSynced += res.pushedSynced;
      totalFailed += res.failed;
      totalConflicts += res.conflicts;
      pulledCount = res.pulledCount;
      authExpired = res.authExpired;

      final after = await engine.getStatusSnapshot();
      onProgress?.call(totalSynced, after.waitingCount);

      if (authExpired || res.failed > 0 || after.waitingCount == 0) break;
      if (res.pushedSynced == 0 && res.conflicts == 0) break;
    }

    return SyncRunResult(
      pushedSynced: totalSynced,
      failed: totalFailed,
      conflicts: totalConflicts,
      authExpired: authExpired,
      pulledCount: pulledCount,
    );
  }

  /// Restores an RBAC-scoped snapshot from Neon PostgreSQL into local SQLite
  /// without re-enqueueing restored rows into `sync_queue`.
  Future<CloudRestoreSummary> restoreFromCloud() async {
    if (remote is! HttpSyncRemoteClient) {
      throw UnsupportedError('Cloud restore requires a configured backend URL.');
    }
    final snap = await (remote as HttpSyncRemoteClient).fetchSnapshot();
    final locs = (snap['locations'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final children = (snap['children'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final aliases = (snap['aliases'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final screenings = (snap['screenings'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final transitions = (snap['transitions'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final treatments = (snap['treatments'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final referrals = (snap['referrals'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final outcomes = (snap['followUpOutcomes'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final nextCursor = snap['nextCursor'] as String? ?? '0';

    DateTime parseDt(dynamic v, DateTime fallback) {
      if (v == null) return fallback;
      return DateTime.tryParse(v.toString())?.toUtc() ?? fallback;
    }

    DateTime? parseOptDt(dynamic v) {
      if (v == null) return null;
      return DateTime.tryParse(v.toString())?.toUtc();
    }

    double? parseNum(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString());
    }

    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      for (final l in locs) {
        final name = l['name']?.toString() ?? 'Unknown AWC';
        await db.into(db.locations).insertOnConflictUpdate(
              LocationsCompanion.insert(
                id: l['id'] as String,
                code: Value(l['code'] as String?),
                type: l['type'] as String? ?? 'AWC',
                name: name,
                normalisedName: l['normalisedName'] as String? ??
                    normaliseLocationForComparison(name),
                parentId: Value(l['parentId'] as String?),
                isActive: Value((l['active'] as bool?) ?? true),
                createdAt: parseDt(l['createdAt'], now),
                updatedAt: parseDt(l['updatedAt'], now),
              ),
            );
      }

      for (final c in children) {
        final name = c['displayName']?.toString() ?? 'Unnamed';
        await db.into(db.children).insertOnConflictUpdate(
              ChildrenCompanion.insert(
                id: c['id'] as String,
                permanentChildId: c['permanentChildId'] as String,
                displayName: name,
                normalisedName: c['normalisedName'] as String? ??
                    normaliseNameForComparison(name),
                dob: Value(parseOptDt(c['dob'])),
                dobIsEstimated: Value((c['dobIsEstimated'] as bool?) ?? false),
                gender: Value(c['gender'] as String? ?? 'UNKNOWN'),
                guardianName: Value(c['guardianName'] as String?),
                guardianNormalisedName:
                    Value(c['guardianNormalisedName'] as String?),
                guardianRelation: Value(c['guardianRelation'] as String?),
                guardianContact: Value(c['guardianContact'] as String?),
                currentAwcId: c['currentAwcId'] as String,
                registrationDate: parseDt(c['registrationDate'], now),
                registrationSource:
                    c['registrationSource'] as String? ?? 'FIELD_APP',
                mergedIntoChildId: Value(c['mergedIntoChildId'] as String?),
                isArchived: Value((c['archived'] as bool?) ?? false),
                archivedAt: Value(parseOptDt(c['archivedAt'])),
                archiveReason: Value(c['archiveReason'] as String?),
                version: Value((c['version'] as num?)?.toInt() ?? 1),
                createdDeviceId: c['createdDeviceId'] as String? ?? 'SERVER',
                createdAt: parseDt(c['createdAt'], now),
                updatedAt: parseDt(c['updatedAt'], now),
              ),
            );
      }

      for (final a in aliases) {
        final aliasName = a['aliasName']?.toString() ?? '';
        if (aliasName.isEmpty) continue;
        await db.into(db.childNameAliases).insertOnConflictUpdate(
              ChildNameAliasesCompanion.insert(
                id: a['id'] as String,
                childId: a['childId'] as String,
                aliasName: aliasName,
                normalisedAlias: a['normalisedAlias'] as String? ??
                    normaliseNameForComparison(aliasName),
                aliasType: a['aliasType'] as String? ?? 'IMPORT_VARIANT',
                createdAt: parseDt(a['createdAt'], now),
              ),
            );
      }

      for (final s in screenings) {
        await db.into(db.screeningRecords).insertOnConflictUpdate(
              ScreeningRecordsCompanion.insert(
                id: s['id'] as String,
                childId: s['childId'] as String,
                awcId: s['awcId'] as String,
                cycleId: s['cycleId'] as String,
                screeningYear: s['screeningYear'] as String? ?? '2026-27',
                visitType: s['visitType'] as String? ?? 'VISIT_1',
                screeningDate: parseDt(s['screeningDate'], now),
                screeningDatePrecision:
                    Value(s['screeningDatePrecision'] as String? ?? 'DAY'),
                screeningMonthLabel:
                    Value(s['screeningMonthLabel'] as String?),
                reportedAgeRaw: Value(s['reportedAgeRaw'] as String?),
                heightCm: Value(parseNum(s['heightCm'])),
                weightKg: Value(parseNum(s['weightKg'])),
                muacCm: Value(parseNum(s['muacCm'])),
                headCircumferenceCm: Value(parseNum(s['headCircumferenceCm'])),
                sdScoreRaw: Value(s['sdScoreRaw'] as String?),
                bilateralPittingOedema:
                    Value(s['bilateralPittingOedema'] as String? ?? 'UNKNOWN'),
                classification: s['classification'] as String? ?? 'NOT_ASSESSED',
                classificationConfirmedAt:
                    Value(parseOptDt(s['classificationConfirmedAt'])),
                immunizationStatus:
                    Value(s['immunizationStatus'] as String? ?? 'UNKNOWN'),
                defectsAtBirthCode: Value(s['defectsAtBirthCode'] as String?),
                deficienciesCode: Value(s['deficienciesCode'] as String?),
                diseasesCode: Value(s['diseasesCode'] as String?),
                developmentalDelaysCode:
                    Value(s['developmentalDelaysCode'] as String?),
                otherObservations: Value(s['otherObservations'] as String?),
                remarks: Value(s['remarks'] as String?),
                sourceType: s['sourceType'] as String? ?? 'FIELD_APP',
                supersedesRecordId: Value(s['supersedesRecordId'] as String?),
                correctionReason: Value(s['correctionReason'] as String?),
                isSuperseded: Value((s['superseded'] as bool?) ?? false),
                clientMutationId: s['clientMutationId'] as String,
                createdDeviceId: s['createdDeviceId'] as String? ?? 'SERVER',
                createdAt: parseDt(s['createdAt'], now),
              ),
            );
      }

      for (final t in transitions) {
        await db.into(db.statusTransitions).insertOnConflictUpdate(
              StatusTransitionsCompanion.insert(
                id: t['id'] as String,
                childId: t['childId'] as String,
                previousScreeningId:
                    Value(t['previousScreeningId'] as String?),
                currentScreeningId: t['currentScreeningId'] as String,
                previousClassification:
                    Value(t['previousClassification'] as String?),
                currentClassification: t['currentClassification'] as String,
                transitionCode: t['transitionCode'] as String,
                transitionCategory: t['transitionCategory'] as String,
                computedAt: parseDt(t['computedAt'], now),
              ),
            );
      }

      for (final tr in treatments) {
        await db.into(db.treatmentRecords).insertOnConflictUpdate(
              TreatmentRecordsCompanion.insert(
                id: tr['id'] as String,
                screeningRecordId: tr['screeningRecordId'] as String,
                treatmentGiven:
                    Value(tr['treatmentGiven'] as String? ?? 'UNKNOWN'),
                description: Value(tr['description'] as String?),
                createdAt: parseDt(tr['createdAt'], now),
              ),
            );
      }

      for (final rr in referrals) {
        await db.into(db.referralRecords).insertOnConflictUpdate(
              ReferralRecordsCompanion.insert(
                id: rr['id'] as String,
                screeningRecordId: rr['screeningRecordId'] as String,
                isReferred: Value(rr['isReferred'] as String? ?? 'UNKNOWN'),
                referredLocationRaw:
                    Value(rr['referredLocationRaw'] as String?),
                referredFacilityNormalised:
                    Value(rr['referredFacilityNormalised'] as String?),
                feedbackStatus: Value(rr['feedbackStatus'] as String?),
                notes: Value(rr['notes'] as String?),
                createdAt: parseDt(rr['createdAt'], now),
              ),
            );
      }

      for (final f in outcomes) {
        await db.screeningDao.upsertFollowUpOutcome(
          FollowUpOutcomesCompanion.insert(
            id: f['id'] as String,
            childId: f['childId'] as String,
            awcId: f['awcId'] as String,
            cycleId: f['cycleId'] as String,
            outcome: f['outcome'] as String? ?? 'PENDING',
            screeningRecordId: Value(f['screeningRecordId'] as String?),
            outcomeDate: parseDt(f['outcomeDate'], now),
            notes: Value(f['notes'] as String?),
            updatedAt: parseDt(f['updatedAt'], now),
          ),
        );
      }

      await db.into(db.appMeta).insertOnConflictUpdate(
            AppMetaCompanion.insert(
              key: 'sync_cursor',
              value: nextCursor,
              updatedAt: now,
            ),
          );
      await db.into(db.appMeta).insertOnConflictUpdate(
            AppMetaCompanion.insert(
              key: 'last_successful_sync_at',
              value: now.toIso8601String(),
              updatedAt: now,
            ),
          );
    });

    return CloudRestoreSummary(
      locations: locs.length,
      children: children.length,
      screenings: screenings.length,
      followUps: outcomes.length,
    );
  }
}

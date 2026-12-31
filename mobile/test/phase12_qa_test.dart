import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutritrack_mobile/core/database/app_database.dart';
import 'package:nutritrack_mobile/core/database/bootstrap.dart';
import 'package:nutritrack_mobile/core/database/local_repositories.dart';
import 'package:nutritrack_mobile/features/reports/reports_service.dart';
import 'package:nutritrack_mobile/shared/domain/nutritrack_enums.dart';
import 'package:nutritrack_mobile/shared/models/child_registry_models.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

void main() {
  test('v2 -> v3 migration preserves existing screenings & unlocks ADR-012 MONTH rows',
      () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final tmp = Directory.systemTemp.createTempSync('nutritrack_p12_v2v3_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    final dbFile = File('${tmp.path}/migrated.sqlite');

    // Create a genuine v2 SQLite database file lacking screening_date_precision & screening_month_label.
    final raw = sql.sqlite3.open(dbFile.path);
    raw.execute('PRAGMA user_version = 2;');
    raw.execute('''
      CREATE TABLE roles (id TEXT PRIMARY KEY, code TEXT NOT NULL UNIQUE, display_name TEXT NOT NULL);
      CREATE TABLE local_users (id TEXT PRIMARY KEY, staff_id TEXT NOT NULL UNIQUE, full_name TEXT NOT NULL, role_id TEXT NOT NULL REFERENCES roles(id), is_active INTEGER NOT NULL DEFAULT 1, last_login_at INTEGER, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL);
      CREATE TABLE locations (id TEXT PRIMARY KEY, code TEXT, type TEXT NOT NULL, name TEXT NOT NULL, normalised_name TEXT NOT NULL, parent_id TEXT, is_active INTEGER NOT NULL DEFAULT 1, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL);
      CREATE TABLE location_aliases (id TEXT PRIMARY KEY, location_id TEXT NOT NULL REFERENCES locations(id), alias_name TEXT NOT NULL, normalised_alias TEXT NOT NULL, source_import_batch_id TEXT, confirmed_by TEXT, confirmed_at INTEGER NOT NULL, UNIQUE(location_id, normalised_alias));
      CREATE TABLE children (id TEXT PRIMARY KEY, permanent_child_id TEXT NOT NULL UNIQUE, display_name TEXT NOT NULL, normalised_name TEXT NOT NULL, dob INTEGER, dob_is_estimated INTEGER NOT NULL DEFAULT 0, gender TEXT NOT NULL DEFAULT 'UNKNOWN', guardian_name TEXT, guardian_normalised_name TEXT, guardian_relation TEXT, guardian_contact TEXT, current_awc_id TEXT NOT NULL REFERENCES locations(id), registration_date INTEGER NOT NULL, registration_source TEXT NOT NULL, merged_into_child_id TEXT, is_archived INTEGER NOT NULL DEFAULT 0, archived_at INTEGER, archived_by TEXT, archive_reason TEXT, version INTEGER NOT NULL DEFAULT 1, created_by TEXT, created_device_id TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL);
      CREATE TABLE screening_cycles (id TEXT PRIMARY KEY, screening_year TEXT NOT NULL, cycle_type TEXT NOT NULL, label TEXT NOT NULL, start_date INTEGER NOT NULL, end_date INTEGER NOT NULL, is_active INTEGER NOT NULL DEFAULT 0, UNIQUE(screening_year, cycle_type));
      CREATE TABLE screening_records (id TEXT PRIMARY KEY, child_id TEXT NOT NULL REFERENCES children(id), awc_id TEXT NOT NULL REFERENCES locations(id), cycle_id TEXT NOT NULL REFERENCES screening_cycles(id), screening_year TEXT NOT NULL, visit_type TEXT NOT NULL, screening_date INTEGER NOT NULL, reported_age_raw TEXT, height_cm REAL, weight_kg REAL, muac_cm REAL, head_circumference_cm REAL, sd_score_raw TEXT, bilateral_pitting_oedema TEXT NOT NULL DEFAULT 'UNKNOWN', classification TEXT NOT NULL, classification_confirmed_by TEXT, classification_confirmed_at INTEGER, immunization_status TEXT NOT NULL DEFAULT 'UNKNOWN', defects_at_birth_code TEXT, deficiencies_code TEXT, diseases_code TEXT, developmental_delays_code TEXT, other_observations TEXT, remarks TEXT, source_type TEXT NOT NULL, source_import_row_id TEXT UNIQUE, supersedes_record_id TEXT, correction_reason TEXT, is_superseded INTEGER NOT NULL DEFAULT 0, client_mutation_id TEXT NOT NULL UNIQUE, created_by TEXT, created_device_id TEXT NOT NULL, created_at INTEGER NOT NULL);
      INSERT INTO locations VALUES ('awc-1','AWC-01','AWC','Dhanpur 3','dhanpur 3',NULL,1,1700000000,1700000000);
      INSERT INTO screening_cycles VALUES ('cyc-2026-27-v1','2026-27','VISIT_1','Visit 1',1775001600,1790726400,0);
      INSERT INTO screening_cycles VALUES ('cyc-2026-27-v2','2026-27','VISIT_2','Visit 2',1790812800,1806451200,1);
      INSERT INTO children VALUES ('c-1','NT-MIGR-0001','Kiran Padvi','kiran padvi',NULL,0,'MALE',NULL,NULL,NULL,NULL,'awc-1',1775865600,'FIELD_APP',NULL,0,NULL,NULL,NULL,1,NULL,'DEV1',1775865600,1775865600);
      INSERT INTO screening_records VALUES ('s-1','c-1','awc-1','cyc-2026-27-v1','2026-27','VISIT_1',1778371200,NULL,75.0,8.1,11.3,NULL,'<-3','N','SAM',NULL,NULL,'Y',NULL,NULL,NULL,NULL,NULL,NULL,'FIELD_APP',NULL,NULL,NULL,0,'mut-1',NULL,'DEV1',1778371200);
    ''');
    raw.close();

    // Open with Drift AppDatabase v3 — triggers onUpgrade(from: 2, to: 3).
    final db = AppDatabase(NativeDatabase(dbFile));
    addTearDown(db.close);

    final oldRows = await db.select(db.screeningRecords).get();
    expect(oldRows.length, 1);
    expect(oldRows.first.id, 's-1');
    expect(oldRows.first.screeningDatePrecision, 'DAY');
    expect(oldRows.first.screeningMonthLabel, isNull);

    // Ensure full tables exist for repository writes during follow-up.
    await db.customStatement('CREATE TABLE IF NOT EXISTS status_transitions (id TEXT PRIMARY KEY, child_id TEXT NOT NULL, previous_screening_id TEXT, current_screening_id TEXT NOT NULL UNIQUE, previous_classification TEXT, current_classification TEXT NOT NULL, transition_code TEXT NOT NULL, transition_category TEXT NOT NULL, computed_at INTEGER NOT NULL);');
    await db.customStatement('CREATE TABLE IF NOT EXISTS follow_up_outcomes (id TEXT PRIMARY KEY, child_id TEXT NOT NULL, awc_id TEXT NOT NULL, cycle_id TEXT NOT NULL, outcome TEXT NOT NULL, screening_record_id TEXT, outcome_date INTEGER NOT NULL, notes TEXT, recorded_by TEXT, updated_at INTEGER NOT NULL, UNIQUE(child_id, cycle_id));');
    await db.customStatement('CREATE TABLE IF NOT EXISTS audit_records (id TEXT PRIMARY KEY, actor_user_id TEXT, actor_role TEXT, device_id TEXT NOT NULL, source TEXT NOT NULL, action TEXT NOT NULL, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL, previous_values_json TEXT, new_values_json TEXT, reason TEXT, occurred_at INTEGER NOT NULL);');
    await db.customStatement('CREATE TABLE IF NOT EXISTS sync_queue (id TEXT PRIMARY KEY, client_mutation_id TEXT NOT NULL UNIQUE, device_id TEXT NOT NULL, user_id TEXT, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL, operation_type TEXT NOT NULL, payload_json TEXT NOT NULL, idempotency_key TEXT NOT NULL UNIQUE, sync_state TEXT NOT NULL, retry_count INTEGER NOT NULL DEFAULT 0, next_retry_at INTEGER, last_error_code TEXT, last_error_summary TEXT, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL);');

    final scrRepo = LocalScreeningRepository(db: db, deviceId: 'DEV1');
    await scrRepo.addScreening(
      childId: 'c-1',
      awcId: 'awc-1',
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 10, 1),
      screeningDatePrecision: 'MONTH',
      screeningMonthLabel: 'Oct 2026',
      classification: NutritionalClassification.mam,
    );

    final after = await db.select(db.screeningRecords).get();
    expect(after.length, 2);
    final v2 = after.firstWhere((r) => r.visitType == 'VISIT_2');
    expect(v2.screeningDatePrecision, 'MONTH');
    expect(v2.screeningMonthLabel, 'Oct 2026');
  });

  test('Scale benchmark: 1,500 children & screenings search, queue & report reconciliation',
      () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await bootstrapDatabase(db);

    final now = DateTime.utc(2026, 10, 15);
    final awcCount = 50;
    final totalChildren = 1500;

    await db.batch((b) {
      for (var i = 0; i < awcCount; i++) {
        b.insert(
          db.locations,
          LocationsCompanion.insert(
            id: 'awc-$i',
            code: Value('AWC-${i.toString().padLeft(2, '0')}'),
            type: LocationType.awc.code,
            name: 'Centre $i',
            normalisedName: 'centre $i',
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
      for (var i = 0; i < totalChildren; i++) {
        final cid = 'c-$i';
        final awcId = 'awc-${i % awcCount}';
        final cls = switch (i % 4) {
          0 => NutritionalClassification.sam.code,
          1 => NutritionalClassification.mam.code,
          2 => NutritionalClassification.normal.code,
          _ => NutritionalClassification.notAssessed.code,
        };
        b.insert(
          db.children,
          ChildrenCompanion.insert(
            id: cid,
            permanentChildId: 'NT-QA-${i.toString().padLeft(4, '0')}',
            displayName: i == 1234 ? 'Target Aarohi Padvi' : 'Child Record $i',
            normalisedName: i == 1234 ? 'target aarohi padvi' : 'child record $i',
            currentAwcId: awcId,
            registrationDate: now,
            registrationSource: RegistrationSource.fieldApp.code,
            createdDeviceId: 'QA-BENCH',
            createdAt: now,
            updatedAt: now,
          ),
        );
        b.insert(
          db.screeningRecords,
          ScreeningRecordsCompanion.insert(
            id: 's-$i',
            childId: cid,
            awcId: awcId,
            cycleId: 'cyc-2026-27-v2',
            screeningYear: '2026-27',
            visitType: ScreeningCycleType.visit2.code,
            screeningDate: now,
            classification: cls,
            sourceType: ScreeningSourceType.fieldApp.code,
            clientMutationId: 'mut-bench-$i',
            createdDeviceId: 'QA-BENCH',
            createdAt: now,
          ),
        );
      }
    });

    final childRepo = LocalChildrenRepository(db: db, deviceId: 'QA-BENCH');
    final searchSw = Stopwatch()..start();
    final found = await childRepo.querySummaries(
      const ChildRegistryFilter(query: 'Aarohi'),
    );
    searchSw.stop();
    expect(found.length, 1);
    expect(found.first.permanentChildId, 'NT-QA-1234');
    expect(searchSw.elapsedMilliseconds, lessThan(5000));

    final reports = ReportsQueryService(db: db, deviceId: 'QA-BENCH');
    final reportSw = Stopwatch()..start();
    final snap = await reports.buildSnapshot(
      const LiveReportFilter(screeningYear: '2026-27', visit: 'VISIT_2'),
    );
    reportSw.stop();
    expect(snap.uniqueChildren, totalChildren);
    expect(snap.selectedDistribution.sam, 375);
    expect(snap.selectedDistribution.mam, 375);
    expect(snap.selectedDistribution.normal, 375);
    expect(snap.selectedDistribution.notAssessed, 375);
    expect(reportSw.elapsedMilliseconds, lessThan(5000));

    // Print timings for Phase 12 QA checklist documentation.
    // ignore: avoid_print
    print(
      'PHASE12_BENCH search_ms=${searchSw.elapsedMilliseconds} report_ms=${reportSw.elapsedMilliseconds}',
    );
  });

  test('End-to-end rural workflow: register -> V1 screen -> AWC transfer -> V2 month-only screen',
      () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await bootstrapDatabase(db);

    final childRepo = LocalChildrenRepository(db: db, deviceId: 'RURAL-1');
    final scrRepo = LocalScreeningRepository(db: db, deviceId: 'RURAL-1');
    final awcOld = await childRepo.ensureAwc(name: 'Dhanpur 3', code: 'AWC-D3');
    final awcNew = await childRepo.ensureAwc(name: 'Amlad 4', code: 'AWC-A4');

    final child = await childRepo.registerChild(
      displayName: 'Kavita Vasave',
      currentAwcId: awcOld.id,
      registrationDate: DateTime.utc(2026, 4, 12),
      gender: Gender.female,
    );
    await scrRepo.addScreening(
      childId: child.id,
      awcId: awcOld.id,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 5, 14),
      classification: NutritionalClassification.sam,
    );
    await childRepo.transferChildAwc(
      childId: child.id,
      toAwcId: awcNew.id,
      effectiveDate: DateTime.utc(2026, 9, 25),
      reason: 'Family seasonal migration',
    );
    await scrRepo.addScreening(
      childId: child.id,
      awcId: awcNew.id,
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 11, 1),
      screeningDatePrecision: 'MONTH',
      screeningMonthLabel: 'Nov 2026',
      classification: NutritionalClassification.normal,
    );

    final profile = await childRepo.getProfileDetail(child.id);
    expect(profile, isNotNull);
    expect(profile!.permanentChildId, child.permanentChildId);
    expect(profile.currentAwcId, awcNew.id);
    expect(profile.screenings.length, 2);
    // Past screening preserves historical AWC snapshot (ADR-011).
    final v1 = profile.screenings.firstWhere((s) => s.visitType == 'VISIT_1');
    final v2 = profile.screenings.firstWhere((s) => s.visitType == 'VISIT_2');
    expect(v1.awcName, 'Dhanpur 3');
    expect(v2.awcName, 'Amlad 4');
    expect(v2.screeningMonthLabel, 'Nov 2026');
    expect(v2.transitionCode, 'SAM_TO_NORMAL');
    expect(v2.transitionCategory, StatusTransitionCategory.improved);
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutritrack_mobile/core/database/app_database.dart';
import 'package:nutritrack_mobile/core/database/awc_master_list.dart';
import 'package:nutritrack_mobile/core/database/bootstrap.dart';
import 'package:nutritrack_mobile/core/database/local_repositories.dart';
import 'package:nutritrack_mobile/features/imports/import_service.dart';
import 'package:nutritrack_mobile/features/imports/xlsx_reader.dart';
import 'package:nutritrack_mobile/features/reports/reports_service.dart';
import 'package:nutritrack_mobile/features/reports/visit_coverage_analytics.dart';
import 'package:nutritrack_mobile/features/reports/xlsx_exporter.dart';
import 'package:nutritrack_mobile/shared/domain/nutritrack_enums.dart';
import 'package:path/path.dart' as p;

void main() {
  test('140 canonical AWCs resolve every raw workbook spelling variant cleanly', () {
    expect(kMasterAwcs140.length, 140);
    expect(resolveCanonicalAwc('AWC Nawapur no 1'), isNull); // not in Taloda 140 list
    expect(resolveCanonicalAwc('AWC AMLAD 1')?.name, 'Amlad No. 1');
    expect(resolveCanonicalAwc('Navagao No.1')?.name, 'Navagaon No. 1');
    expect(resolveCanonicalAwc('Navagaon No1')?.name, 'Navagaon No. 1');
    expect(resolveCanonicalAwc('NAVAGAON NO-2')?.name, 'Navagaon No. 2');
    expect(resolveCanonicalAwc('AWC TALVE 1')?.name, 'Tadve No. 1');
    expect(resolveCanonicalAwc('Tadve No2')?.name, 'Tadve No. 2');
    expect(resolveCanonicalAwc('Chinoda mNo.4')?.name, 'Chinoda No. 4');
    expect(resolveCanonicalAwc('Danora No2 `')?.name, 'Danora No. 2');
    expect(resolveCanonicalAwc('Khardi Bhu')?.name, 'Khardi Bhud');
    expect(resolveCanonicalAwc('KHARDI KHURDA')?.name, 'Khardi Khurd');
    expect(resolveCanonicalAwc('Gopalpur Pu No.1')?.name, 'Gopalpur Pun No. 1');
    expect(resolveCanonicalAwc('ROZWA NO 2')?.name, 'Rozava No. 2');
    expect(resolveCanonicalAwc('SENDVAI[PADA')?.name, 'Sendvaipada');
    expect(resolveCanonicalAwc('ALVAN')?.name, 'Alwan');

    // Strictly preserve distinct numbered/sub-variant centres!
    expect(resolveCanonicalAwc('Ranipur')?.name, 'Ranipur');
    expect(resolveCanonicalAwc('Ranipur No. 1')?.name, 'Ranipur No. 1');
    expect(resolveCanonicalAwc('Ban')?.name, 'Ban');
    expect(resolveCanonicalAwc('New Ban No. 1')?.name, 'New Ban No. 1');
    expect(resolveCanonicalAwc('Khardi')?.name, 'Khardi');

    // Canonical pair helper (prevents stale "Different Anganwadi Centre" badges)
    expect(areSameCanonicalAwc('TAKLI', 'Takali'), isTrue);
    expect(areSameCanonicalAwc('GAYMUKHI', 'Gaymukhi'), isTrue);
    expect(areSameCanonicalAwc('AWC TALVE 1', 'Tadve No 1'), isTrue);
    expect(areSameCanonicalAwc('AWC KAZIPUR', 'Kazhipur'), isTrue);
    expect(areSameCanonicalAwc('Khardi', 'Khardi Bhud'), isFalse);
  });

  test('Legacy duplicate AWC rows consolidate safely to 140 canonical centres', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await bootstrapDatabase(db);

    final now = DateTime.utc(2026, 5, 1);
    await db.locationsDao.insertLocation(
      LocationsCompanion.insert(
        id: 'legacy-dup-1',
        type: LocationType.awc.code,
        name: 'AWC AMLAD 1',
        normalisedName: 'amlad 1',
        createdAt: now,
        updatedAt: now,
      ),
    );
    final childRepo = LocalChildrenRepository(db: db, deviceId: 'MIG-DEV');
    final child = await childRepo.registerChild(
      displayName: 'Test Child',
      currentAwcId: 'legacy-dup-1',
      registrationDate: now,
    );

    final merged = await reconcileExistingAwcsToMaster140(db);
    expect(merged, 1);
    expect((await db.locationsDao.listByType(LocationType.awc.code)).length, 140);
    final reloaded = await db.childrenDao.findById(child.id);
    expect(reloaded!.currentAwcId, resolveCanonicalAwc('Amlad No. 1')!.id);
  });

  test('Inferred visit-coverage rules & 5-sheet XLSX export work with zero PII', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await bootstrapDatabase(db);
    await ensureMasterAwcsSeeded(db);

    final childRepo = LocalChildrenRepository(db: db, deviceId: 'COV-DEV');
    final scrRepo = LocalScreeningRepository(db: db, deviceId: 'COV-DEV');
    final awcVisitedBoth = resolveCanonicalAwc('Sawarpada No. 1')!.id;
    final awcV1Only = resolveCanonicalAwc('Dhanpur No. 1')!.id;

    // 1. cInfHealthy: V1 SAM at AWC visited in V2, NOT present in V2 -> INFERRED_HEALTHY
    final cInfHealthy = await childRepo.registerChild(
      displayName: 'Private Name One',
      currentAwcId: awcVisitedBoth,
      registrationDate: DateTime.utc(2026, 4, 10),
    );
    await scrRepo.addScreening(
      childId: cInfHealthy.id,
      awcId: awcVisitedBoth,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 4, 10),
      classification: NutritionalClassification.sam,
    );

    // 2. cRepeated: V1 MAM & V2 MAM at awcVisitedBoth -> REPEATED
    final cRepeated = await childRepo.registerChild(
      displayName: 'Private Name Two',
      currentAwcId: awcVisitedBoth,
      registrationDate: DateTime.utc(2026, 5, 1),
    );
    await scrRepo.addScreening(
      childId: cRepeated.id,
      awcId: awcVisitedBoth,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 5, 1),
      classification: NutritionalClassification.mam,
    );
    await scrRepo.addScreening(
      childId: cRepeated.id,
      awcId: awcVisitedBoth,
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 10, 1),
      screeningDatePrecision: 'MONTH',
      screeningMonthLabel: 'Oct 2026',
      classification: NutritionalClassification.mam,
    );

    // 3. cNewV2: V2 only at awcVisitedBoth (V1 visited -> was healthy/absent in V1)
    final cNewV2 = await childRepo.registerChild(
      displayName: 'Private Name Three',
      currentAwcId: awcVisitedBoth,
      registrationDate: DateTime.utc(2026, 11, 1),
    );
    await scrRepo.addScreening(
      childId: cNewV2.id,
      awcId: awcVisitedBoth,
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 11, 1),
      screeningDatePrecision: 'MONTH',
      screeningMonthLabel: 'Nov 2026',
      classification: NutritionalClassification.sam,
    );

    // 4. cPending: V1 MAM at awcV1Only (NOT visited in V2 -> PENDING_AWC_UNVISITED)
    final cPending = await childRepo.registerChild(
      displayName: 'Private Name Four',
      currentAwcId: awcV1Only,
      registrationDate: DateTime.utc(2026, 6, 1),
    );
    await scrRepo.addScreening(
      childId: cPending.id,
      awcId: awcV1Only,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 6, 1),
      classification: NutritionalClassification.mam,
    );

    final svc = ReportsQueryService(db: db, deviceId: 'COV-DEV');
    final snap = await svc.buildSnapshot(const LiveReportFilter(visit: 'ALL'));
    final t = snap.coverage.totals;

    expect(t.totalAwcs, 140);
    expect(t.awcsVisitedV1, 2);
    expect(t.awcsVisitedV2, 1);
    expect(t.awcsPendingV2, 1);
    expect(t.repeatedTotal, 1);
    expect(t.inferredHealthyFromSam, 1);
    expect(t.pendingFromMam, 1);
    expect(t.newInV2HealthyOrAbsentV1, 1);

    // Filter test: cohort = INFERRED_HEALTHY returns only cInfHealthy
    final filteredSnap = await svc.buildSnapshot(
      LiveReportFilter(
        visit: 'ALL',
        cohortFilter: ChildCohortStatus.inferredHealthy.code,
      ),
    );
    expect(filteredSnap.uniqueChildren, 1);

    // Multi-sheet XLSX export check (5 valid XML sheets, zero child PII!)
    final bytes = buildReportXlsxBytes(snap);
    final archive = ZipDecoder().decodeBytes(bytes);
    final names = archive.files.map((f) => f.name).toSet();
    expect(names, contains('xl/workbook.xml'));
    expect(names, contains('xl/worksheets/sheet1.xml'));
    expect(names, contains('xl/worksheets/sheet5.xml'));
    final wbXml = utf8.decode(
      archive.files.firstWhere((f) => f.name == 'xl/workbook.xml').content as List<int>,
    );
    expect(wbXml, contains('AWC Visit Coverage'));
    expect(wbXml, contains('Monthly Breakdown'));
    expect(wbXml, contains('Transitions'));
    expect(wbXml, contains('Child Cohort (No PII)'));

    final cohortXml = utf8.decode(
      archive.files.firstWhere((f) => f.name == 'xl/worksheets/sheet5.xml').content as List<int>,
    );
    expect(cohortXml, isNot(contains('Private Name One')));
    expect(cohortXml, isNot(contains('Private Name Two')));
    expect(cohortXml, contains('Inferred healthy'));
  });

  test('Real SAM_MAM 26-27.xlsx imports into exactly 140 canonical AWCs', () async {
    final wbFile = File(
      p.join(Directory.current.parent.path, 'docs', 'source-data', 'SAM_MAM 26-27.xlsx'),
    );
    final parsed = const XlsxWorkbookReader().parseBytes(
      bytes: wbFile.readAsBytesSync(),
      fileName: 'SAM_MAM 26-27.xlsx',
      monthOnlyForVisit2FollowUps: true,
    );
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await bootstrapDatabase(db);
    final childRepo = LocalChildrenRepository(db: db, deviceId: 'M140-DEV');
    final scrRepo = LocalScreeningRepository(db: db, deviceId: 'M140-DEV');
    final importer = ExcelImportService(
      db: db,
      childrenRepo: childRepo,
      screeningRepo: scrRepo,
      deviceId: 'M140-DEV',
    );
    await importer.commitWorkbook(workbook: parsed, treatWeightValuesAsKg: true);

    final activeAwcs = await db.locationsDao.listByType(LocationType.awc.code);
    expect(activeAwcs.length, 140);

    final svc = ReportsQueryService(db: db, deviceId: 'M140-DEV');
    final snap = await svc.buildSnapshot(const LiveReportFilter(visit: 'ALL'));
    final t = snap.coverage.totals;
    // ignore: avoid_print
    print(
      'REAL_140_COVERAGE total=${t.totalAwcs} v1=${t.awcsVisitedV1} v2=${t.awcsVisitedV2} '
      'both=${t.awcsVisitedBoth} pendingAwc=${t.awcsPendingV2} never=${t.awcsNeverVisited} '
      'repeated=${t.repeatedTotal} infHealthy=${t.inferredHealthyTotal} '
      '(SAM=${t.inferredHealthyFromSam},MAM=${t.inferredHealthyFromMam}) '
      'pending=${t.pendingUnvisitedTotal} newV2Visited=${t.newInV2HealthyOrAbsentV1} '
      'newV2Unvisited=${t.newInV2AwcUnvisitedV1}',
    );
    expect(t.totalAwcs, 140);
    expect(t.inferredHealthyTotal + t.pendingUnvisitedTotal + t.repeatedTotal, greaterThan(800));
  });
}

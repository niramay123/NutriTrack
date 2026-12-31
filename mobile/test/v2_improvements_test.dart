import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutritrack_mobile/core/database/app_database.dart';
import 'package:nutritrack_mobile/core/database/awc_master_list.dart';
import 'package:nutritrack_mobile/core/database/bootstrap.dart';
import 'package:nutritrack_mobile/core/database/local_repositories.dart';
import 'package:nutritrack_mobile/core/utils/date_age_utils.dart';
import 'package:nutritrack_mobile/features/reports/reports_service.dart';
import 'package:nutritrack_mobile/features/reports/xlsx_exporter.dart';
import 'package:nutritrack_mobile/shared/domain/nutritrack_enums.dart';

void main() {
  test('Banner-guided visit date parsing resolves DD/MM and MM/DD swaps cleanly', () {
    expect(
      tryParseVisitDateWithBanner('12/8/2026', bannerMonth: 12),
      DateTime.utc(2026, 12, 8),
    );
    expect(
      tryParseVisitDateWithBanner('8/12/26', bannerMonth: 12),
      DateTime.utc(2026, 12, 8),
    );
    expect(
      tryParseVisitDateWithBanner('06-0602026', bannerMonth: 6),
      DateTime.utc(2026, 6, 6),
    );
    expect(
      alignExcelDateToBanner(DateTime.utc(2026, 8, 12), bannerMonth: 12),
      DateTime.utc(2026, 12, 8),
    );
    // Genuine August date under July banner must remain untouched (day 3 != 7)
    expect(
      alignExcelDateToBanner(DateTime.utc(2026, 8, 3), bannerMonth: 7),
      DateTime.utc(2026, 8, 3),
    );
  });

  test('Editing Visit 1 recomputes Visit 2 transition & exports visited-AWC + named transition XLSX',
      () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await bootstrapDatabase(db);
    await ensureMasterAwcsSeeded(db);

    final children = LocalChildrenRepository(db: db, deviceId: 'V2IMP-DEV');
    final screenings = LocalScreeningRepository(db: db, deviceId: 'V2IMP-DEV');
    final awc1 = resolveCanonicalAwc('Aadbari')!.id;
    final awc2 = resolveCanonicalAwc('Alwan')!.id;

    final c1 = await children.registerChild(
      displayName: 'Asha Test Child',
      currentAwcId: awc1,
      registrationDate: DateTime.utc(2026, 5, 10),
    );
    final s1 = await screenings.addScreening(
      childId: c1.id,
      awcId: awc1,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 5, 10),
      classification: NutritionalClassification.sam,
      weightKg: 7.2,
    );
    await screenings.addScreening(
      childId: c1.id,
      awcId: awc1,
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 12, 8),
      classification: NutritionalClassification.mam,
      weightKg: 8.4,
    );

    // Record Absent status for a second child at awc2 (V1 only, V2 unvisited)
    final c2 = await children.registerChild(
      displayName: 'Rohan Absent Child',
      currentAwcId: awc2,
      registrationDate: DateTime.utc(2026, 6, 1),
    );
    await screenings.addScreening(
      childId: c2.id,
      awcId: awc2,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 6, 1),
      classification: NutritionalClassification.mam,
    );
    await screenings.recordFollowUpOutcome(
      childId: c2.id,
      awcId: awc2,
      cycleId: 'cyc-2026-27-v2',
      outcome: FollowUpAttendanceOutcome.notAvailable,
      notes: 'Absent in Dec visit',
    );

    // Verify outcome appears in profile.visitOutcomes
    final p2 = await children.getProfileDetail(c2.id);
    expect(
      p2!.visitOutcomes.any(
        (o) =>
            o.visitType == 'VISIT_2' &&
            o.outcome == FollowUpAttendanceOutcome.notAvailable,
      ),
      isTrue,
    );

    // Export named transitions & visited-AWC workbooks BEFORE editing V1
    final svc = ReportsQueryService(db: db, deviceId: 'V2IMP-DEV');
    final cov = await svc.buildCoverageSnapshot();
    final visitedBytes = buildVisitedAwcsXlsxBytes(cov);
    final visitedZip = ZipDecoder().decodeBytes(visitedBytes);
    final visitedWb = utf8.decode(
      visitedZip.firstWhere((f) => f.name == 'xl/workbook.xml').content as List<int>,
    );
    expect(visitedWb, contains('Visited AWCs Summary'));
    expect(visitedWb, contains('V1 SAM &amp; MAM List'));
    expect(visitedWb, contains('V2 SAM &amp; MAM List'));
    expect(visitedWb, contains('V1 SAM Transitions'));
    final v2ListXml = utf8.decode(
      visitedZip.firstWhere((f) => f.name == 'xl/worksheets/sheet4.xml').content as List<int>,
    );
    expect(v2ListXml, contains('Asha Test Child'));
    expect(v2ListXml, isNot(contains('Rohan Absent Child')));
    final visitedV1SamXml = utf8.decode(
      visitedZip.firstWhere((f) => f.name == 'xl/worksheets/sheet5.xml').content as List<int>,
    );
    expect(visitedV1SamXml, contains('Asha Test Child'));
    expect(visitedV1SamXml, isNot(contains('Rohan Absent Child')));

    final trBytes = buildTransitionsWithNamesXlsxBytes(cov.childRows);
    final trZip = ZipDecoder().decodeBytes(trBytes);
    final trWb = utf8.decode(
      trZip.firstWhere((f) => f.name == 'xl/workbook.xml').content as List<int>,
    );
    expect(trWb, contains('V1 SAM Transitions'));
    expect(trWb, contains('V1 MAM Transitions'));
    final samToMamXml = utf8.decode(
      trZip.firstWhere((f) => f.name == 'xl/worksheets/sheet3.xml').content as List<int>,
    );
    expect(samToMamXml, contains('Asha Test Child'));
    final trV1SamXml = utf8.decode(
      trZip.firstWhere((f) => f.name == 'xl/worksheets/sheet8.xml').content as List<int>,
    );
    expect(trV1SamXml, contains('Asha Test Child'));
    expect(trV1SamXml, isNot(contains('Rohan Absent Child')));

    // Edit Visit 1 from SAM -> MAM and confirm Visit 2 transition recomputes to MAM_TO_MAM!
    await screenings.correctScreening(
      originalScreeningId: s1.id,
      classification: NutritionalClassification.mam,
      reason: 'Fixed Visit 1 classification',
      weightKg: 7.9,
    );
    final p1 = await children.getProfileDetail(c1.id);
    expect(p1!.screenings.length, 2);
    expect(p1.screenings.first.transitionCode, 'MAM_TO_MAM');
    expect(p1.screenings.last.correctionReason, 'Fixed Visit 1 classification');
  });
}

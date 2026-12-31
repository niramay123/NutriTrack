import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutritrack_mobile/app/app.dart';
import 'package:nutritrack_mobile/app/router.dart';
import 'package:nutritrack_mobile/core/database/app_database.dart';
import 'package:nutritrack_mobile/core/database/bootstrap.dart';
import 'package:nutritrack_mobile/core/database/local_repositories.dart';
import 'package:nutritrack_mobile/features/reports/reports_service.dart';
import 'package:nutritrack_mobile/shared/domain/nutritrack_enums.dart';
import 'package:nutritrack_mobile/shared/state/app_providers.dart';

void main() {
  test('ReportsQueryService reconciles UNIQUE_CHILDREN, 3x3 matrix, outcomes, trends & non-PII CSV',
      () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await bootstrapDatabase(db);

    final childRepo = LocalChildrenRepository(db: db, deviceId: 'P10-DEV1');
    final scrRepo = LocalScreeningRepository(db: db, deviceId: 'P10-DEV1');
    final now = DateTime.utc(2026, 4, 1);
    await db.locationsDao.insertLocation(
      LocationsCompanion.insert(
        id: 'loc-blk-1',
        type: LocationType.block.code,
        name: 'Taloda',
        normalisedName: 'taloda',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await db.locationsDao.insertLocation(
      LocationsCompanion.insert(
        id: 'loc-phc-1',
        type: LocationType.phc.code,
        name: 'Pratappur',
        normalisedName: 'pratappur',
        parentId: const Value('loc-blk-1'),
        createdAt: now,
        updatedAt: now,
      ),
    );
    await db.locationsDao.insertLocation(
      LocationsCompanion.insert(
        id: 'loc-awc-1',
        code: const Value('AWC-D3'),
        type: LocationType.awc.code,
        name: 'Dhanpur 3',
        normalisedName: 'dhanpur 3',
        parentId: const Value('loc-phc-1'),
        createdAt: now,
        updatedAt: now,
      ),
    );
    final awc1 = (await db.locationsDao.findById('loc-awc-1'))!;

    final c1 = await childRepo.registerChild(
      displayName: 'Private Child Alpha',
      currentAwcId: awc1.id,
      registrationDate: DateTime.utc(2026, 4, 1),
    );
    final c2 = await childRepo.registerChild(
      displayName: 'Private Child Beta',
      currentAwcId: awc1.id,
      registrationDate: DateTime.utc(2026, 4, 2),
    );
    final c3 = await childRepo.registerChild(
      displayName: 'Private Child Gamma',
      currentAwcId: awc1.id,
      registrationDate: DateTime.utc(2026, 4, 3),
    );

    // c1: V1 SAM -> V2 MAM (IMPROVED)
    await scrRepo.addScreening(
      childId: c1.id,
      awcId: awc1.id,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 5, 10),
      weightKg: 7.4,
      muacCm: 11.2,
      classification: NutritionalClassification.sam,
    );
    await scrRepo.addScreening(
      childId: c1.id,
      awcId: awc1.id,
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 10, 1),
      screeningDatePrecision: 'MONTH',
      screeningMonthLabel: 'Oct 2026',
      weightKg: 8.8,
      muacCm: 12.1,
      classification: NutritionalClassification.mam,
    );

    // c2: V1 NORMAL -> V2 NORMAL (UNCHANGED)
    await scrRepo.addScreening(
      childId: c2.id,
      awcId: awc1.id,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 6, 1),
      classification: NutritionalClassification.normal,
    );
    await scrRepo.addScreening(
      childId: c2.id,
      awcId: awc1.id,
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 10, 12),
      classification: NutritionalClassification.normal,
    );

    // c3: NOT_AVAILABLE in V2 (must stay NOT_ASSESSED, NEVER Normal!)
    await scrRepo.recordFollowUpOutcome(
      childId: c3.id,
      awcId: awc1.id,
      cycleId: 'cyc-2026-27-v2',
      outcome: FollowUpAttendanceOutcome.notAvailable,
    );

    final svc = ReportsQueryService(db: db, deviceId: 'P10-DEV1');
    final snap = await svc.buildSnapshot(
      const LiveReportFilter(
        screeningYear: '2026-27',
        visit: 'VISIT_2',
        groupBy: 'PHC',
      ),
    );

    expect(snap.uniqueChildren, 3);
    expect(snap.totalActiveScreenings, 4);
    expect(snap.visit1.sam, 1);
    expect(snap.visit1.normal, 1);
    expect(snap.visit1.notAssessed, 1);
    expect(snap.visit2.mam, 1);
    expect(snap.visit2.normal, 1);
    expect(snap.visit2.notAssessed, 1);

    expect(snap.transitionMatrix.improved, 1);
    expect(snap.transitionMatrix.unchanged, 1);
    expect(snap.transitionMatrix.deteriorated, 0);
    expect(snap.transitionMatrix.countsByCode['SAM_TO_MAM'], 1);
    expect(snap.transitionMatrix.countsByCode['NORMAL_TO_NORMAL'], 1);

    expect(snap.outcomes.completed, 2);
    expect(snap.outcomes.notAvailable, 1);
    expect(snap.outcomes.pending, 0);

    expect(snap.groups.single.label, 'Pratappur');
    expect(snap.trends.single.monthLabel, 'Oct 2026');

    final csv = svc.buildAggregateCsv(snap);
    expect(csv, contains('UNIQUE_CHILDREN'));
    expect(csv, contains('SCREENING_RECORDS'));
    expect(csv, contains('FOLLOW_UP_OUTCOMES'));
    expect(csv, contains('SAM_TO_MAM,1'));
    expect(csv, isNot(contains('Private Child Alpha')));
  });

  testWidgets('Reports -> Filters -> Centre report renders live SQLite data',
      (tester) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await bootstrapDatabase(db);

    final childRepo = LocalChildrenRepository(db: db, deviceId: 'P10-UI');
    final awc = await childRepo.ensureAwc(name: 'Dhanpur 3', code: 'AWC-D3');
    await childRepo.registerChild(
      displayName: 'Live Report Child',
      currentAwcId: awc.id,
      registrationDate: DateTime.utc(2026, 10, 1),
    );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = createNutriTrackRouter(initialLocation: '/reports');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          deviceIdProvider.overrideWithValue('P10-UI'),
          connectivityStatusProvider.overrideWith((_) => Stream.value(false)),
        ],
        child: NutriTrackApp(router: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 unique children'), findsOneWidget);
    expect(find.text('3×3 transition matrix'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Dhanpur 3'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Dhanpur 3'));
    await tester.pumpAndSettle();

    expect(find.text('Centre report'), findsOneWidget);
    expect(find.text('Not found'), findsOneWidget);
    expect(find.text('Export centre CSV'), findsOneWidget);
  });
}

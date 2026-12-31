import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutritrack_mobile/app/app.dart';
import 'package:nutritrack_mobile/app/router.dart';
import 'package:nutritrack_mobile/core/database/app_database.dart';
import 'package:nutritrack_mobile/core/database/bootstrap.dart';
import 'package:nutritrack_mobile/core/database/local_repositories.dart';
import 'package:nutritrack_mobile/shared/domain/nutritrack_enums.dart';
import 'package:nutritrack_mobile/shared/state/app_providers.dart';

Future<(AppDatabase, LocalChildrenRepository, LocalScreeningRepository, Location, Location)>
    _seedDb() async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final db = AppDatabase(NativeDatabase.memory());
  await bootstrapDatabase(db);
  final children = LocalChildrenRepository(db: db, deviceId: 'PH6-DEV1');
  final screenings = LocalScreeningRepository(db: db, deviceId: 'PH6-DEV1');
  final awc1 = await children.ensureAwc(name: 'Dhanpur 3', code: 'AWC-DH3');
  final awc2 = await children.ensureAwc(name: 'Alwan', code: 'AWC-ALW');
  return (db, children, screenings, awc1, awc2);
}

void main() {
  test('Follow-up queue prioritises SAM -> MAM -> Not assessed -> Normal -> Other -> Completed',
      () async {
    final (db, children, screenings, awc1, _) = await _seedDb();
    addTearDown(() async => db.close());

    final normalChild = await children.registerChild(
      displayName: 'Aarav Normal',
      currentAwcId: awc1.id,
      registrationDate: DateTime.utc(2026, 4, 1),
    );
    await screenings.addScreening(
      childId: normalChild.id,
      awcId: awc1.id,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 4, 5),
      classification: NutritionalClassification.normal,
    );

    final unassessedChild = await children.registerChild(
      displayName: 'Bina Unassessed',
      currentAwcId: awc1.id,
      registrationDate: DateTime.utc(2026, 4, 1),
    );

    final mamChild = await children.registerChild(
      displayName: 'Chetan MAM',
      currentAwcId: awc1.id,
      registrationDate: DateTime.utc(2026, 4, 1),
    );
    await screenings.addScreening(
      childId: mamChild.id,
      awcId: awc1.id,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 4, 6),
      classification: NutritionalClassification.mam,
    );

    final samChild = await children.registerChild(
      displayName: 'Zoya SAM',
      currentAwcId: awc1.id,
      registrationDate: DateTime.utc(2026, 4, 1),
    );
    await screenings.addScreening(
      childId: samChild.id,
      awcId: awc1.id,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 4, 7),
      classification: NutritionalClassification.sam,
    );

    final queueV2 = await screenings.loadPrioritisedFollowUpQueue(
      awcId: awc1.id,
      cycleId: 'cyc-2026-27-v2',
    );
    expect(
      queueV2.map((c) => c.id).toList(),
      [samChild.id, mamChild.id, unassessedChild.id, normalChild.id],
    );

    // Record NOT_AVAILABLE on SAM child -> NEVER coerced into Normal!
    await screenings.recordFollowUpOutcome(
      childId: samChild.id,
      awcId: awc1.id,
      cycleId: 'cyc-2026-27-v2',
      outcome: FollowUpAttendanceOutcome.notAvailable,
    );
    final updatedSam = await children.getProfileDetail(samChild.id);
    expect(
      updatedSam!.latestScreening!.classification,
      NutritionalClassification.sam,
    );
  });

  test('AWC transfer keeps permanent ID & preserves historical screening AWC snapshot',
      () async {
    final (db, children, screenings, awc1, awc2) = await _seedDb();
    addTearDown(() async => db.close());

    final child = await children.registerChild(
      displayName: 'Dipika Dilip Vasave',
      currentAwcId: awc1.id,
      registrationDate: DateTime.utc(2026, 5, 7),
    );
    await screenings.addScreening(
      childId: child.id,
      awcId: awc1.id,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 5, 7),
      classification: NutritionalClassification.sam,
    );

    final transferred = await children.transferChildAwc(
      childId: child.id,
      toAwcId: awc2.id,
      effectiveDate: DateTime.utc(2026, 10, 1),
      reason: 'Family moved',
    );
    expect(transferred.permanentChildId, child.permanentChildId);
    expect(transferred.currentAwcId, awc2.id);

    final history = await screenings.getHistory(child.id);
    expect(history.single.awcId, awc1.id); // historical snapshot intact!

    final locHistory = await db.childrenDao.listLocationHistory(child.id);
    expect(locHistory.length, 2);
  });

  testWidgets('Follow-up list UI shows prioritised SAM child first',
      (tester) async {
    final (db, children, screenings, awc1, _) = await _seedDb();
    addTearDown(() async => db.close());

    final normalChild = await children.registerChild(
      displayName: 'Aarav Normal',
      currentAwcId: awc1.id,
      registrationDate: DateTime.utc(2026, 4, 1),
    );
    await screenings.addScreening(
      childId: normalChild.id,
      awcId: awc1.id,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 4, 5),
      classification: NutritionalClassification.normal,
    );
    final samChild = await children.registerChild(
      displayName: 'Zoya SAM',
      currentAwcId: awc1.id,
      registrationDate: DateTime.utc(2026, 4, 1),
    );
    await screenings.addScreening(
      childId: samChild.id,
      awcId: awc1.id,
      cycleId: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 4, 7),
      classification: NutritionalClassification.sam,
    );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = createNutriTrackRouter(initialLocation: '/awc-selection');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          deviceIdProvider.overrideWithValue('PH6-DEV1'),
        ],
        child: NutriTrackApp(router: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dhanpur 3'));
    await tester.pumpAndSettle();

    final samY = tester.getTopLeft(find.text('Zoya SAM')).dy;
    final normalY = tester.getTopLeft(find.text('Aarav Normal')).dy;
    expect(samY, lessThan(normalY));

    await tester.scrollUntilVisible(
      find.text('Start next pending child'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Start next pending child'));
    await tester.pumpAndSettle();
    expect(find.text('Quick screening'), findsOneWidget);
    expect(find.text('Zoya SAM'), findsOneWidget);
  });
}

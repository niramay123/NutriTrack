import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutritrack_mobile/app/app.dart';
import 'package:nutritrack_mobile/app/router.dart';
import 'package:nutritrack_mobile/core/database/app_database.dart';
import 'package:nutritrack_mobile/core/database/bootstrap.dart';
import 'package:nutritrack_mobile/core/database/local_repositories.dart';
import 'package:nutritrack_mobile/core/database/screening_draft_store.dart';
import 'package:nutritrack_mobile/shared/domain/nutritrack_enums.dart';
import 'package:nutritrack_mobile/shared/state/app_providers.dart';

Future<(AppDatabase, LocalChildrenRepository, LocalScreeningRepository, Child, Location)>
    _seedScreeningDb() async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final db = AppDatabase(NativeDatabase.memory());
  await bootstrapDatabase(db);
  final children = LocalChildrenRepository(db: db, deviceId: 'PH5-DEV1');
  final screenings = LocalScreeningRepository(db: db, deviceId: 'PH5-DEV1');
  final awc = await children.ensureAwc(name: 'Dhanpur 3', code: 'AWC-DH3');
  final meera = await children.registerChild(
    displayName: 'Meera Kumari',
    currentAwcId: awc.id,
    registrationDate: DateTime.utc(2026, 4, 10),
    dob: DateTime.utc(2023, 1, 12),
    gender: Gender.female,
  );
  await screenings.addScreening(
    childId: meera.id,
    awcId: awc.id,
    cycleId: 'cyc-2026-27-v1',
    screeningYear: '2026-27',
    visitType: ScreeningCycleType.visit1,
    screeningDate: DateTime.utc(2026, 9, 8),
    weightKg: 9.8,
    heightCm: 89.0,
    muacCm: 11.2,
    sdScoreRaw: '-3.2',
    classification: NutritionalClassification.sam,
  );
  return (db, children, screenings, meera, awc);
}

void main() {
  test('Draft store persists, reloads, and clears screening drafts safely',
      () async {
    final (db, _, _, meera, _) = await _seedScreeningDb();
    addTearDown(() async => db.close());

    final store = ScreeningDraftStore(db);
    await store.save(
      PersistentScreeningDraft(
        childId: meera.id,
        clientMutationId: 'mut-draft-1',
        screeningDateIso: DateTime.utc(2026, 11, 1).toIso8601String(),
        monthOnly: true,
        monthLabel: 'Nov 2026',
        weightKg: '10.6',
        heightCm: '91.2',
        classification: NutritionalClassification.mam,
      ),
    );

    final loaded = await store.load(meera.id);
    expect(loaded, isNotNull);
    expect(loaded!.weightKg, '10.6');
    expect(loaded.monthOnly, isTrue);
    expect(loaded.monthLabel, 'Nov 2026');
    expect(loaded.classification, NutritionalClassification.mam);

    await store.clear(meera.id);
    expect(await store.load(meera.id), isNull);
  });

  test('Atomic screening save records treatment, referral, transition, and blocks duplicate submit',
      () async {
    final (db, children, screenings, meera, awc) = await _seedScreeningDb();
    addTearDown(() async => db.close());

    final visit2 = await screenings.addScreening(
      childId: meera.id,
      awcId: awc.id,
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 11, 1),
      screeningDatePrecision: 'MONTH',
      screeningMonthLabel: 'Nov 2026',
      weightKg: 10.6,
      heightCm: 91.2,
      muacCm: 12.1,
      sdScoreRaw: '-2.5',
      classification: NutritionalClassification.mam,
      treatmentGiven: TriStateFlag.yes,
      treatmentDescription: 'Nutrition counselling',
      isReferred: TriStateFlag.yes,
      referredLocationRaw: 'NRC Taloda',
      clientMutationId: 'unique-submit-key-1',
    );

    // Historical Visit 1 remains untouched!
    final profile = await children.getProfileDetail(meera.id);
    expect(profile!.screenings.length, 2);
    expect(profile.screenings.first.id, visit2.id);
    expect(profile.screenings.first.screeningMonthLabel, 'Nov 2026');
    expect(profile.screenings.first.treatmentSummary, 'Nutrition counselling');
    expect(profile.screenings.first.referralSummary, 'NRC Taloda');
    expect(profile.screenings.last.classification, NutritionalClassification.sam);
    expect(profile.screenings.last.weightKg, 9.8);

    // Transition link persisted immutably
    final transition = await (db.select(db.statusTransitions)
          ..where((t) => t.currentScreeningId.equals(visit2.id)))
        .getSingle();
    expect(transition.transitionCode, 'SAM_TO_MAM');
    expect(transition.transitionCategory, 'IMPROVED');

    // Duplicate-submission guard via UNIQUE(client_mutation_id)
    expect(
      () => screenings.addScreening(
        childId: meera.id,
        awcId: awc.id,
        cycleId: 'cyc-2026-27-v2',
        screeningYear: '2026-27',
        visitType: ScreeningCycleType.visit2,
        screeningDate: DateTime.utc(2026, 11, 1),
        classification: NutritionalClassification.mam,
        clientMutationId: 'unique-submit-key-1',
      ),
      throwsA(isA<Exception>()),
    );
  });

  testWidgets('Full UI screening flow: Quick screening -> Comparison -> Save -> SQLite',
      (tester) async {
    final (db, children, _, meera, _) = await _seedScreeningDb();
    addTearDown(() async => db.close());

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = createNutriTrackRouter(
      initialLocation: '/screening/${meera.id}',
      autoAdvanceSplash: false,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          deviceIdProvider.overrideWithValue('PH5-DEV1'),
        ],
        child: NutriTrackApp(router: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Meera Kumari'), findsOneWidget);
    expect(find.text('Previous 9.8 kg'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), '10.6');
    await tester.enterText(find.byType(TextFormField).at(1), '91.2');
    await tester.scrollUntilVisible(
      find.text('MAM'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('MAM'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save Follow-up'));
    await tester.pumpAndSettle();

    expect(find.text('Previous vs current'), findsOneWidget);
    expect(find.text('Improved'), findsOneWidget);
    expect(
      find.text(
        'Based on the classification you entered, not an automated diagnosis.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Confirm and save'));
    await tester.pumpAndSettle();

    expect(find.text('Screening saved'), findsOneWidget);
    expect(find.textContaining('Pending synchronisation'), findsOneWidget);

    // Verify real SQLite persistence: Visit 1 (SAM) untouched + Visit 2 (MAM) added!
    final profile = await children.getProfileDetail(meera.id);
    expect(profile!.screenings.length, 2);
    expect(profile.screenings.first.classification, NutritionalClassification.mam);
    expect(profile.screenings.last.classification, NutritionalClassification.sam);
  });
}

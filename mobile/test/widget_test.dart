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
import 'package:nutritrack_mobile/shared/models/preview_models.dart';
import 'package:nutritrack_mobile/shared/state/app_providers.dart';
import 'package:nutritrack_mobile/shared/state/preview_providers.dart';

Future<(AppDatabase, Child)> _createSeededDb() async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final db = AppDatabase(NativeDatabase.memory());
  await bootstrapDatabase(db);
  final repo = LocalChildrenRepository(db: db, deviceId: 'TEST-DEV1');
  final scrRepo = LocalScreeningRepository(db: db, deviceId: 'TEST-DEV1');
  final awc = await repo.ensureAwc(name: 'Shastri Nagar', code: 'AWC-01');
  final meera = await repo.registerChild(
    displayName: 'Meera Kumari',
    currentAwcId: awc.id,
    registrationDate: DateTime.utc(2026, 4, 10),
    dob: DateTime.utc(2023, 1, 12),
    gender: Gender.female,
    guardianName: 'Sunita Kumari',
    guardianRelation: 'Mother',
  );
  await repo.addAlias(
    childId: meera.id,
    aliasName: 'Mira Kumari',
    type: AliasType.importVariant,
  );
  await scrRepo.addScreening(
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
  return (db, meera);
}

Widget _buildTestApp({
  required AppDatabase db,
  String initialLocation = '/splash',
  bool autoAdvanceSplash = false,
  ProviderContainer? container,
}) {
  final router = createNutriTrackRouter(
    initialLocation: initialLocation,
    autoAdvanceSplash: autoAdvanceSplash,
  );
  if (container != null) {
    return UncontrolledProviderScope(
      container: container,
      child: NutriTrackApp(router: router),
    );
  }
  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      deviceIdProvider.overrideWithValue('TEST-DEV1'),
      connectivityStatusProvider.overrideWith((_) => Stream.value(false)),
    ],
    child: NutriTrackApp(router: router),
  );
}

void main() {
  test('computePreviewTransition covers all 9 comparable + non-comparable cases',
      () {
    expect(computePreviewTransition(NutritionStatus.sam, NutritionStatus.sam),
        TransitionCategory.unchanged);
    expect(computePreviewTransition(NutritionStatus.sam, NutritionStatus.mam),
        TransitionCategory.improved);
    expect(
        computePreviewTransition(NutritionStatus.sam, NutritionStatus.normal),
        TransitionCategory.improved);
    expect(computePreviewTransition(NutritionStatus.mam, NutritionStatus.sam),
        TransitionCategory.deteriorated);
    expect(computePreviewTransition(NutritionStatus.mam, NutritionStatus.mam),
        TransitionCategory.unchanged);
    expect(
        computePreviewTransition(NutritionStatus.mam, NutritionStatus.normal),
        TransitionCategory.improved);
    expect(
        computePreviewTransition(NutritionStatus.normal, NutritionStatus.sam),
        TransitionCategory.deteriorated);
    expect(
        computePreviewTransition(NutritionStatus.normal, NutritionStatus.mam),
        TransitionCategory.deteriorated);
    expect(
        computePreviewTransition(
            NutritionStatus.normal, NutritionStatus.normal),
        TransitionCategory.unchanged);
    expect(
        computePreviewTransition(null, NutritionStatus.sam),
        TransitionCategory.nonComparable);
    expect(
        computePreviewTransition(
            NutritionStatus.notAssessed, NutritionStatus.normal),
        TransitionCategory.nonComparable);
    expect(
        computePreviewTransition(
            NutritionStatus.sam, NutritionStatus.notAssessed),
        TransitionCategory.nonComparable);
  });

  testWidgets('Splash -> Login -> Home -> 4-tab navigation renders cleanly',
      (tester) async {
    final (db, _) = await _createSeededDb();
    addTearDown(() async => db.close());

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_buildTestApp(db: db, initialLocation: '/splash'));
    await tester.pumpAndSettle();

    expect(find.text('NutriTrack'), findsOneWidget);
    await tester.tap(find.text('NutriTrack'));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('2026–27'), findsOneWidget);
    expect(find.text('VISIT 2'), findsOneWidget);

    await tester.tap(find.text('Children').last);
    await tester.pumpAndSettle();
    expect(find.text('Registered children'), findsOneWidget);
    expect(find.text('Meera Kumari'), findsOneWidget);

    await tester.tap(find.text('Follow-ups').last);
    await tester.pumpAndSettle();
    expect(find.text('Start next pending child'), findsOneWidget);

    await tester.tap(find.text('Reports').last);
    await tester.pumpAndSettle();
    expect(find.text('Nutrition summary'), findsOneWidget);
  });

  testWidgets('SQLite Child Profile + Alias Search + Screening flow work end-to-end',
      (tester) async {
    final (db, meera) = await _createSeededDb();
    addTearDown(() async => db.close());

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Verify offline alias search finds Meera via "Mira"
    await tester.pumpWidget(
      _buildTestApp(db: db, initialLocation: '/children/search'),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Mira');
    await tester.pumpAndSettle();
    expect(find.text('Meera Kumari'), findsOneWidget);

    // Open profile from search result
    await tester.tap(find.text('Meera Kumari'));
    await tester.pumpAndSettle();
    expect(find.text(meera.permanentChildId), findsOneWidget);
    expect(find.text('Measurement trends'), findsOneWidget);
    expect(find.text('Name aliases'), findsOneWidget);

    await tester.tap(find.text('Add Visit 2'));
    await tester.pumpAndSettle();
    expect(find.text('Quick screening'), findsOneWidget);
  });

  testWidgets('Registration persists child to SQLite & surfaces duplicate warning',
      (tester) async {
    final (db, _) = await _createSeededDb();
    addTearDown(() async => db.close());

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _buildTestApp(db: db, initialLocation: '/children/register'),
    );
    await tester.pumpAndSettle();

    // Validation check
    await tester.tap(find.text('Review details'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter the child’s name.'), findsOneWidget);

    // Similar name triggers duplicate safety check (never auto-merged!)
    await tester.enterText(find.byType(TextFormField).first, 'Mira Kumari');
    await tester.tap(find.text('Review details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('possible match'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsOneWidget);

    // Explicit confirmation unlocks save
    await tester.scrollUntilVisible(
      find.byType(CheckboxListTile),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm and register'));
    await tester.pumpAndSettle();
    expect(find.text('Permanent ID assigned'), findsOneWidget);
    expect(find.text('NT-TEST-0002'), findsOneWidget);
  });

  testWidgets('Offline sync -> Online synced & Home preview states render',
      (tester) async {
    final (db, _) = await _createSeededDb();
    addTearDown(() async => db.close());

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        deviceIdProvider.overrideWithValue('TEST-DEV1'),
        connectivityStatusProvider.overrideWith((_) => Stream.value(true)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _buildTestApp(db: db, initialLocation: '/sync', container: container),
    );
    await tester.pumpAndSettle();

    expect(find.text('Work offline'), findsOneWidget);
    // Mark seeded queue rows synced so the online screen reports all-clear.
    await (db.update(db.syncQueue)).write(
      const SyncQueueCompanion(syncState: Value('SYNCED')),
    );
    container.read(registryRevisionProvider.notifier).bump();
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('See the online sync state'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('See the online sync state'));
    await tester.pumpAndSettle();
    expect(find.text('All records synced'), findsOneWidget);

    await tester.tap(find.text('Back to Home'));
    await tester.pumpAndSettle();

    container
        .read(previewSurfaceModeProvider.notifier)
        .setMode(PreviewSurfaceMode.empty);
    await tester.pumpAndSettle();
    expect(find.text('No screening records yet'), findsOneWidget);

    container
        .read(previewSurfaceModeProvider.notifier)
        .setMode(PreviewSurfaceMode.error);
    await tester.pumpAndSettle();
    expect(find.text('Could not load dashboard'), findsOneWidget);

    container
        .read(previewSurfaceModeProvider.notifier)
        .setMode(PreviewSurfaceMode.loading);
    await tester.pump();
    expect(find.text('Loading dashboard summary…'), findsOneWidget);
  });
}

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
import 'package:nutritrack_mobile/core/security/secure_store.dart';
import 'package:nutritrack_mobile/core/sync/http_sync_remote_client.dart';
import 'package:nutritrack_mobile/shared/state/app_providers.dart';

void main() {
  test('HttpSyncRemoteClient enforces HTTPS for non-loopback hosts', () {
    expect(
      () => HttpSyncRemoteClient(
        baseUrl: 'http://nutritrack.example.org',
        secureStore: SecureStore(),
      ),
      throwsA(isA<ArgumentError>()),
    );

    // Loopback emulator URL is allowed for local development.
    expect(
      () => HttpSyncRemoteClient(
        baseUrl: 'http://10.0.2.2:8080',
        secureStore: SecureStore(),
      ),
      returnsNormally,
    );
  });

  testWidgets('Settings opens Audit trail and warns before sign out when unsynced',
      (tester) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await bootstrapDatabase(db);
    final childRepo = LocalChildrenRepository(db: db, deviceId: 'P11-SEC');
    final awc = await childRepo.ensureAwc(name: 'Dhanpur 3', code: 'AWC-D3');
    await childRepo.registerChild(
      displayName: 'Audit Check Child',
      currentAwcId: awc.id,
      registrationDate: DateTime.utc(2026, 10, 1),
    );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = createNutriTrackRouter(initialLocation: '/settings');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          deviceIdProvider.overrideWithValue('P11-SEC'),
          connectivityStatusProvider.overrideWith((_) => Stream.value(false)),
        ],
        child: NutriTrackApp(router: router),
      ),
    );
    await tester.pumpAndSettle();

    // Open Audit trail and confirm event appears without leaking child name.
    await tester.scrollUntilVisible(
      find.text('Audit trail'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Audit trail'));
    await tester.pumpAndSettle();
    expect(find.text('CHILD_CREATED'), findsOneWidget);
    expect(find.text('Audit Check Child'), findsNothing);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    // Unsynced queue row triggers sign-out safety warning.
    await tester.scrollUntilVisible(
      find.text('Sign out'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Unsynced records on device'), findsOneWidget);
    expect(find.text('Stay signed in'), findsOneWidget);
    await tester.tap(find.text('Stay signed in'));
    await tester.pumpAndSettle();
    expect(find.text('Profile & settings'), findsOneWidget);
  });
}

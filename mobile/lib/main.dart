import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/theme/app_theme.dart';
import 'core/database/app_database.dart';
import 'core/database/awc_master_list.dart';
import 'core/database/bootstrap.dart';
import 'core/database/database_connection.dart';
import 'shared/state/app_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(AppTheme.lightOverlay);

  final db = AppDatabase(openLocalDatabase());
  final deviceId = await bootstrapDatabase(db);
  // Seed canonical 140 AWCs and consolidate any legacy duplicate AWC labels.
  await reconcileExistingAwcsToMaster140(db);
  // Recover any queue items stranded in SYNCING after an interrupted app kill.
  await db.syncAndAuditDao.resetStrandedSyncingToPending(DateTime.now().toUtc());

  runApp(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        deviceIdProvider.overrideWithValue(deviceId),
      ],
      child: const NutriTrackApp(),
    ),
  );
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/sync/auto_sync_coordinator.dart';
import '../shared/state/app_providers.dart';
import 'router.dart';
import 'theme/app_theme.dart';

class NutriTrackApp extends ConsumerStatefulWidget {
  const NutriTrackApp({super.key, this.router});

  final GoRouter? router;

  @override
  ConsumerState<NutriTrackApp> createState() => _NutriTrackAppState();
}

class _NutriTrackAppState extends ConsumerState<NutriTrackApp>
    with WidgetsBindingObserver {
  late final GoRouter _router = widget.router ?? createNutriTrackRouter();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(autoSyncCoordinatorProvider)
            .scheduleSync(delay: const Duration(seconds: 2));
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref
          .read(autoSyncCoordinatorProvider)
          .scheduleSync(delay: const Duration(seconds: 1));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.router == null) {
      _router.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(registryRevisionProvider, (_, _) {
      ref.read(autoSyncCoordinatorProvider).scheduleSync();
    });
    ref.listen<AsyncValue<bool>>(connectivityStatusProvider, (prev, next) {
      final wasOnline = prev?.value ?? false;
      final isOnline = next.value ?? false;
      if (isOnline && !wasOnline) {
        ref
            .read(autoSyncCoordinatorProvider)
            .scheduleSync(delay: const Duration(seconds: 1));
      }
    });
    ref.listen<AsyncValue<dynamic>>(authSessionProvider, (prev, next) {
      if (next.value != null && prev?.value == null) {
        ref
            .read(autoSyncCoordinatorProvider)
            .scheduleSync(delay: const Duration(seconds: 1));
      }
    });

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.lightOverlay,
      child: MaterialApp.router(
        title: 'NutriTrack',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        routerConfig: _router,
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/state/app_providers.dart';
import '../database/app_database.dart';
import 'sync_engine.dart';

class AutoSyncState {
  const AutoSyncState({
    this.isRunning = false,
    this.statusText,
    this.uploadedInRun = 0,
    this.remainingCount = 0,
    this.lastErrorCode,
    this.lastErrorSummary,
  });

  final bool isRunning;
  final String? statusText;
  final int uploadedInRun;
  final int remainingCount;
  final String? lastErrorCode;
  final String? lastErrorSummary;
}

class AutoSyncStateNotifier extends Notifier<AutoSyncState> {
  @override
  AutoSyncState build() => const AutoSyncState();

  void setStateValue(AutoSyncState next) {
    state = next;
  }
}

/// Automatically drains `sync_queue` in the background without requiring
/// repeated manual button taps:
/// - Runs one-time ordered backfill (`CHILD -> SCREENING -> FOLLOW_UP_OUTCOME`)
///   when upgrading an older phone database.
/// - Triggers on app startup, sign-in, reconnect, app resume, and 3 s after
///   any local save.
/// - Uses a single-flight lock and only invalidates `syncStatusProvider` (never
///   re-triggers `registryRevisionProvider`, preventing infinite loops).
class AutoSyncCoordinator {
  AutoSyncCoordinator(this._ref);

  final Ref _ref;
  bool _running = false;
  bool _retriggerRequested = false;
  bool _disposed = false;
  Timer? _debounceTimer;
  Timer? _retryTimer;

  static const kAutoBackfillKey = 'auto_backfill_v2_ordered';

  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _retryTimer?.cancel();
  }

  /// Debounced trigger invoked after local writes or screen changes.
  void scheduleSync({Duration delay = const Duration(seconds: 3)}) {
    if (_disposed) return;
    if (!_ref.read(authClientProvider).isConfigured) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(delay, () {
      unawaited(runIfReady());
    });
  }

  Future<void> runIfReady({
    bool forceBackfill = false,
    bool forceRetryFailed = false,
  }) async {
    if (_disposed) return;
    final authClient = _ref.read(authClientProvider);
    if (!authClient.isConfigured) return;

    final hasSession =
        await _ref.read(secureStoreProvider).hasStoredSession();
    if (!hasSession || _disposed) return;

    if (_running) {
      _retriggerRequested = true;
      return;
    }

    _running = true;
    _retryTimer?.cancel();
    final stateNotifier = _ref.read(autoSyncStateProvider.notifier);
    try {
      final db = _ref.read(appDatabaseProvider);
      final backup = _ref.read(cloudBackupServiceProvider);

      // Run one-time ordered backfill so legacy minimal-payload or out-of-order
      // rows from older app installs are upgraded and ordered CHILD -> SCREENING
      // -> FOLLOW_UP_OUTCOME automatically without tapping a button.
      final backfillMeta = await (db.select(db.appMeta)
            ..where((m) => m.key.equals(kAutoBackfillKey)))
          .getSingleOrNull();
      if (forceBackfill || backfillMeta == null) {
        stateNotifier.setStateValue(
          const AutoSyncState(
            isRunning: true,
            statusText: 'Preparing local records for auto-sync…',
          ),
        );
        await backup.queueFullLocalBackfill();
        await db.into(db.appMeta).insertOnConflictUpdate(
              AppMetaCompanion.insert(
                key: kAutoBackfillKey,
                value: DateTime.now().toUtc().toIso8601String(),
                updatedAt: DateTime.now().toUtc(),
              ),
            );
        _ref.invalidate(syncStatusProvider);
      }

      final engine = SyncEngine(
        db: db,
        remote: _ref.read(syncRemoteClientProvider),
        batchSize: 25,
      );
      var uploaded = 0;

      for (var round = 0; round < 400; round++) {
        if (_disposed) break;
        final before = await engine.getStatusSnapshot();
        if (before.waitingCount == 0) {
          stateNotifier.setStateValue(
            AutoSyncState(
              isRunning: false,
              statusText: uploaded > 0
                  ? 'All caught up ($uploaded uploaded)'
                  : 'All records synced',
              uploadedInRun: uploaded,
              remainingCount: 0,
            ),
          );
          break;
        }

        stateNotifier.setStateValue(
          AutoSyncState(
            isRunning: true,
            statusText:
                'Auto-syncing… $uploaded uploaded · ${before.waitingCount} remaining',
            uploadedInRun: uploaded,
            remainingCount: before.waitingCount,
          ),
        );

        final res = await engine.runSync(
          forceRetryFailed: forceBackfill || forceRetryFailed,
        );
        uploaded += res.pushedSynced;
        final after = await engine.getStatusSnapshot();
        _ref.invalidate(syncStatusProvider);

        if (res.authExpired) {
          stateNotifier.setStateValue(
            AutoSyncState(
              isRunning: false,
              statusText: 'Sign in again to resume auto-sync.',
              uploadedInRun: uploaded,
              remainingCount: after.waitingCount,
              lastErrorCode: 'AUTH_EXPIRED',
              lastErrorSummary:
                  'Session expired. Sign in again to continue syncing.',
            ),
          );
          break;
        }

        if (res.failed > 0) {
          stateNotifier.setStateValue(
            AutoSyncState(
              isRunning: false,
              statusText:
                  'Paused (${after.topFailureCode ?? "ERROR"}) — will retry automatically.',
              uploadedInRun: uploaded,
              remainingCount: after.waitingCount,
              lastErrorCode: after.topFailureCode,
              lastErrorSummary: after.topFailureSummary,
            ),
          );
          // Retry automatically after 45 s if network/Render was waking up.
          if (!_disposed && after.waitingCount > 0) {
            _retryTimer = Timer(const Duration(seconds: 45), () {
              unawaited(runIfReady(forceRetryFailed: true));
            });
          }
          break;
        }

        if (after.waitingCount == 0) {
          stateNotifier.setStateValue(
            AutoSyncState(
              isRunning: false,
              statusText: 'All caught up ($uploaded uploaded)',
              uploadedInRun: uploaded,
              remainingCount: 0,
            ),
          );
          break;
        }

        if (res.pushedSynced == 0 && res.conflicts == 0) break;
      }
    } catch (e) {
      if (!_disposed) {
        stateNotifier.setStateValue(
          AutoSyncState(
            isRunning: false,
            statusText: 'Auto-sync paused — will retry automatically.',
            lastErrorSummary: e.toString(),
          ),
        );
        _retryTimer = Timer(const Duration(seconds: 45), () {
          unawaited(runIfReady());
        });
      }
    } finally {
      _running = false;
      if (_retriggerRequested && !_disposed) {
        _retriggerRequested = false;
        scheduleSync(delay: const Duration(seconds: 2));
      }
    }
  }
}

final autoSyncStateProvider =
    NotifierProvider<AutoSyncStateNotifier, AutoSyncState>(
  AutoSyncStateNotifier.new,
);

final autoSyncCoordinatorProvider = Provider<AutoSyncCoordinator>((ref) {
  final coordinator = AutoSyncCoordinator(ref);
  ref.onDispose(coordinator.dispose);
  return coordinator;
});

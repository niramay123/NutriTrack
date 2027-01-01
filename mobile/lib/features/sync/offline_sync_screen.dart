import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/sync/auto_sync_coordinator.dart';
import '../../core/utils/date_age_utils.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_svg_icon.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/state/app_providers.dart';

/// Figma frame `14 · Offline and sync` (node 2:294) — backed by real SQLite
/// `sync_queue` with live pending/failed/conflict counts, full local backfill,
/// batched upload to Neon PostgreSQL, and pull-restore to a new device.
class OfflineSyncScreen extends ConsumerStatefulWidget {
  const OfflineSyncScreen({super.key});

  @override
  ConsumerState<OfflineSyncScreen> createState() => _OfflineSyncScreenState();
}

class _OfflineSyncScreenState extends ConsumerState<OfflineSyncScreen> {
  bool _syncing = false;
  String? _progressLabel;

  Future<void> _syncNow({bool backfillFirst = false}) async {
    if (_syncing) return;
    final configured = ref.read(authClientProvider).isConfigured;
    if (!configured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No cloud server URL is configured in this build.'),
        ),
      );
      return;
    }

    setState(() {
      _syncing = true;
      _progressLabel = backfillFirst
          ? 'Preparing existing local records…'
          : 'Connecting to server…';
    });
    try {
      final backup = ref.read(cloudBackupServiceProvider);
      if (backfillFirst) {
        final queued = await backup.queueFullLocalBackfill();
        if (mounted) {
          setState(
            () => _progressLabel = 'Queued $queued record(s). Uploading…',
          );
        }
      }
      final res = await backup.syncAllToCloud(
        onProgress: (done, remaining) {
          if (mounted) {
            setState(
              () => _progressLabel =
                  'Uploaded $done · $remaining remaining…',
            );
          }
        },
      );
      ref.read(registryRevisionProvider.notifier).bump();
      if (!mounted) return;
      final msg = res.authExpired
          ? 'Session expired. Please sign in again to sync.'
          : (res.failed > 0
              ? 'Uploaded ${res.pushedSynced}; ${res.failed} failed (saved locally, safe to retry).'
              : (res.conflicts > 0
                  ? 'Uploaded ${res.pushedSynced}; ${res.conflicts} conflict(s) need review.'
                  : 'Backed up ${res.pushedSynced} record(s) to cloud database.'));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sync interrupted: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _syncing = false;
          _progressLabel = null;
        });
      }
    }
  }

  Future<void> _restoreFromCloud() async {
    if (_syncing) return;
    final configured = ref.read(authClientProvider).isConfigured;
    if (!configured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No cloud server URL is configured in this build.'),
        ),
      );
      return;
    }
    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore from cloud database?'),
        content: const Text(
          'Downloads all children, screenings, aliases, and follow-up outcomes assigned to your account from PostgreSQL onto this phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (proceed != true || !mounted) return;

    setState(() {
      _syncing = true;
      _progressLabel = 'Downloading snapshot from cloud…';
    });
    try {
      final restored =
          await ref.read(cloudBackupServiceProvider).restoreFromCloud();
      ref.read(registryRevisionProvider.notifier).bump();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Restored ${restored.children} children, ${restored.screenings} screenings, ${restored.followUps} follow-ups.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Restore failed: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _syncing = false;
          _progressLabel = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshotAsync = ref.watch(syncStatusProvider);
    final isOnline = ref.watch(connectivityStatusProvider).value ?? false;
    final baseUrl = ref.watch(apiBaseUrlProvider);
    final serverHost =
        baseUrl.isEmpty ? null : Uri.tryParse(baseUrl)?.host;

    final autoSync = ref.watch(autoSyncStateProvider);
    final busy = _syncing || autoSync.isRunning;

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Offline & sync',
        onBack: () => context.pop(),
      ),
      body: snapshotAsync.when(
        loading: () => const NtLoadingState(message: 'Loading sync queue…'),
        error: (_, _) => const NtErrorState(
          title: 'Could not read queue',
          message: 'Unable to load local sync status.',
        ),
        data: (snap) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenX,
            8,
            AppSpacing.screenX,
            24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const NtEyebrow('DEVICE STATUS'),
              const SizedBox(height: 6),
              const Text('Work offline', style: AppTypography.displayTitle),
              const SizedBox(height: 6),
              Text(
                serverHost == null
                    ? 'Your screenings stay on this device (no cloud server configured).'
                    : 'Connected to $serverHost. Sync uploads local records safely to Neon PostgreSQL.',
                style: AppTypography.body,
              ),
              const SizedBox(height: 16),
              NtTintCard(
                color: isOnline ? AppColors.primaryContainer : AppColors.mamBg,
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: (isOnline
                                    ? AppColors.heroBadgeBg
                                    : AppColors.heroMamText)
                                .withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            isOnline
                                ? Icons.wifi_rounded
                                : Icons.wifi_off_rounded,
                            size: 19,
                            color: isOnline
                                ? AppColors.primary
                                : AppColors.mamText,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          isOnline ? 'Online' : 'Offline',
                          style: AppTypography.sectionTitle.copyWith(
                            color: isOnline
                                ? AppColors.primary
                                : AppColors.mamText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${snap.pendingCount} pending · ${snap.failedCount} failed · ${snap.conflictCount} conflicts · ${snap.syncedCount} synced',
                      style: AppTypography.helper.copyWith(
                        color: isOnline ? AppColors.primary : AppColors.mamText,
                      ),
                    ),
                    if (snap.waitingCount > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${snap.waitingChildrenCount} children · ${snap.waitingScreeningsCount} screenings · ${snap.waitingOutcomesCount} follow-up outcomes',
                        style: AppTypography.caption,
                      ),
                    ],
                    if (snap.failedCount > 0 &&
                        (snap.topFailureSummary != null ||
                            snap.topFailureCode != null)) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.samBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Last error (${snap.topFailureCode ?? "ERROR"}): ${snap.topFailureSummary ?? "Unknown error"}',
                          style: AppTypography.captionBold.copyWith(
                            color: AppColors.samText,
                          ),
                        ),
                      ),
                    ],
                    if (autoSync.statusText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        autoSync.statusText!,
                        style: AppTypography.captionBold.copyWith(
                          color: autoSync.lastErrorCode != null
                              ? AppColors.samText
                              : AppColors.primary,
                        ),
                      ),
                    ],
                    if (autoSync.isRunning || _syncing) ...[
                      const SizedBox(height: 8),
                      const LinearProgressIndicator(
                        color: AppColors.primary,
                        backgroundColor: AppColors.surfaceMuted,
                      ),
                    ],
                    if (_progressLabel != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _progressLabel!,
                        style: AppTypography.captionBold.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              NtPrimaryButton(
                label: busy ? 'Syncing automatically…' : 'Sync now',
                onPressed: busy
                    ? null
                    : () => ref
                        .read(autoSyncCoordinatorProvider)
                        .runIfReady(forceRetryFailed: true),
              ),
              const SizedBox(height: 8),
              NtSecondaryButton(
                label: 'Back up all existing records to cloud',
                onPressed: busy ? null : () => _syncNow(backfillFirst: true),
              ),
              const SizedBox(height: 8),
              NtOutlinedButton(
                label: 'Restore from cloud database',
                onPressed: busy ? null : _restoreFromCloud,
              ),
              const SizedBox(height: 6),
              const Text(
                'Auto-sync is enabled: records upload automatically whenever you are online — no need to tap repeatedly.',
                style: AppTypography.caption,
              ),
              const SizedBox(height: 18),
              const Text(
                'Pending synchronisation',
                style: AppTypography.sectionTitle,
              ),
              const SizedBox(height: 10),
              if (snap.items.isEmpty)
                const NtEmptyState(
                  title: 'Queue is empty',
                  message: 'All saved screenings have been synced.',
                )
              else
                NtCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (int i = 0;
                          i < (snap.items.length > 25 ? 25 : snap.items.length);
                          i++) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              const NtIconTile(
                                size: 38,
                                radius: AppRadii.iconTile,
                                child: NtSvgIcon(NtAssets.sync, size: 18),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${snap.items[i].entityType} · ${snap.items[i].operationType}',
                                      style: AppTypography.cardTitle,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${snap.items[i].syncState} · ${snap.items[i].lastErrorSummary ?? formatDisplayDate(snap.items[i].createdAt)}',
                                      style: AppTypography.caption,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (i !=
                                (snap.items.length > 25
                                        ? 25
                                        : snap.items.length) -
                                    1 ||
                            snap.items.length > 25)
                          const Divider(indent: 14, endIndent: 14),
                      ],
                      if (snap.items.length > 25)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Text(
                            '…and ${snap.items.length - 25} more queued record(s)',
                            style: AppTypography.captionBold,
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              NtTintCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: AppColors.primary,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Successfully synchronised',
                            style: AppTypography.bodyBold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      snap.lastSuccessfulSyncAt == null
                          ? 'Last sync: Not synced yet — tap "Back up all existing records to cloud".'
                          : 'Last sync: ${formatDisplayDate(snap.lastSuccessfulSyncAt)}',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              NtMutedCard(
                onTap: () => context.push('/sync/online'),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.cloud_done_outlined,
                          size: 18,
                          color: AppColors.primaryAccent,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'See the online sync state',
                            style: AppTypography.bodyBold,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Uploads resume safely with idempotency keys when online.',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

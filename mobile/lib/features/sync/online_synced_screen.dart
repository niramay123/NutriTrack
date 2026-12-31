import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/utils/date_age_utils.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/state/app_providers.dart';

/// Figma frame `22 · Online and synced` (node 2:1468) — live SQLite counts.
class OnlineSyncedScreen extends ConsumerWidget {
  const OnlineSyncedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snap = ref.watch(syncStatusProvider).value;
    final conflicts = snap?.conflictCount ?? 0;
    final waiting = snap?.waitingCount ?? 0;
    final allClear = conflicts == 0 && waiting == 0;
    final heading = conflicts > 0
        ? 'Conflicts need review'
        : (allClear
            ? 'All records synced'
            : '$waiting record${waiting == 1 ? "" : "s"} waiting to sync');
    final subtitle = allClear
        ? 'This device is connected and up to date with your assigned centres.'
        : 'Local records are safely stored on this device and queued for synchronisation.';

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Online & synced',
        onBack: () => context.pop(),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenX,
                20,
                AppSpacing.screenX,
                24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NtIconTile(
                    size: 64,
                    radius: 20,
                    child: Icon(
                      allClear
                          ? Icons.cloud_done_rounded
                          : (conflicts > 0
                              ? Icons.warning_amber_rounded
                              : Icons.cloud_queue_rounded),
                      size: 30,
                      color:
                          conflicts > 0 ? AppColors.samText : AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const NtEyebrow('DEVICE STATUS'),
                  const SizedBox(height: 6),
                  Text(
                    heading,
                    style: AppTypography.displayTitle,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: AppTypography.body,
                  ),
                  const SizedBox(height: 20),
                  NtTintCard(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.check_circle_outline_rounded,
                              size: 19,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${snap?.pendingCount ?? 0} pending · ${snap?.failedCount ?? 0} failed · ${snap?.conflictCount ?? 0} conflicts',
                                style: AppTypography.bodyBold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          snap?.lastSuccessfulSyncAt == null
                              ? 'Remote sync backend connects in Phase 9.'
                              : 'Last sync: ${formatDisplayDate(snap!.lastSuccessfulSyncAt)}',
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const NtNoticeCard(
                    eyebrow: 'LOCAL-FIRST STORAGE',
                    message:
                        'Idempotency keys, retry backoff, and conflict tracking are active in SQLite. Spring Boot REST transport connects in Phase 9.',
                  ),
                ],
              ),
            ),
          ),
          NtBottomActionBar(
            child: NtPrimaryButton(
              label: 'Back to Home',
              onPressed: () => context.go('/home'),
            ),
          ),
        ],
      ),
    );
  }
}

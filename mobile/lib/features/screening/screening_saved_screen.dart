import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_svg_icon.dart';
import '../../shared/domain/nutritrack_enums.dart';
import '../../shared/models/child_registry_models.dart';
import '../../shared/state/app_providers.dart';

/// Figma frame `10 · Successful save` (node 2:190) — reads real persisted
/// screening summary, pending sync queue count, and next pending child.
class ScreeningSavedScreen extends ConsumerWidget {
  const ScreeningSavedScreen({super.key, required this.childId});

  final String childId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(lastSavedScreeningProvider);
    final pendingSync = ref.watch(pendingSyncCountProvider).value ?? 0;
    final allPending = ref
            .watch(dbChildSummariesProvider)
            .value
            ?.where((c) =>
                c.id != childId &&
                c.latestOutcome == FollowUpAttendanceOutcome.pending)
            .toList() ??
        const <ChildSummaryItem>[];
    final nextPending = allPending.isNotEmpty ? allPending.first : null;

    return Scaffold(
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Container(
              height: AppSpacing.topBarHeight,
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.screenX),
              alignment: Alignment.centerLeft,
              child: const Text(
                'Follow-up saved',
                style: AppTypography.tabTitle,
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenX,
                28,
                AppSpacing.screenX,
                24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const NtIconTile(
                    size: 64,
                    radius: 20,
                    child: Icon(
                      Icons.check_rounded,
                      color: AppColors.primary,
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const NtEyebrow('FOLLOW-UP COMPLETE'),
                  const SizedBox(height: 6),
                  const Text(
                    'Screening saved',
                    style: AppTypography.displayTitle,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    summary == null
                        ? 'Saved locally on this device.'
                        : '${summary.childName} · ${summary.permanentChildId}\n${summary.dateDisplay} · ${summary.visitLabel}',
                    style: AppTypography.body,
                  ),
                  const SizedBox(height: 22),
                  NtTintCard(
                    color: AppColors.mamBg,
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const NtSvgIcon(
                              NtAssets.sync,
                              size: 18,
                              color: AppColors.mamText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Pending synchronisation ($pendingSync queued)',
                                style: AppTypography.cardTitle.copyWith(
                                  color: AppColors.mamText,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Saved on this device. The record will sync when a connection is available.',
                          style: AppTypography.helper.copyWith(
                            color: AppColors.mamText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (nextPending != null) ...[
                    const SizedBox(height: 14),
                    NtMutedCard(
                      padding: const EdgeInsets.all(15),
                      onTap: () =>
                          context.push('/screening/${nextPending.id}'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          NtEyebrow(
                            'UP NEXT · ${nextPending.awcName.toUpperCase()}',
                          ),
                          const SizedBox(height: 6),
                          Text(
                            nextPending.displayName,
                            style: AppTypography.cardTitle,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${nextPending.permanentChildId} · Previous ${nextPending.previousClassification?.label ?? "None"}',
                            style: AppTypography.caption,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          NtBottomActionBar(
            child: Column(
              children: [
                NtPrimaryButton(
                  label: nextPending != null ? 'Next child' : 'View profile',
                  onPressed: () {
                    if (nextPending != null) {
                      context.push('/screening/${nextPending.id}');
                    } else {
                      context.go('/children/$childId');
                    }
                  },
                ),
                const SizedBox(height: 8),
                NtOutlinedButton(
                  label: 'Back to follow-ups',
                  onPressed: () => context.go('/follow-ups'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/utils/date_age_utils.dart';
import '../../core/widgets/nt_badges.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_svg_icon.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/state/app_providers.dart';
import '../../shared/state/preview_providers.dart';

/// Figma frame `03 · Home` (node 2:26) — backed by live Drift/SQLite KPIs
/// and persistent sync-queue status (zero hardcoded child counts).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeAwc = ref.watch(activeAwcProvider).value;
    final kpiAsync = ref.watch(dbDashboardSummaryProvider);
    final syncSnapshot = ref.watch(syncStatusProvider).value;
    final surfaceMode = ref.watch(previewSurfaceModeProvider);
    final isOnline = ref.watch(connectivityStatusProvider).value ?? false;

    final waiting = syncSnapshot?.waitingCount ?? 0;
    final conflicts = syncSnapshot?.conflictCount ?? 0;
    final syncMessage = conflicts > 0
        ? '$conflicts sync conflict${conflicts == 1 ? "" : "s"} need review'
        : isOnline
            ? (waiting == 0
                ? 'Online · All records synced'
                : 'Online · $waiting record${waiting == 1 ? "" : "s"} waiting to sync')
            : (waiting == 0
                ? 'Offline · All saved records on device'
                : 'Offline · $waiting record${waiting == 1 ? "" : "s"} waiting to sync');

    return Scaffold(
      body: Column(
        children: [
          NtTabHeaderBar(
            title: 'NutriTrack',
            leading: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(AppRadii.iconTileLg),
              ),
              alignment: Alignment.center,
              child: const NtSvgIcon(NtAssets.brandHome, size: 21),
            ),
            trailing: NtRoundIconButton(
              icon: const NtSvgIcon(NtAssets.user, size: 21),
              tooltip: 'Profile and settings',
              onTap: () => context.push('/settings'),
            ),
          ),
          Expanded(
            child: switch (surfaceMode) {
              PreviewSurfaceMode.loading => const NtLoadingState(
                  message: 'Loading dashboard summary…',
                ),
              PreviewSurfaceMode.error => NtErrorState(
                  title: 'Could not load dashboard',
                  message:
                      'Please try again. Your locally saved screenings are safe.',
                  onRetry: () => ref
                      .read(previewSurfaceModeProvider.notifier)
                      .setMode(PreviewSurfaceMode.normal),
                ),
              PreviewSurfaceMode.empty => NtEmptyState(
                  title: 'No screening records yet',
                  message:
                      'Register a child or import a workbook to start tracking.',
                  actionLabel: 'Register New Child',
                  onAction: () => context.push('/children/register'),
                ),
              PreviewSurfaceMode.normal => kpiAsync.when(
                  loading: () => const NtLoadingState(
                    message: 'Loading dashboard summary…',
                  ),
                  error: (_, _) => NtErrorState(
                    title: 'Could not load dashboard',
                    message: 'Unable to query local SQLite metrics.',
                    onRetry: () =>
                        ref.read(registryRevisionProvider.notifier).bump(),
                  ),
                  data: (kpi) {
                    final isVisit1 = kpi.visitType == 'VISIT_1';
                    final progressRatio = kpi.totalRegisteredChildren == 0
                        ? 0.0
                        : (kpi.completedFollowUps /
                                kpi.totalRegisteredChildren)
                            .clamp(0, 1)
                            .toDouble();
                    final recent = kpi.recentChild;

                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenX,
                        10,
                        AppSpacing.screenX,
                        24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          NtCard(
                            onTap: () => context.push('/awc-selection'),
                            child: Row(
                              children: [
                                const NtIconTile(
                                  size: 35,
                                  radius: AppRadii.iconTile,
                                  child: NtSvgIcon(NtAssets.pin, size: 19),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        activeAwc?.name ?? 'Select an AWC',
                                        style: AppTypography.bodyBold,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        activeAwc?.code ??
                                            'Tap to choose or add a centre',
                                        style: AppTypography.caption,
                                      ),
                                    ],
                                  ),
                                ),
                                const NtSvgIcon(
                                  NtAssets.chevronRight,
                                  size: 17,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sectionGap),
                          NtOfflineBanner(
                            message: syncMessage,
                            isWarning: conflicts > 0 ||
                                (syncSnapshot?.failedCount ?? 0) > 0,
                            onTap: () => context.push(
                              (isOnline && waiting == 0 && conflicts == 0)
                                  ? '/sync/online'
                                  : '/sync',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sectionGap),
                          NtCard(
                            color: AppColors.primary,
                            borderColor: null,
                            padding: const EdgeInsets.all(AppSpacing.heroPad),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          NtEyebrow(
                                            'SCREENING YEAR',
                                            color: AppColors.heroMutedText,
                                          ),
                                          const SizedBox(height: 4),
                                          const Text(
                                            '2026–27',
                                            style: AppTypography.heroYear,
                                          ),
                                        ],
                                      ),
                                    ),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(20),
                                      onTap: () => ref
                                          .read(activeCycleIdProvider.notifier)
                                          .select(
                                            isVisit1
                                                ? 'cyc-2026-27-v2'
                                                : 'cyc-2026-27-v1',
                                          ),
                                      child: NtBadge.visitCycle(
                                        isVisit1 ? 'VISIT 1' : 'VISIT 2',
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    _VisitSwitchPill(
                                      label: 'V1 · Apr–Sep',
                                      selected: isVisit1,
                                      onTap: () => ref
                                          .read(activeCycleIdProvider.notifier)
                                          .select('cyc-2026-27-v1'),
                                    ),
                                    _VisitSwitchPill(
                                      label: 'V2 · Oct–Mar',
                                      selected: !isVisit1,
                                      onTap: () => ref
                                          .read(activeCycleIdProvider.notifier)
                                          .select('cyc-2026-27-v2'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '${isVisit1 ? "April 2026 – September 2026" : "October 2026 – March 2027"} · ${kpi.awcsVisitedCount} / ${kpi.totalAwcsCount} AWCs Visited (SAM & MAM Screened)',
                                  style: AppTypography.caption.copyWith(
                                    color: Colors.white.withValues(alpha: 0.9),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    _HeroStat(
                                      value: '${kpi.totalChildren}',
                                      label: 'Screened',
                                      valueColor: Colors.white,
                                    ),
                                    _HeroStat(
                                      value: '${kpi.samCount}',
                                      label: 'SAM',
                                      valueColor: AppColors.heroSamText,
                                    ),
                                    _HeroStat(
                                      value: '${kpi.mamCount}',
                                      label: 'MAM',
                                      valueColor: AppColors.heroMamText,
                                    ),
                                    _HeroStat(
                                      value: '${kpi.normalCount}',
                                      label: 'Normal',
                                      valueColor: AppColors.heroNormalText,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sectionGap),
                          Row(
                            children: [
                              Expanded(
                                child: NtPrimaryButton(
                                  label: 'Start Follow-up',
                                  onPressed: () => context.go('/follow-ups'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: NtSecondaryButton(
                                  label: 'Register New Child',
                                  onPressed: () =>
                                      context.push('/children/register'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sectionGap),
                          NtMutedCard(
                            padding: const EdgeInsets.all(13),
                            onTap: () => context.go('/follow-ups'),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${isVisit1 ? "Visit 1" : "Visit 2"} progress',
                                        style: AppTypography.bodyBold,
                                      ),
                                    ),
                                    Text(
                                      '${kpi.completedFollowUps} / ${kpi.totalRegisteredChildren}',
                                      style: AppTypography.captionBold,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.progressBar,
                                  ),
                                  child: SizedBox(
                                    height: 6,
                                    child: LinearProgressIndicator(
                                      value: progressRatio,
                                      backgroundColor: AppColors.progressTrack,
                                      color: AppColors.primaryAccent,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '${kpi.completedFollowUps} screened in ${isVisit1 ? "V1" : "V2"} · ${kpi.pendingFollowUps} not in ${isVisit1 ? "V1" : "V2"} list · ${kpi.totalRegisteredChildren} total registered',
                                  style: AppTypography.captionMedium,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sectionGap),
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Recently screened',
                                  style: AppTypography.sectionTitle,
                                ),
                              ),
                              TextButton(
                                onPressed: () => context.go('/children'),
                                child: const Text(
                                  'See all',
                                  style: AppTypography.captionBold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          if (recent == null)
                            NtMutedCard(
                              child: const Text(
                                'No children registered yet. Register a child or import SAM_MAM 26-27.xlsx from Profile & settings.',
                                style: AppTypography.caption,
                              ),
                            )
                          else
                            NtCard(
                              onTap: () =>
                                  context.push('/children/${recent.id}'),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          recent.displayName,
                                          style: AppTypography.cardTitle,
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${formatAgeLabel(recent.dob)} · ${recent.awcName}',
                                          style: AppTypography.caption,
                                        ),
                                      ],
                                    ),
                                  ),
                                  NtBadge.forClassification(
                                    recent.currentClassification,
                                  ),
                                  const SizedBox(width: 8),
                                  const NtSvgIcon(
                                    NtAssets.chevronRightSm,
                                    size: 16,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
            },
          ),
        ],
      ),
    );
  }
}

class _VisitSwitchPill extends StatelessWidget {
  const _VisitSwitchPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(99),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? Colors.white
              : Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          label,
          style: AppTypography.badge.copyWith(
            color: selected ? AppColors.primary : Colors.white,
          ),
        ),
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.value,
    required this.label,
    required this.valueColor,
  });

  final String value;
  final String label;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: AppTypography.statValue.copyWith(color: valueColor),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: AppTypography.navLabelInactive.copyWith(color: Colors.white),
          ),
        ],
      ),
    );
  }
}

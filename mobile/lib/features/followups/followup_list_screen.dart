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
import '../../core/widgets/nt_inputs.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_svg_icon.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/domain/nutritrack_enums.dart';
import '../../shared/models/child_registry_models.dart';
import '../../shared/state/app_providers.dart';
import '../../shared/state/preview_providers.dart';
import '../reports/reports_service.dart';
import '../reports/visit_coverage_analytics.dart';

/// Figma frame `11 · Follow-up list` (node 2:204) — simplified to strictly
/// 2 visits (`VISIT 1 · APR–SEP` and `VISIT 2 · OCT–MAR`), with SAM/MAM filter
/// chips, `Follow-up` status wording, compact visit badges,
/// Absent/Migrated outcome recording, and direct Child Profile navigation.
class FollowUpListScreen extends ConsumerStatefulWidget {
  const FollowUpListScreen({super.key});

  @override
  ConsumerState<FollowUpListScreen> createState() => _FollowUpListScreenState();
}

class _FollowUpListScreenState extends ConsumerState<FollowUpListScreen> {
  String _selectedTab = 'All';

  String _outcomeLabel(FollowUpAttendanceOutcome o) => switch (o) {
        FollowUpAttendanceOutcome.notAvailable => 'Absent / Not available',
        FollowUpAttendanceOutcome.transferred => 'Migrated / Transferred',
        _ => o.label,
      };

  Future<void> _openOutcomeSheet(
    ChildSummaryItem child,
    String activeVisitCycleId,
  ) async {
    var targetCycleId = activeVisitCycleId == 'cyc-2026-27-v1'
        ? 'cyc-2026-27-v1'
        : 'cyc-2026-27-v2';

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(child.displayName, style: AppTypography.appBarTitle),
                const SizedBox(height: 4),
                const Text(
                  'Choose Visit 1 or Visit 2 and record status. Absent/Migrated shows directly in Screening History.',
                  style: AppTypography.caption,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    NtFilterChip(
                      label: 'Visit 1 · Apr–Sep',
                      selected: targetCycleId == 'cyc-2026-27-v1',
                      onTap: () => setSheetState(
                        () => targetCycleId = 'cyc-2026-27-v1',
                      ),
                    ),
                    const SizedBox(width: 8),
                    NtFilterChip(
                      label: 'Visit 2 · Oct–Mar',
                      selected: targetCycleId == 'cyc-2026-27-v2',
                      onTap: () => setSheetState(
                        () => targetCycleId = 'cyc-2026-27-v2',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (final outcome in FollowUpAttendanceOutcome.values)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      _outcomeLabel(outcome),
                      style: AppTypography.bodyBold,
                    ),
                    trailing: (targetCycleId == activeVisitCycleId &&
                            child.latestOutcome == outcome)
                        ? const Icon(
                            Icons.check_rounded,
                            color: AppColors.primary,
                          )
                        : null,
                    onTap: () async {
                      if (outcome == FollowUpAttendanceOutcome.completed) {
                        final vParam = targetCycleId == 'cyc-2026-27-v1'
                            ? 'VISIT_1'
                            : 'VISIT_2';
                        Navigator.of(ctx).pop();
                        context.push('/screening/${child.id}?visit=$vParam');
                        return;
                      }
                      await ref
                          .read(localScreeningRepositoryProvider)
                          .recordFollowUpOutcome(
                            childId: child.id,
                            awcId: child.awcId,
                            cycleId: targetCycleId,
                            outcome: outcome,
                          );
                      ref.read(registryRevisionProvider.notifier).bump();
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  ({String label, Color bg, Color fg}) _badgeForChild(
    ChildSummaryItem child,
    ChildCohortRow? cohort,
  ) {
    if (child.latestOutcome != FollowUpAttendanceOutcome.pending &&
        child.latestOutcome != FollowUpAttendanceOutcome.completed) {
      return (
        label: _outcomeLabel(child.latestOutcome),
        bg: AppColors.surfaceMuted,
        fg: AppColors.textSecondary,
      );
    }
    if (cohort == null) {
      return child.latestOutcome == FollowUpAttendanceOutcome.completed
          ? (
              label: 'Completed',
              bg: AppColors.normalBg,
              fg: AppColors.normalText,
            )
          : (
              label: 'Pending',
              bg: AppColors.mamBg,
              fg: AppColors.mamText,
            );
    }
    return switch (cohort.cohortStatus) {
      ChildCohortStatus.repeated => (
          label: 'Repeat (${cohort.inferredTransitionLabel})',
          bg: AppColors.primaryContainer,
          fg: AppColors.primary,
        ),
      ChildCohortStatus.inferredHealthy => (
          label: 'Follow-up',
          bg: AppColors.normalBg,
          fg: AppColors.normalText,
        ),
      ChildCohortStatus.pendingUnvisitedAwc => (
          label: 'Pending (V2 unvisited)',
          bg: AppColors.mamBg,
          fg: AppColors.mamText,
        ),
      ChildCohortStatus.newInV2V1Visited => (
          label: 'New in V2',
          bg: AppColors.primaryContainer,
          fg: AppColors.primary,
        ),
      ChildCohortStatus.newInV2V1NotVisited => (
          label: 'New in V2',
          bg: AppColors.primaryContainer,
          fg: AppColors.primary,
        ),
      ChildCohortStatus.other => child.latestOutcome ==
              FollowUpAttendanceOutcome.completed
          ? (
              label: 'Completed',
              bg: AppColors.normalBg,
              fg: AppColors.normalText,
            )
          : (
              label: 'Pending',
              bg: AppColors.mamBg,
              fg: AppColors.mamText,
            ),
    };
  }

  String _subtitleForChild(ChildSummaryItem child, ChildCohortRow? cohort) {
    if (cohort == null) {
      final prev = child.previousClassification?.label ?? 'None';
      final dt = child.lastScreeningDate == null
          ? 'Not screened'
          : formatDisplayDate(
              child.lastScreeningDate,
              monthOnlyLabel: child.lastScreeningMonthLabel,
            );
      return 'Latest: $prev · $dt';
    }
    final v1 = cohort.v1Classification == null
        ? null
        : '${cohort.v1Classification!.code} (${cohort.v1MonthLabel ?? "V1"})';
    final v2 = cohort.v2Classification == null
        ? null
        : '${cohort.v2Classification!.code} (${cohort.v2MonthLabel ?? "V2"})';

    return switch (cohort.cohortStatus) {
      ChildCohortStatus.repeated => 'V1: $v1  →  V2: $v2',
      ChildCohortStatus.inferredHealthy =>
        'V1: $v1 · Not in V2 list (AWC visited)',
      ChildCohortStatus.pendingUnvisitedAwc =>
        'V1: $v1 · AWC not yet visited in V2',
      ChildCohortStatus.newInV2V1Visited =>
        'V2: $v2 · Healthy/absent in V1',
      ChildCohortStatus.newInV2V1NotVisited =>
        'V2: $v2 · AWC not visited in V1',
      ChildCohortStatus.other => v1 != null
          ? 'V1: $v1'
          : (v2 != null ? 'V2: $v2' : 'Not screened yet'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final awcAsync = ref.watch(activeAwcProvider);
    final queueAsync = ref.watch(followUpQueueProvider);
    final coverageAsync = ref.watch(dbAwcVisitCoverageProvider);
    final rawCycleId = ref.watch(activeCycleIdProvider);
    final isVisit1 = rawCycleId == 'cyc-2026-27-v1';
    final cycleId = isVisit1 ? 'cyc-2026-27-v1' : 'cyc-2026-27-v2';
    final surfaceMode = ref.watch(previewSurfaceModeProvider);

    return Scaffold(
      body: Column(
        children: [
          NtTabHeaderBar(
            title: 'Follow-ups',
            trailing: NtRoundIconButton(
              icon: const NtSvgIcon(NtAssets.reportTop, size: 20),
              tooltip: 'Reports',
              onTap: () => context.go('/reports'),
            ),
          ),
          Expanded(
            child: switch (surfaceMode) {
              PreviewSurfaceMode.loading => const NtLoadingState(
                  message: 'Loading follow-up queue…',
                ),
              PreviewSurfaceMode.error => NtErrorState(
                  title: 'Could not load follow-ups',
                  message: 'Please retry to view your AWC queue.',
                  onRetry: () => ref
                      .read(previewSurfaceModeProvider.notifier)
                      .setMode(PreviewSurfaceMode.normal),
                ),
              PreviewSurfaceMode.empty => NtEmptyState(
                  title: 'No follow-ups in this cycle',
                  message: 'Select another AWC or register a child.',
                  actionLabel: 'Choose a centre',
                  onAction: () => context.push('/awc-selection'),
                ),
              PreviewSurfaceMode.normal => queueAsync.when(
                  loading: () => const NtLoadingState(
                    message: 'Loading follow-up queue…',
                  ),
                  error: (_, _) => NtErrorState(
                    title: 'Could not load queue',
                    message: 'Unable to read local follow-up queue.',
                    onRetry: () =>
                        ref.read(registryRevisionProvider.notifier).bump(),
                  ),
                  data: (queue) {
                    final activeAwc = awcAsync.value;
                    final cov = coverageAsync.value;
                    final awcCov = (cov == null || activeAwc == null)
                        ? null
                        : cov.awcStats
                            .where((a) => a.location.id == activeAwc.id)
                            .firstOrNull;
                    final cohortByChild = {
                      if (cov != null)
                        for (final r in cov.childRows) r.childId: r,
                    };

                    final v2SamCount = awcCov?.v2Sam ?? 0;
                    final v2MamCount = awcCov?.v2Mam ?? 0;
                    final repeatCount = awcCov?.repeatedCount ?? 0;
                    final followUpCount = awcCov?.inferredHealthyCount ?? 0;
                    final pendingCount = awcCov?.pendingUnvisitedCount ??
                        queue
                            .where((c) =>
                                c.latestOutcome ==
                                FollowUpAttendanceOutcome.pending)
                            .length;
                    final newV2Count = awcCov?.newInV2Total ?? 0;

                    final filtered = queue.where((c) {
                      final cr = cohortByChild[c.id];
                      final st = cr?.cohortStatus;
                      final cls = isVisit1
                          ? (cr?.v1Classification ?? c.currentClassification)
                          : (cr?.v2Classification ??
                              cr?.v1Classification ??
                              c.currentClassification);

                      return switch (_selectedTab) {
                        'SAM' => cls == NutritionalClassification.sam,
                        'MAM' => cls == NutritionalClassification.mam,
                        'Follow-up' =>
                          st == ChildCohortStatus.inferredHealthy,
                        'Pending' =>
                          st == ChildCohortStatus.pendingUnvisitedAwc ||
                              (st == null &&
                                  c.latestOutcome ==
                                      FollowUpAttendanceOutcome.pending),
                        'Repeat' => st == ChildCohortStatus.repeated,
                        'New V2' => st == ChildCohortStatus.newInV2V1Visited ||
                            st == ChildCohortStatus.newInV2V1NotVisited,
                        'Absent / Migrated' => c.latestOutcome !=
                                FollowUpAttendanceOutcome.pending &&
                            c.latestOutcome !=
                                FollowUpAttendanceOutcome.completed,
                        _ => true,
                      };
                    }).toList();

                    final firstPending = queue.firstWhere(
                      (c) =>
                          c.latestOutcome == FollowUpAttendanceOutcome.pending,
                      orElse: () => queue.isNotEmpty
                          ? queue.first
                          : ChildSummaryItem(
                              id: '',
                              permanentChildId: '',
                              displayName: '',
                              dob: null,
                              gender: Gender.unknown,
                              guardianName: null,
                              awcId: '',
                              awcCode: null,
                              awcName: '',
                              currentClassification:
                                  NutritionalClassification.notAssessed,
                              previousClassification: null,
                              lastScreeningDate: null,
                              latestOutcome: FollowUpAttendanceOutcome.pending,
                              isArchived: false,
                              hasReferral: false,
                              aliases: const [],
                            ),
                    );

                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenX,
                        6,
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
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            activeAwc?.code ??
                                                'Tap to choose or add a centre',
                                            style: AppTypography.caption,
                                          ),
                                          if (awcCov != null) ...[
                                            NtBadge(
                                              label: awcCov.v1Visited
                                                  ? 'V1 visited'
                                                  : 'V1 not visited',
                                              backgroundColor: awcCov.v1Visited
                                                  ? AppColors.primaryContainer
                                                  : AppColors.surfaceMuted,
                                              textColor: awcCov.v1Visited
                                                  ? AppColors.primary
                                                  : AppColors.textSecondary,
                                            ),
                                            NtBadge(
                                              label: awcCov.v2Visited
                                                  ? 'V2 visited'
                                                  : (awcCov.v1Visited
                                                      ? 'V2 pending'
                                                      : 'V2 not visited'),
                                              backgroundColor: awcCov.v2Visited
                                                  ? AppColors.primaryContainer
                                                  : (awcCov.v1Visited
                                                      ? AppColors.mamBg
                                                      : AppColors.surfaceMuted),
                                              textColor: awcCov.v2Visited
                                                  ? AppColors.primary
                                                  : (awcCov.v1Visited
                                                      ? AppColors.mamText
                                                      : AppColors
                                                          .textSecondary),
                                            ),
                                          ],
                                        ],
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
                          if (cov != null) ...[
                            const SizedBox(height: 8),
                            NtMutedCard(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              onTap: () =>
                                  context.push('/follow-ups/visited-summary'),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.analytics_outlined,
                                    size: 18,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Visited AWCs cumulative summary & export (${cov.totals.awcsVisitedV2} / ${cov.totals.totalAwcs})',
                                      style: AppTypography.captionBold.copyWith(
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                  const NtSvgIcon(
                                    NtAssets.chevronRightSm,
                                    size: 16,
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          // Clean 2-visit switcher only (no 3rd confusing dashboard!)
                          Row(
                            children: [
                              Expanded(
                                child: NtFilterChip(
                                  label: 'VISIT 1 · Apr–Sep',
                                  selected: isVisit1,
                                  onTap: () => ref
                                      .read(activeCycleIdProvider.notifier)
                                      .select('cyc-2026-27-v1'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: NtFilterChip(
                                  label: 'VISIT 2 · Oct–Mar',
                                  selected: !isVisit1,
                                  onTap: () => ref
                                      .read(activeCycleIdProvider.notifier)
                                      .select('cyc-2026-27-v2'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          NtTintCard(
                            padding: const EdgeInsets.all(15),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                NtEyebrow(
                                  isVisit1
                                      ? 'VISIT 1 · APR–SEP SUMMARY'
                                      : 'VISIT 2 · OCT–MAR SUMMARY',
                                ),
                                const SizedBox(height: 10),
                                if (isVisit1 && awcCov != null)
                                  Row(
                                    children: [
                                      _SummaryStat(
                                        value: '${awcCov.v1Total}',
                                        label: 'V1 total',
                                      ),
                                      _SummaryStat(
                                        value: '${awcCov.v1Sam}',
                                        label: 'SAM',
                                      ),
                                      _SummaryStat(
                                        value: '${awcCov.v1Mam}',
                                        label: 'MAM',
                                      ),
                                    ],
                                  )
                                else ...[
                                  Row(
                                    children: [
                                      _SummaryStat(
                                        value: '$v2SamCount',
                                        label: 'V2 SAM',
                                      ),
                                      _SummaryStat(
                                        value: '$v2MamCount',
                                        label: 'V2 MAM',
                                      ),
                                      _SummaryStat(
                                        value: '${v2SamCount + v2MamCount}',
                                        label: 'V2 total',
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  const Divider(height: 1),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      _SummaryStat(
                                        value: '$repeatCount',
                                        label: 'Repeat',
                                      ),
                                      _SummaryStat(
                                        value: '$followUpCount',
                                        label: 'Follow-up',
                                      ),
                                      _SummaryStat(
                                        value: '$pendingCount',
                                        label: 'Pending',
                                      ),
                                      _SummaryStat(
                                        value: '$newV2Count',
                                        label: 'New V2',
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final tab in [
                                  'All',
                                  'SAM',
                                  'MAM',
                                  'Repeat',
                                  'Follow-up',
                                  'Pending',
                                  'New V2',
                                  'Absent / Migrated',
                                ]) ...[
                                  NtFilterChip(
                                    label: tab,
                                    selected: _selectedTab == tab,
                                    onTap: () =>
                                        setState(() => _selectedTab = tab),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (filtered.isEmpty)
                            NtEmptyState(
                              title: queue.isEmpty
                                  ? 'No children in this AWC yet'
                                  : 'No children in this group',
                              message: queue.isEmpty
                                  ? 'Register a child or import the Excel workbook.'
                                  : 'Switch filter tabs to view other children.',
                              actionLabel: queue.isEmpty
                                  ? 'Register New Child'
                                  : null,
                              onAction: queue.isEmpty
                                  ? () => context.push('/children/register')
                                  : null,
                            )
                          else
                            ...filtered.map((child) {
                              final cohort = cohortByChild[child.id];
                              final badge = _badgeForChild(child, cohort);
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: NtCard(
                                  padding: const EdgeInsets.all(14),
                                  onTap: () =>
                                      context.push('/children/${child.id}'),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  child.displayName,
                                                  style:
                                                      AppTypography.cardTitle,
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  '${child.permanentChildId} · ${formatAgeLabel(child.dob)}',
                                                  style: AppTypography.caption,
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: NtBadge(
                                              label: badge.label,
                                              backgroundColor: badge.bg,
                                              textColor: badge.fg,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        alignment: WrapAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        spacing: 8,
                                        children: [
                                          Text(
                                            _subtitleForChild(child, cohort),
                                            style: AppTypography.caption,
                                          ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              TextButton(
                                                onPressed: () {
                                                  final vParam = isVisit1
                                                      ? 'VISIT_1'
                                                      : 'VISIT_2';
                                                  context.push(
                                                    '/screening/${child.id}?visit=$vParam',
                                                  );
                                                },
                                                style: TextButton.styleFrom(
                                                  padding: const EdgeInsets
                                                      .symmetric(horizontal: 8),
                                                  minimumSize: const Size(0, 30),
                                                  tapTargetSize:
                                                      MaterialTapTargetSize
                                                          .shrinkWrap,
                                                ),
                                                child: const Text(
                                                  'Screen',
                                                  style:
                                                      AppTypography.captionBold,
                                                ),
                                              ),
                                              TextButton(
                                                onPressed: () =>
                                                    _openOutcomeSheet(
                                                  child,
                                                  cycleId,
                                                ),
                                                style: TextButton.styleFrom(
                                                  padding: const EdgeInsets
                                                      .symmetric(horizontal: 8),
                                                  minimumSize: const Size(0, 30),
                                                  tapTargetSize:
                                                      MaterialTapTargetSize
                                                          .shrinkWrap,
                                                ),
                                                child: const Text(
                                                  'Status',
                                                  style:
                                                      AppTypography.captionBold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          if (queue.isNotEmpty && firstPending.id.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            NtPrimaryButton(
                              label: 'Start next pending child',
                              onPressed: () =>
                                  context.push('/screening/${firstPending.id}'),
                            ),
                          ],
                          const SizedBox(height: 12),
                          const Row(
                            children: [
                              NtSvgIcon(NtAssets.sync, size: 17),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Tap any child to open their full profile & edit visits · Use Status for Absent / Migrated.',
                                  style: AppTypography.helper,
                                ),
                              ),
                            ],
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

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: AppTypography.tileValue.copyWith(color: AppColors.primary),
          ),
          const SizedBox(height: 2),
          Text(label, style: AppTypography.captionMedium),
        ],
      ),
    );
  }
}

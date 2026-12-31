import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/nt_badges.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_inputs.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/domain/nutritrack_enums.dart';
import '../../shared/state/app_providers.dart';
import 'reports_service.dart';
import 'visit_coverage_analytics.dart';

/// Figma frame `12 · Reports` (node 2:242) — backed by live Drift/SQLite with
/// canonical 140-AWC visit coverage, inferred healthy/pending/new-in-V2 cohort
/// tracking, clickable student transition list, monthly trends, combinable
/// filters, and multi-sheet zero-PII `.xlsx` Excel + CSV exports.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String _studentFilter = 'REPEAT'; // REPEAT | CHANGED | INFERRED_HEALTHY | PENDING | NEW_V2 | ALL | <transitionCode>
  bool _showAllStudents = false;

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(liveReportFilterProvider);
    final awcs = ref.watch(dbAwcListProvider).value ?? const [];
    final snapAsync = ref.watch(dbReportSnapshotProvider);

    final selectedAwcLabel = filter.awcId == null
        ? 'All AWCs'
        : awcs
            .where((a) => a.id == filter.awcId)
            .map((a) => a.name)
            .firstOrNull ?? 'All AWCs';

    return Scaffold(
      body: Column(
        children: [
          NtTabHeaderBar(
            title: 'Reports',
            trailing: NtRoundIconButton(
              icon: Icon(
                Icons.tune_rounded,
                size: 20,
                color: filter.advancedFilterCount > 0 || filter.awcId != null
                    ? AppColors.primary
                    : AppColors.textPrimary,
              ),
              backgroundColor:
                  filter.advancedFilterCount > 0 || filter.awcId != null
                      ? AppColors.primaryContainer
                      : AppColors.surfaceIconTile,
              tooltip: 'All report filters',
              onTap: () => context.push('/reports/filters'),
            ),
          ),
          Expanded(
            child: snapAsync.when(
              loading: () =>
                  const NtLoadingState(message: 'Computing nutrition summary…'),
              error: (_, _) => NtErrorState(
                title: 'Could not load reports',
                message: 'Unable to query local SQLite analytics.',
                onRetry: () =>
                    ref.read(registryRevisionProvider.notifier).bump(),
              ),
              data: (snap) {
                final dist = snap.selectedDistribution;
                final matrix = snap.transitionMatrix;
                final cov = snap.coverage.totals;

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
                      const NtEyebrow('SCREENING INSIGHTS'),
                      const SizedBox(height: 6),
                      const Text(
                        'Nutrition summary',
                        style: AppTypography.displayTitle,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Compare Visit 1 and Visit 2, AWC visit coverage, monthly trends, and transitions.',
                        style: AppTypography.body,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: NtDropdownTile(
                              label: 'Year',
                              value: filter.screeningYear,
                              onTap: () => context.push('/reports/filters'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: NtDropdownTile(
                              label: 'Visit',
                              value: filter.visitLabel,
                              onTap: () => context.push('/reports/filters'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: NtDropdownTile(
                              label: 'Centre',
                              value: selectedAwcLabel,
                              onTap: () => context.push('/reports/filters'),
                            ),
                          ),
                        ],
                      ),
                      if (filter.advancedFilterCount > 0) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (filter.monthKey != null)
                              NtBadge(
                                label: 'Month: ${filter.monthKey}',
                                backgroundColor: AppColors.primaryContainer,
                                textColor: AppColors.primary,
                              ),
                            if (filter.awcVisitFilter != 'ALL')
                              NtBadge(
                                label: 'AWC: ${filter.awcVisitFilter}',
                                backgroundColor: AppColors.primaryContainer,
                                textColor: AppColors.primary,
                              ),
                            if (filter.cohortFilter != null)
                              NtBadge(
                                label: 'Cohort: ${filter.cohortFilter}',
                                backgroundColor: AppColors.primaryContainer,
                                textColor: AppColors.primary,
                              ),
                            if (filter.classificationFilter != null)
                              NtBadge(
                                label: 'Class: ${filter.classificationFilter}',
                                backgroundColor: AppColors.primaryContainer,
                                textColor: AppColors.primary,
                              ),
                            if (filter.genderFilter != null)
                              NtBadge(
                                label: 'Gender: ${filter.genderFilter}',
                                backgroundColor: AppColors.primaryContainer,
                                textColor: AppColors.primary,
                              ),
                            if (filter.transitionCategoryFilter != null)
                              NtBadge(
                                label:
                                    'Transition: ${filter.transitionCategoryFilter}',
                                backgroundColor: AppColors.primaryContainer,
                                textColor: AppColors.primary,
                              ),
                            TextButton(
                              onPressed: () => ref
                                  .read(liveReportFilterProvider.notifier)
                                  .reset(),
                              style: TextButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                minimumSize: const Size(0, 26),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text(
                                'Reset',
                                style: AppTypography.captionBold,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),
                      // AWC Visit Coverage card
                      NtCard(
                        padding: const EdgeInsets.all(15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'AWC visit coverage',
                                    style: AppTypography.sectionTitle,
                                  ),
                                ),
                                Text(
                                  '${cov.totalAwcs} centres',
                                  style: AppTypography.captionBold,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Visited (SAM & MAM Screened) = at least one SAM/MAM entry appeared in that visit phase.',
                              style: AppTypography.caption,
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                _TransitionTile(
                                  value: '${cov.awcsVisitedV1}',
                                  label: 'V1 Visited (SAM & MAM Screened)',
                                  backgroundColor: AppColors.primaryContainer,
                                  textColor: AppColors.primary,
                                ),
                                const SizedBox(width: 8),
                                _TransitionTile(
                                  value: '${cov.awcsVisitedV2}',
                                  label: 'V2 Visited (SAM & MAM Screened)',
                                  backgroundColor: AppColors.primaryContainer,
                                  textColor: AppColors.primary,
                                ),
                                const SizedBox(width: 8),
                                _TransitionTile(
                                  value: '${cov.awcsPendingV2}',
                                  label: 'V2 pending',
                                  backgroundColor: AppColors.mamBg,
                                  textColor: AppColors.mamText,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${cov.awcsVisitedBoth} Visited (SAM & MAM Screened) in both V1 & V2 · ${cov.awcsNeverVisited} not yet visited (no SAM/MAM rows)',
                              style: AppTypography.caption,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      // Inferred Cohort Transition Summary (derived — never fake clinical NORMAL rows!)
                      NtMutedCard(
                        padding: const EdgeInsets.all(15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Visit-coverage cohort transitions',
                              style: AppTypography.sectionTitle,
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Derived from whether each AWC was Visited (SAM & MAM Screened) (since healthy children are not listed in Excel). No clinical NORMAL records are fabricated.',
                              style: AppTypography.caption,
                            ),
                            const SizedBox(height: 10),
                            _StatLine(
                              label: 'Repeated (in both V1 & V2)',
                              value: '${cov.repeatedTotal}',
                            ),
                            const Divider(height: 12),
                            _StatLine(
                              label: 'Inferred healthy · not in V2, AWC Visited (SAM & MAM Screened)',
                              value:
                                  '${cov.inferredHealthyTotal}  (SAM ${cov.inferredHealthyFromSam} · MAM ${cov.inferredHealthyFromMam})',
                              color: AppColors.primary,
                            ),
                            const Divider(height: 12),
                            _StatLine(
                              label: 'Pending (V1 child, AWC NOT visited in V2)',
                              value:
                                  '${cov.pendingUnvisitedTotal}  (SAM ${cov.pendingFromSam} · MAM ${cov.pendingFromMam})',
                              color: AppColors.mamText,
                            ),
                            const Divider(height: 12),
                            _StatLine(
                              label: 'New in V2 · V1 Visited (SAM & MAM Screened) — healthy/absent in V1',
                              value: '${cov.newInV2HealthyOrAbsentV1}',
                            ),
                            const Divider(height: 12),
                            _StatLine(
                              label: 'New in V2 (AWC NOT visited in V1)',
                              value: '${cov.newInV2AwcUnvisitedV1}',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Current distribution card (exact Figma proportions)
                      NtMutedCard(
                        padding: const EdgeInsets.all(15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Current distribution',
                                    style: AppTypography.sectionTitle,
                                  ),
                                ),
                                Text(
                                  '${snap.uniqueChildren} unique children',
                                  style: AppTypography.captionBold,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Unit: UNIQUE CHILDREN · ${snap.totalActiveScreenings} active screening records',
                              style: AppTypography.caption,
                            ),
                            const SizedBox(height: 12),
                            _DistributionBar(
                              sam: dist.sam,
                              mam: dist.mam,
                              normal: dist.normal,
                              notAssessed: dist.notAssessed,
                            ),
                            const SizedBox(height: 14),
                            const _DistHeaderRow(),
                            const SizedBox(height: 8),
                            _DistRow(
                              label: 'SAM',
                              labelColor: AppColors.samText,
                              v1: '${snap.visit1.sam}',
                              v2: '${snap.visit2.sam}',
                            ),
                            const SizedBox(height: 7),
                            _DistRow(
                              label: 'MAM',
                              labelColor: AppColors.mamText,
                              v1: '${snap.visit1.mam}',
                              v2: '${snap.visit2.mam}',
                            ),
                            const SizedBox(height: 7),
                            _DistRow(
                              label: 'Normal',
                              labelColor: AppColors.primary,
                              v1: '${snap.visit1.normal}',
                              v2: '${snap.visit2.normal}',
                            ),
                            const SizedBox(height: 7),
                            _DistRow(
                              label: 'Not assessed',
                              labelColor: AppColors.textSecondary,
                              v1: '${snap.visit1.notAssessed}',
                              v2: '${snap.visit2.notAssessed}',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Changes since previous visit',
                        style: AppTypography.sectionTitle,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _TransitionTile(
                            value: '${matrix.improved}',
                            label: 'Improved',
                            backgroundColor: AppColors.primaryContainer,
                            textColor: AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          _TransitionTile(
                            value: '${matrix.deteriorated}',
                            label: 'Deteriorated',
                            backgroundColor: AppColors.samBg,
                            textColor: AppColors.samText,
                          ),
                          const SizedBox(width: 8),
                          _TransitionTile(
                            value: '${matrix.unchanged}',
                            label: 'Unchanged',
                            backgroundColor: AppColors.surfaceMuted,
                            textColor: AppColors.textSecondary,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${matrix.comparableTotal} comparable transitions · ${matrix.nonComparable} non-comparable (first visit or not assessed) · Unit: SCREENING RECORDS',
                        style: AppTypography.captionMedium,
                      ),
                      const SizedBox(height: 14),
                      _TransitionMatrixCard(counts: matrix.countsByCode),
                      const SizedBox(height: 18),
                      _StudentTransitionListSection(
                        childRows: snap.coverage.childRows,
                        selectedFilter: _studentFilter,
                        showAll: _showAllStudents,
                        onSelectFilter: (next) => setState(() {
                          _studentFilter = next;
                          _showAllStudents = false;
                        }),
                        onToggleShowAll: () => setState(
                          () => _showAllStudents = !_showAllStudents,
                        ),
                      ),
                      if (snap.coverage.monthly.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        const Text(
                          'Monthly visit & transition tracking',
                          style: AppTypography.sectionTitle,
                        ),
                        const SizedBox(height: 8),
                        NtCard(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: [
                              for (var i = 0;
                                  i < snap.coverage.monthly.length;
                                  i++) ...[
                                () {
                                  final m = snap.coverage.monthly[i];
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${m.monthLabel} · ${m.visitType}',
                                              style: AppTypography.bodyBold,
                                            ),
                                          ),
                                          Text(
                                            '${m.awcsVisitedCount} AWCs · ${m.screeningRecordsCount} rec',
                                            style: AppTypography.captionBold,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'SAM ${m.samCount} · MAM ${m.mamCount} · '
                                        'Imp ${m.improvedCount} · Det ${m.deterioratedCount} · Unch ${m.unchangedCount}'
                                        '${m.newInV2Count > 0 ? " · New V2: ${m.newInV2Count}" : ""}',
                                        style: AppTypography.caption,
                                      ),
                                      Text(
                                        'Avg Wt ${m.avgWeightKg?.toStringAsFixed(1) ?? "—"} kg · '
                                        'Ht ${m.avgHeightCm?.toStringAsFixed(1) ?? "—"} cm · '
                                        'MUAC ${m.avgMuacCm?.toStringAsFixed(1) ?? "—"} cm',
                                        style: AppTypography.caption,
                                      ),
                                    ],
                                  );
                                }(),
                                if (i != snap.coverage.monthly.length - 1)
                                  const Divider(height: 14),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          Text(
                            '${filter.groupBy}-wise summary',
                            style: AppTypography.sectionTitle,
                          ),
                          Wrap(
                            spacing: 4,
                            children: [
                              for (final g in ['AWC', 'SUBCENTER', 'PHC', 'BLOCK'])
                                ChoiceChip(
                                  label: Text(
                                    g,
                                    style: AppTypography.badge.copyWith(
                                      color: filter.groupBy == g
                                          ? Colors.white
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                  selected: filter.groupBy == g,
                                  selectedColor: AppColors.primary,
                                  backgroundColor: AppColors.surfaceMuted,
                                  onSelected: (_) => ref
                                      .read(liveReportFilterProvider.notifier)
                                      .update(filter.copyWith(groupBy: g)),
                                ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (snap.groups.isEmpty)
                        const NtEmptyState(
                          title: 'No records in this scope',
                          message:
                              'Register children or import a workbook to populate centre reports.',
                        )
                      else
                        NtCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          child: Column(
                            children: [
                              for (int i = 0; i < snap.groups.length; i++) ...[
                                InkWell(
                                  onTap: snap.groups[i].isAwc
                                      ? () {
                                          ref
                                              .read(liveReportFilterProvider
                                                  .notifier)
                                              .update(
                                                filter.copyWith(
                                                  awcId: snap.groups[i].groupId,
                                                ),
                                              );
                                          context.push('/reports/centre');
                                        }
                                      : null,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                snap.groups[i].label,
                                                style: AppTypography.cardTitle,
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                '${snap.groups[i].sam} SAM · ${snap.groups[i].mam} MAM · ${snap.groups[i].normal} normal · ${snap.groups[i].notAssessed} not assessed',
                                                style: AppTypography.caption,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (i != snap.groups.length - 1) const Divider(),
                              ],
                            ],
                          ),
                        ),
                      const SizedBox(height: 16),
                      NtPrimaryButton(
                        label: 'Export transitions with names (.xlsx)',
                        onPressed: () async {
                          final exportedName = await ref
                              .read(reportsQueryServiceProvider)
                              .exportTransitionsWithNamesXlsx(
                                snap.coverage.childRows,
                              );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Exported $exportedName (SAM→MAM, MAM→SAM, etc. with names; audited).',
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      NtSecondaryButton(
                        label: 'Export Excel (.xlsx · No PII)',
                        onPressed: () async {
                          final exportedName = await ref
                              .read(reportsQueryServiceProvider)
                              .exportReportXlsx(snap);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Exported $exportedName (5 sheets, no child PII; audited).',
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      NtSecondaryButton(
                        label: 'Export aggregate CSV',
                        onPressed: () async {
                          final exportedName = await ref
                              .read(reportsQueryServiceProvider)
                              .exportAggregateCsvToTemp(snap);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Exported $exportedName (no child PII; audited).',
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _StatLine extends StatelessWidget {
  const _StatLine({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: AppTypography.caption.copyWith(
              color: color ?? AppColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: AppTypography.captionBold.copyWith(
            color: color ?? AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _StudentTransitionListSection extends StatelessWidget {
  const _StudentTransitionListSection({
    required this.childRows,
    required this.selectedFilter,
    required this.showAll,
    required this.onSelectFilter,
    required this.onToggleShowAll,
  });

  final List<ChildCohortRow> childRows;
  final String selectedFilter;
  final bool showAll;
  final ValueChanged<String> onSelectFilter;
  final VoidCallback onToggleShowAll;

  bool _isChanged(ChildCohortRow r) =>
      r.cohortStatus == ChildCohortStatus.repeated &&
      r.v1Classification != null &&
      r.v2Classification != null &&
      r.v1Classification != r.v2Classification;

  ({Color bg, Color fg}) _badgeColors(ChildCohortRow r) {
    final code = r.inferredTransitionCode;
    if (code == 'SAM_TO_MAM' ||
        code == 'SAM_TO_NORMAL' ||
        code == 'MAM_TO_NORMAL' ||
        r.cohortStatus == ChildCohortStatus.inferredHealthy) {
      return (bg: AppColors.normalBg, fg: AppColors.normalText);
    }
    if (code == 'MAM_TO_SAM' ||
        code == 'NORMAL_TO_SAM' ||
        code == 'NORMAL_TO_MAM') {
      return (bg: AppColors.samBg, fg: AppColors.samText);
    }
    if (r.cohortStatus == ChildCohortStatus.pendingUnvisitedAwc) {
      return (bg: AppColors.mamBg, fg: AppColors.mamText);
    }
    return (bg: AppColors.primaryContainer, fg: AppColors.primary);
  }

  @override
  Widget build(BuildContext context) {
    final exactCodes = <String>{
      for (final r in childRows)
        if (r.cohortStatus == ChildCohortStatus.repeated)
          r.inferredTransitionCode,
    }.toList()
      ..sort();

    final v1SamCount = childRows
        .where((r) => r.v1Classification == NutritionalClassification.sam)
        .length;
    final v1MamCount = childRows
        .where((r) => r.v1Classification == NutritionalClassification.mam)
        .length;
    final v2SamCount = childRows
        .where((r) => r.v2Classification == NutritionalClassification.sam)
        .length;
    final v2MamCount = childRows
        .where((r) => r.v2Classification == NutritionalClassification.mam)
        .length;

    final filtered = childRows.where((r) {
      return switch (selectedFilter) {
        'V1_SAM' => r.v1Classification == NutritionalClassification.sam,
        'V1_MAM' => r.v1Classification == NutritionalClassification.mam,
        'V2_SAM' => r.v2Classification == NutritionalClassification.sam,
        'V2_MAM' => r.v2Classification == NutritionalClassification.mam,
        'REPEAT' => r.cohortStatus == ChildCohortStatus.repeated,
        'CHANGED' => _isChanged(r),
        'INFERRED_HEALTHY' =>
          r.cohortStatus == ChildCohortStatus.inferredHealthy,
        'PENDING' => r.cohortStatus == ChildCohortStatus.pendingUnvisitedAwc,
        'NEW_V2' => r.cohortStatus == ChildCohortStatus.newInV2V1Visited ||
            r.cohortStatus == ChildCohortStatus.newInV2V1NotVisited,
        'ALL' => true,
        _ => r.inferredTransitionCode == selectedFilter,
      };
    }).toList()
      ..sort((a, b) => a.displayName.compareTo(b.displayName));

    final displayed = (showAll || filtered.length <= 100)
        ? filtered
        : filtered.take(30).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Student transition list',
                style: AppTypography.sectionTitle,
              ),
            ),
            Text(
              '${filtered.length} students',
              style: AppTypography.captionBold,
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'In-app view only (exports stay zero-PII). Tap a student to open their profile.',
          style: AppTypography.caption,
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (key, label) in [
                ('V1_SAM', 'V1 SAM ($v1SamCount)'),
                ('V1_MAM', 'V1 MAM ($v1MamCount)'),
                ('V2_SAM', 'V2 SAM ($v2SamCount)'),
                ('V2_MAM', 'V2 MAM ($v2MamCount)'),
                ('REPEAT', 'Repeated'),
                ('CHANGED', 'Changed (V1→V2)'),
                ('INFERRED_HEALTHY', 'Follow-up'),
                ('PENDING', 'Pending'),
                ('NEW_V2', 'New in V2'),
                ('ALL', 'All'),
              ]) ...[
                NtFilterChip(
                  label: label,
                  selected: selectedFilter == key,
                  onTap: () => onSelectFilter(key),
                ),
                const SizedBox(width: 8),
              ],
              for (final code in exactCodes) ...[
                NtFilterChip(
                  label: code.replaceAll('_TO_', ' → '),
                  selected: selectedFilter == code,
                  onTap: () => onSelectFilter(code),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        if ((selectedFilter == 'V1_SAM' || selectedFilter == 'V1_MAM') &&
            filtered.isNotEmpty) ...[
          () {
            final counts = <String, int>{};
            for (final r in filtered) {
              final k = r.cohortStatus == ChildCohortStatus.inferredHealthy
                  ? '${r.v1Classification?.code ?? "V1"} → Follow-up'
                  : r.inferredTransitionLabel;
              counts[k] = (counts[k] ?? 0) + 1;
            }
            final sortedCounts = counts.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value));
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: NtTintCard(
                color: AppColors.primaryContainer,
                padding: const EdgeInsets.all(12),
                child: Text(
                  '${selectedFilter == 'V1_SAM' ? 'V1 SAM' : 'V1 MAM'} transitions (${filtered.length}): '
                  '${sortedCounts.map((e) => '${e.key}: ${e.value}').join(' · ')}',
                  style: AppTypography.captionBold,
                ),
              ),
            );
          }(),
        ],
        if (filtered.isEmpty)
          const NtEmptyState(
            title: 'No students in this group',
            message: 'Try another transition filter or broaden report filters.',
          )
        else
          NtCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < displayed.length; i++) ...[
                  () {
                    final r = displayed[i];
                    final colors = _badgeColors(r);
                    final v1Text = r.v1Classification == null
                        ? '—'
                        : '${r.v1Classification!.code} (${r.v1MonthLabel ?? "V1"})';
                    final v2Text = r.v2Classification == null
                        ? '—'
                        : '${r.v2Classification!.code} (${r.v2MonthLabel ?? "V2"})';
                    return InkWell(
                      onTap: () => context.push('/children/${r.childId}'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    r.displayName,
                                    style: AppTypography.bodyBold,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${r.permanentChildId} · ${r.awcName}',
                                    style: AppTypography.caption,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'V1: $v1Text  →  V2: $v2Text',
                                    style: AppTypography.caption,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: NtBadge(
                                label: r.cohortStatus ==
                                        ChildCohortStatus.inferredHealthy
                                    ? '${r.v1Classification?.code ?? "V1"} → Follow-up'
                                    : r.inferredTransitionLabel,
                                backgroundColor: colors.bg,
                                textColor: colors.fg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }(),
                  if (i != displayed.length - 1) const Divider(height: 1),
                ],
                if (filtered.length > 100) ...[
                  const Divider(height: 1),
                  Center(
                    child: TextButton(
                      onPressed: onToggleShowAll,
                      child: Text(
                        showAll
                            ? 'Show first 30'
                            : 'Show all ${filtered.length} students',
                        style: AppTypography.captionBold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _TransitionMatrixCard extends StatelessWidget {
  const _TransitionMatrixCard({required this.counts});

  final Map<String, int> counts;

  @override
  Widget build(BuildContext context) {
    Widget cell(String text, {bool bold = false, Color? color}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: (bold ? AppTypography.captionBold : AppTypography.caption)
                  .copyWith(color: color ?? AppColors.textPrimary),
            ),
          ),
        );

    Row matrixRow(String from) => Row(
          children: [
            SizedBox(
              width: 58,
              child: Text(from, style: AppTypography.captionBold),
            ),
            cell('${counts['${from}_TO_SAM'] ?? 0}'),
            cell('${counts['${from}_TO_MAM'] ?? 0}'),
            cell('${counts['${from}_TO_NORMAL'] ?? 0}'),
          ],
        );

    return NtCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('3×3 transition matrix', style: AppTypography.cardTitle),
          const SizedBox(height: 6),
          Row(
            children: [
              const SizedBox(
                width: 58,
                child: Text('From \\ To', style: AppTypography.caption),
              ),
              cell('SAM', bold: true, color: AppColors.samText),
              cell('MAM', bold: true, color: AppColors.mamText),
              cell('NORMAL', bold: true, color: AppColors.primary),
            ],
          ),
          const Divider(height: 10),
          matrixRow('SAM'),
          matrixRow('MAM'),
          matrixRow('NORMAL'),
        ],
      ),
    );
  }
}

class _DistributionBar extends StatelessWidget {
  const _DistributionBar({
    required this.sam,
    required this.mam,
    required this.normal,
    required this.notAssessed,
  });

  final int sam;
  final int mam;
  final int normal;
  final int notAssessed;

  @override
  Widget build(BuildContext context) {
    final total = sam + mam + normal + notAssessed;
    if (total == 0) {
      return Container(height: 8, color: AppColors.progressTrack);
    }
    return SizedBox(
      height: 8,
      child: Row(
        children: [
          if (sam > 0)
            Expanded(flex: sam, child: Container(color: AppColors.chartSam)),
          if (mam > 0)
            Expanded(flex: mam, child: Container(color: AppColors.chartMam)),
          if (normal > 0)
            Expanded(
              flex: normal,
              child: Container(color: AppColors.chartNormal),
            ),
          if (notAssessed > 0)
            Expanded(
              flex: notAssessed,
              child: Container(color: AppColors.chartNotAssessed),
            ),
        ],
      ),
    );
  }
}

class _DistHeaderRow extends StatelessWidget {
  const _DistHeaderRow();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(child: Text('Status', style: AppTypography.caption)),
        SizedBox(
          width: 56,
          child: Text(
            'Visit 1',
            textAlign: TextAlign.right,
            style: AppTypography.caption,
          ),
        ),
        SizedBox(
          width: 56,
          child: Text(
            'Visit 2',
            textAlign: TextAlign.right,
            style: AppTypography.caption,
          ),
        ),
      ],
    );
  }
}

class _DistRow extends StatelessWidget {
  const _DistRow({
    required this.label,
    required this.labelColor,
    required this.v1,
    required this.v2,
  });

  final String label;
  final Color labelColor;
  final String v1;
  final String v2;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: AppTypography.captionBold.copyWith(color: labelColor),
          ),
        ),
        SizedBox(
          width: 56,
          child: Text(
            v1,
            textAlign: TextAlign.right,
            style: AppTypography.bodyBold,
          ),
        ),
        SizedBox(
          width: 56,
          child: Text(
            v2,
            textAlign: TextAlign.right,
            style: AppTypography.bodyBold,
          ),
        ),
      ],
    );
  }
}

class _TransitionTile extends StatelessWidget {
  const _TransitionTile({
    required this.value,
    required this.label,
    required this.backgroundColor,
    required this.textColor,
  });

  final String value;
  final String label;
  final Color backgroundColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(AppRadii.button),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: AppTypography.tileValue.copyWith(color: textColor),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: AppTypography.badge.copyWith(color: textColor),
            ),
          ],
        ),
      ),
    );
  }
}

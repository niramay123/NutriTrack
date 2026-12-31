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
import '../reports/reports_service.dart';
import '../reports/visit_coverage_analytics.dart';

/// Cumulative analytics & export across ONLY the AWCs visited in Visit 2
/// (e.g., 55/140 or 70/140 dynamically), pulling their matching Visit 1 +
/// Visit 2 SAM & MAM student lists together in one view.
class VisitedAwcsSummaryScreen extends ConsumerStatefulWidget {
  const VisitedAwcsSummaryScreen({super.key});

  @override
  ConsumerState<VisitedAwcsSummaryScreen> createState() =>
      _VisitedAwcsSummaryScreenState();
}

class _VisitedAwcsSummaryScreenState
    extends ConsumerState<VisitedAwcsSummaryScreen> {
  String _query = '';
  String _filter = 'ALL'; // ALL | V1_SAM | V1_MAM | V2_SAM | V2_MAM | REPEAT | FOLLOW_UP | NEW_V2
  bool _showAll = false;

  String _transitionLabel(ChildCohortRow r) {
    if (r.cohortStatus == ChildCohortStatus.inferredHealthy) {
      final from = r.v1Classification?.code ?? 'V1';
      return '$from → Follow-up';
    }
    return r.inferredTransitionLabel;
  }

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
    if (code == 'SAM_TO_SAM' ||
        r.cohortStatus == ChildCohortStatus.pendingUnvisitedAwc) {
      return (bg: AppColors.mamBg, fg: AppColors.mamText);
    }
    return (bg: AppColors.primaryContainer, fg: AppColors.primary);
  }

  String _cohortBreakdownLine(String label, List<ChildCohortRow> rows) {
    final counts = <String, int>{};
    for (final r in rows) {
      final k = _transitionLabel(r);
      counts[k] = (counts[k] ?? 0) + 1;
    }
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final summary = entries.map((e) => '${e.key}: ${e.value}').join(' · ');
    return '$label (${rows.length}): $summary';
  }

  @override
  Widget build(BuildContext context) {
    final covAsync = ref.watch(dbAwcVisitCoverageProvider);
    final q = _query.trim().toLowerCase();

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Visited (SAM & MAM Screened) AWCs',
        onBack: () => context.pop(),
      ),
      body: covAsync.when(
        loading: () =>
            const NtLoadingState(message: 'Loading visited AWCs analytics…'),
        error: (_, _) => NtErrorState(
          title: 'Could not load summary',
          message: 'Unable to compute visited AWC cumulative counts.',
          onRetry: () => ref.read(registryRevisionProvider.notifier).bump(),
        ),
        data: (cov) {
          final v2Awcs = cov.awcStats.where((a) => a.v2Visited).toList();
          final v2AwcIds = {for (final a in v2Awcs) a.location.id};

          // Pull ALL children belonging to those V2-visited AWCs (both V1 & V2!).
          final scopedRows = cov.childRows
              .where((r) => v2AwcIds.contains(r.awcId))
              .toList()
            ..sort((a, b) => a.displayName.compareTo(b.displayName));

          final v1Sam = v2Awcs.fold<int>(0, (s, a) => s + a.v1Sam);
          final v1Mam = v2Awcs.fold<int>(0, (s, a) => s + a.v1Mam);
          final v2Sam = v2Awcs.fold<int>(0, (s, a) => s + a.v2Sam);
          final v2Mam = v2Awcs.fold<int>(0, (s, a) => s + a.v2Mam);
          final repeated =
              scopedRows.where((r) => r.cohortStatus == ChildCohortStatus.repeated).length;
          final followUp = scopedRows
              .where((r) => r.cohortStatus == ChildCohortStatus.inferredHealthy)
              .length;
          final newV2 = scopedRows
              .where((r) =>
                  r.cohortStatus == ChildCohortStatus.newInV2V1Visited ||
                  r.cohortStatus == ChildCohortStatus.newInV2V1NotVisited)
              .length;
          final samToMam = scopedRows
              .where((r) => r.inferredTransitionCode == 'SAM_TO_MAM')
              .length;
          final mamToSam = scopedRows
              .where((r) => r.inferredTransitionCode == 'MAM_TO_SAM')
              .length;
          final samToSam = scopedRows
              .where((r) => r.inferredTransitionCode == 'SAM_TO_SAM')
              .length;
          final mamToMam = scopedRows
              .where((r) => r.inferredTransitionCode == 'MAM_TO_MAM')
              .length;

          final filtered = scopedRows.where((r) {
            if (q.isNotEmpty) {
              final hit = r.displayName.toLowerCase().contains(q) ||
                  r.permanentChildId.toLowerCase().contains(q) ||
                  r.awcName.toLowerCase().contains(q);
              if (!hit) return false;
            }
            return switch (_filter) {
              'V1_SAM' => r.v1Classification == NutritionalClassification.sam,
              'V1_MAM' => r.v1Classification == NutritionalClassification.mam,
              'V2_SAM' => r.v2Classification == NutritionalClassification.sam,
              'V2_MAM' => r.v2Classification == NutritionalClassification.mam,
              'FOLLOW_UP' =>
                r.cohortStatus == ChildCohortStatus.inferredHealthy,
              'REPEAT' => r.cohortStatus == ChildCohortStatus.repeated,
              'NEW_V2' => r.cohortStatus == ChildCohortStatus.newInV2V1Visited ||
                  r.cohortStatus == ChildCohortStatus.newInV2V1NotVisited,
              _ => true,
            };
          }).toList();

          final displayed = (_showAll || filtered.length <= 100)
              ? filtered
              : filtered.take(50).toList();

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenX,
              8,
              AppSpacing.screenX,
              24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NtEyebrow(
                  '${v2Awcs.length} OF ${cov.totals.totalAwcs} AWCS VISITED (SAM & MAM SCREENED) IN VISIT 2',
                ),
                const SizedBox(height: 6),
                const Text(
                  'Cumulative V1 + V2 data',
                  style: AppTypography.displayTitle,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Analytics and combined SAM & MAM lists strictly for the Anganwadi centres already Visited (SAM & MAM Screened) in Visit 2.',
                  style: AppTypography.body,
                ),
                const SizedBox(height: 14),
                NtTintCard(
                  color: AppColors.primaryContainer,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const NtEyebrow('VISIT 1 DATA · AWCS VISITED (SAM & MAM SCREENED)'),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _MiniKpi(
                            value: '$v1Sam',
                            label: 'V1 SAM',
                            selected: _filter == 'V1_SAM',
                            onTap: () => setState(() {
                              _filter = 'V1_SAM';
                              _showAll = false;
                            }),
                          ),
                          _MiniKpi(
                            value: '$v1Mam',
                            label: 'V1 MAM',
                            selected: _filter == 'V1_MAM',
                            onTap: () => setState(() {
                              _filter = 'V1_MAM';
                              _showAll = false;
                            }),
                          ),
                          _MiniKpi(
                            value: '${v1Sam + v1Mam}',
                            label: 'V1 total',
                          ),
                        ],
                      ),
                      const Divider(height: 18),
                      const NtEyebrow('VISIT 2 DATA · AWCS VISITED (SAM & MAM SCREENED)'),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _MiniKpi(
                            value: '$v2Sam',
                            label: 'V2 SAM',
                            selected: _filter == 'V2_SAM',
                            onTap: () => setState(() {
                              _filter = 'V2_SAM';
                              _showAll = false;
                            }),
                          ),
                          _MiniKpi(
                            value: '$v2Mam',
                            label: 'V2 MAM',
                            selected: _filter == 'V2_MAM',
                            onTap: () => setState(() {
                              _filter = 'V2_MAM';
                              _showAll = false;
                            }),
                          ),
                          _MiniKpi(
                            value: '${v2Sam + v2Mam}',
                            label: 'V2 total',
                          ),
                        ],
                      ),
                      const Divider(height: 18),
                      Text(
                        'Repeat: $repeated · Follow-up (not in V2): $followUp · New V2: $newV2\n'
                        'SAM→MAM: $samToMam · MAM→SAM: $mamToSam · SAM→SAM: $samToSam · MAM→MAM: $mamToMam',
                        style: AppTypography.captionBold,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                NtPrimaryButton(
                  label: 'Export Visited (SAM & MAM Screened) AWCs (.xlsx)',
                  onPressed: v2Awcs.isEmpty
                      ? null
                      : () async {
                          final name = await ref
                              .read(reportsQueryServiceProvider)
                              .exportVisitedAwcsXlsx(cov);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Exported $name (${v2Awcs.length} Visited (SAM & MAM Screened) AWCs; audited).',
                              ),
                            ),
                          );
                        },
                ),
                const SizedBox(height: 8),
                NtSecondaryButton(
                  label: 'Export transitions with names (.xlsx)',
                  onPressed: () async {
                    final name = await ref
                        .read(reportsQueryServiceProvider)
                        .exportTransitionsWithNamesXlsx(
                          cov.childRows
                              .where((r) => v2AwcIds.contains(r.awcId))
                              .toList(),
                        );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Exported $name (includes student names; audited).',
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
                NtSearchBar(
                  hintText: 'Search student name, ID or AWC',
                  onChanged: (v) => setState(() {
                    _query = v;
                    _showAll = false;
                  }),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (k, label) in [
                        ('ALL', 'All (${scopedRows.length})'),
                        ('V1_SAM', 'V1 SAM ($v1Sam)'),
                        ('V1_MAM', 'V1 MAM ($v1Mam)'),
                        ('V2_SAM', 'V2 SAM ($v2Sam)'),
                        ('V2_MAM', 'V2 MAM ($v2Mam)'),
                        ('REPEAT', 'Repeat ($repeated)'),
                        ('FOLLOW_UP', 'Follow-up ($followUp)'),
                        ('NEW_V2', 'New V2 ($newV2)'),
                      ]) ...[
                        NtFilterChip(
                          label: label,
                          selected: _filter == k,
                          onTap: () => setState(() {
                            _filter = k;
                            _showAll = false;
                          }),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                if ((_filter == 'V1_SAM' || _filter == 'V1_MAM') &&
                    filtered.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  NtTintCard(
                    color: AppColors.primaryContainer,
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      _cohortBreakdownLine(
                        _filter == 'V1_SAM'
                            ? 'V1 SAM transitions'
                            : 'V1 MAM transitions',
                        filtered,
                      ),
                      style: AppTypography.captionBold,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Showing ${filtered.length} students',
                  style: AppTypography.sectionTitle,
                ),
                const SizedBox(height: 8),
                if (filtered.isEmpty)
                  const NtEmptyState(
                    title: 'No matching students',
                    message: 'Try clearing search or picking another filter.',
                  )
                else
                  NtCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < displayed.length; i++) ...[
                          () {
                            final r = displayed[i];
                            final v1 = r.v1Classification == null
                                ? '—'
                                : '${r.v1Classification!.code} (${r.v1MonthLabel ?? "V1"})';
                            final v2 = r.v2Classification == null
                                ? '—'
                                : '${r.v2Classification!.code} (${r.v2MonthLabel ?? "V2"})';
                            final statusLabel = _transitionLabel(r);
                            final colors = _badgeColors(r);
                            return InkWell(
                              onTap: () =>
                                  context.push('/children/${r.childId}'),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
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
                                            'V1: $v1  →  V2: $v2',
                                            style: AppTypography.caption,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: NtBadge(
                                        label: statusLabel,
                                        backgroundColor: colors.bg,
                                        textColor: colors.fg,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }(),
                          if (i != displayed.length - 1)
                            const Divider(height: 1),
                        ],
                        if (filtered.length > 100) ...[
                          const Divider(height: 1),
                          Center(
                            child: TextButton(
                              onPressed: () =>
                                  setState(() => _showAll = !_showAll),
                              child: Text(
                                _showAll
                                    ? 'Show first 50'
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
            ),
          );
        },
      ),
    );
  }
}

class _MiniKpi extends StatelessWidget {
  const _MiniKpi({
    required this.value,
    required this.label,
    this.selected = false,
    this.onTap,
  });

  final String value;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: selected ? Colors.white.withValues(alpha: 0.7) : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.input),
        border: selected
            ? Border.all(color: AppColors.primary, width: 1.2)
            : null,
      ),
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
    return Expanded(
      child: onTap == null
          ? content
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppRadii.input),
              child: content,
            ),
    );
  }
}

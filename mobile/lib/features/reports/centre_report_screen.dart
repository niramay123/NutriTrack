import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_inputs.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/state/app_providers.dart';
import 'reports_service.dart';

/// Figma frame `19 · Centre report` (node 2:1249) — live SQLite metrics,
/// all 6 follow-up outcomes separate from nutritional status, and CSV export.
class CentreReportScreen extends ConsumerWidget {
  const CentreReportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(liveReportFilterProvider);
    final awcs = ref.watch(dbAwcListProvider).value ?? const [];
    final awc = awcs.where((a) => a.id == filter.awcId).firstOrNull;
    final snapAsync = ref.watch(dbReportSnapshotProvider);

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Centre report',
        onBack: () => context.go('/reports'),
      ),
      body: snapAsync.when(
        loading: () =>
            const NtLoadingState(message: 'Loading centre metrics…'),
        error: (_, _) => NtErrorState(
          title: 'Could not load centre report',
          message: 'Unable to query local SQLite metrics.',
          onRetry: () => ref.read(registryRevisionProvider.notifier).bump(),
        ),
        data: (snap) {
          final dist = snap.selectedDistribution;
          final out = snap.outcomes;
          final matrix = snap.transitionMatrix;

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
                NtEyebrow('${awc?.code ?? "ALL AWCS"} · ${filter.screeningYear}'),
                const SizedBox(height: 6),
                Text(
                  awc?.name ?? 'All Anganwadi centres',
                  style: AppTypography.displayTitle,
                ),
                const SizedBox(height: 6),
                Text(
                  'Reconciled breakdown for ${filter.visitLabel} (Unit: UNIQUE CHILDREN).',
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
                        value: awc?.code ?? 'All',
                        onTap: () => context.push('/reports/filters'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                NtTintCard(
                  color: AppColors.primary,
                  padding: const EdgeInsets.all(15),
                  child: Row(
                    children: [
                      _MiniStat(
                        value: '${snap.uniqueChildren}',
                        label: 'Children',
                        color: Colors.white,
                      ),
                      _MiniStat(
                        value: '${dist.sam}',
                        label: 'SAM',
                        color: AppColors.heroSamText,
                      ),
                      _MiniStat(
                        value: '${dist.mam}',
                        label: 'MAM',
                        color: AppColors.heroMamText,
                      ),
                      _MiniStat(
                        value: '${dist.normal}',
                        label: 'Normal',
                        color: AppColors.heroNormalText,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                NtMutedCard(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Follow-up outcomes',
                        style: AppTypography.sectionTitle,
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Unit: FOLLOW-UP OUTCOMES (separate from nutrition status)',
                        style: AppTypography.caption,
                      ),
                      const SizedBox(height: 10),
                      _MetricLine('Completed', '${out.completed}'),
                      const Divider(height: 14),
                      _MetricLine('Pending', '${out.pending}'),
                      const Divider(height: 14),
                      _MetricLine('Not available', '${out.notAvailable}'),
                      const Divider(height: 14),
                      _MetricLine('Not found', '${out.notFound}'),
                      const Divider(height: 14),
                      _MetricLine('Transferred', '${out.transferred}'),
                      const Divider(height: 14),
                      _MetricLine('Not conducted', '${out.notConducted}'),
                      const Divider(height: 14),
                      _MetricLine(
                        'Not assessed (classification)',
                        '${dist.notAssessed}',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                NtCard(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Transition summary',
                        style: AppTypography.sectionTitle,
                      ),
                      const SizedBox(height: 6),
                      _MetricLine('Improved', '${matrix.improved}'),
                      _MetricLine('Deteriorated', '${matrix.deteriorated}'),
                      _MetricLine('Unchanged', '${matrix.unchanged}'),
                      _MetricLine('Non-comparable', '${matrix.nonComparable}'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                NtPrimaryButton(
                  label: 'Export centre Excel (.xlsx)',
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
                  label: 'Export centre CSV',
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
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.value,
    required this.label,
    required this.color,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: AppTypography.statValue.copyWith(color: color)),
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

class _MetricLine extends StatelessWidget {
  const _MetricLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: AppTypography.bodyMedium)),
        Text(value, style: AppTypography.bodyBold),
      ],
    );
  }
}

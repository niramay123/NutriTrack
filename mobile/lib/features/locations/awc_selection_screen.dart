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
import '../../core/widgets/nt_svg_icon.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/state/app_providers.dart';
import '../reports/reports_service.dart';

/// Figma frame `04 · AWC selection` (node 2:67) — canonical 140 AWCs with
/// visit-wise coverage (`V1 Visited` / `V2 Visited`), inferred healthy,
/// pending (V2 unvisited), and new-in-V2 cohort counts.
class AwcSelectionScreen extends ConsumerStatefulWidget {
  const AwcSelectionScreen({super.key});

  @override
  ConsumerState<AwcSelectionScreen> createState() => _AwcSelectionScreenState();
}

class _AwcSelectionScreenState extends ConsumerState<AwcSelectionScreen> {
  String _query = '';
  String _visitTab = 'ALL'; // ALL | V2_VISITED | PENDING_V2 | BOTH | V1_VISITED | NOT_VISITED

  Future<void> _addCentreDialog() async {
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'Add Anganwadi centre',
          style: AppTypography.sectionTitle,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NtLabeledField(
              label: 'Centre name',
              child:
                  NtTextField(controller: nameCtrl, hintText: 'e.g. Dhanpur No. 3'),
            ),
            const SizedBox(height: 10),
            NtLabeledField(
              label: 'Code (optional)',
              child: NtTextField(controller: codeCtrl, hintText: 'e.g. AWC-141'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              final n = nameCtrl.text.trim();
              if (n.isEmpty) return;
              final loc = await ref
                  .read(localChildrenRepositoryProvider)
                  .ensureAwc(name: n, code: codeCtrl.text);
              ref.read(activeAwcIdProvider.notifier).select(loc.id);
              ref.read(registryRevisionProvider.notifier).bump();
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    codeCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final coverageAsync = ref.watch(dbAwcVisitCoverageProvider);
    final activeId = ref.watch(activeAwcProvider).value?.id;
    final q = _query.trim().toLowerCase();

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Choose a centre',
        onBack: () => context.pop(),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenX,
          8,
          AppSpacing.screenX,
          24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const NtEyebrow('FIELD WORKSPACE · VISIT COVERAGE'),
            const SizedBox(height: 6),
            const Text('Anganwadi centres', style: AppTypography.displayTitle),
            const SizedBox(height: 6),
            const Text(
              'A centre is marked Visited for Visit 1 or Visit 2 when at least one SAM/MAM entry appears in that cycle.',
              style: AppTypography.body,
            ),
            const SizedBox(height: 14),
            NtSearchBar(
              hintText: 'Find a centre by name or code',
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 12),
            coverageAsync.when(
              loading: () => const NtLoadingState(message: 'Loading centres…'),
              error: (_, _) => const NtErrorState(
                title: 'Could not load centres',
                message: 'Unable to query local Anganwadi centres.',
              ),
              data: (cov) {
                final t = cov.totals;
                final filtered = cov.awcStats.where((a) {
                  if (q.isNotEmpty) {
                    final matches = a.location.name.toLowerCase().contains(q) ||
                        (a.location.code?.toLowerCase().contains(q) ?? false);
                    if (!matches) return false;
                  }
                  return switch (_visitTab) {
                    'V2_VISITED' => a.v2Visited,
                    'PENDING_V2' => a.v1Visited && !a.v2Visited,
                    'BOTH' => a.bothVisited,
                    'V1_VISITED' => a.v1Visited,
                    'NOT_VISITED' => !a.v1Visited && !a.v2Visited,
                    _ => true,
                  };
                }).toList();

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NtTintCard(
                      color: AppColors.primaryContainer,
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _KpiCol(value: '${t.totalAwcs}', label: 'Total'),
                          _KpiCol(value: '${t.awcsVisitedV1}', label: 'V1 Visited\n(SAM & MAM Screened)'),
                          _KpiCol(value: '${t.awcsVisitedV2}', label: 'V2 Visited\n(SAM & MAM Screened)'),
                          _KpiCol(value: '${t.awcsPendingV2}', label: 'Pending V2'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    NtSecondaryButton(
                      label:
                          'Visited AWCs summary & export (${t.awcsVisitedV2} / ${t.totalAwcs})',
                      onPressed: () =>
                          context.push('/follow-ups/visited-summary'),
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final (key, label) in [
                            ('ALL', 'All (${t.totalAwcs})'),
                            ('V2_VISITED', 'V2 visited (${t.awcsVisitedV2})'),
                            ('PENDING_V2', 'Pending V2 (${t.awcsPendingV2})'),
                            ('BOTH', 'Both visits (${t.awcsVisitedBoth})'),
                            ('V1_VISITED', 'V1 visited (${t.awcsVisitedV1})'),
                            ('NOT_VISITED', 'Unvisited (${t.awcsNeverVisited})'),
                          ]) ...[
                            NtFilterChip(
                              label: label,
                              selected: _visitTab == key,
                              onTap: () => setState(() => _visitTab = key),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Showing ${filtered.length} centres',
                      style: AppTypography.sectionTitle,
                    ),
                    const SizedBox(height: 10),
                    if (filtered.isEmpty)
                      const NtEmptyState(
                        title: 'No matching centres',
                        message: 'Clear search or try a different visit filter.',
                      )
                    else
                      for (final a in filtered) ...[
                        NtCard(
                          borderColor: a.location.id == activeId
                              ? AppColors.primary
                              : AppColors.border,
                          padding: const EdgeInsets.all(14),
                          onTap: () {
                            ref
                                .read(activeAwcIdProvider.notifier)
                                .select(a.location.id);
                            context.go('/follow-ups');
                          },
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const NtIconTile(
                                size: 40,
                                radius: AppRadii.iconTile,
                                child: NtSvgIcon(NtAssets.pin, size: 19),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      a.location.name,
                                      style: AppTypography.cardTitle,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      a.location.code ?? 'AWC',
                                      style: AppTypography.caption,
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        NtBadge(
                                          label: a.v1Visited
                                              ? 'V1 visited'
                                              : 'V1 not visited',
                                          backgroundColor: a.v1Visited
                                              ? AppColors.primaryContainer
                                              : AppColors.surfaceMuted,
                                          textColor: a.v1Visited
                                              ? AppColors.primary
                                              : AppColors.textSecondary,
                                        ),
                                        NtBadge(
                                          label: a.v2Visited
                                              ? 'V2 visited'
                                              : (a.v1Visited
                                                  ? 'V2 pending'
                                                  : 'V2 not visited'),
                                          backgroundColor: a.v2Visited
                                              ? AppColors.primaryContainer
                                              : (a.v1Visited
                                                  ? AppColors.mamBg
                                                  : AppColors.surfaceMuted),
                                          textColor: a.v2Visited
                                              ? AppColors.primary
                                              : (a.v1Visited
                                                  ? AppColors.mamText
                                                  : AppColors.textSecondary),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      (!a.v1Visited && !a.v2Visited)
                                          ? 'No SAM/MAM entries yet'
                                          : 'V1: ${a.v1Total} · V2: ${a.v2Total} · Repeat: ${a.repeatedCount}\n'
                                              'Follow-up: ${a.inferredHealthyCount} · Pending: ${a.pendingUnvisitedCount} · New V2: ${a.newInV2Total}',
                                      style: AppTypography.captionBold,
                                    ),
                                  ],
                                ),
                              ),
                              const NtSvgIcon(NtAssets.chevronRight, size: 17),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    NtOutlinedButton(
                      label: 'Add Anganwadi centre',
                      onPressed: _addCentreDialog,
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            const NtNoticeCard(
              eyebrow: 'HOW STATUSES WORK',
              message:
                  'Follow-up = V1 child not listed in V2 at an AWC visited in V2. Pending = V1 child whose AWC was not visited in V2. New V2 = appeared only in Visit 2.',
              tinted: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _KpiCol extends StatelessWidget {
  const _KpiCol({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: AppTypography.sectionTitle),
          const SizedBox(height: 2),
          Text(label, style: AppTypography.caption, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

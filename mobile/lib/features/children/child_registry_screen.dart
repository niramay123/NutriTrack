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
import '../../core/widgets/nt_svg_icon.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/domain/nutritrack_enums.dart';
import '../../shared/models/child_registry_models.dart';
import '../../shared/state/app_providers.dart';
import '../../shared/state/preview_providers.dart';
import 'widgets/child_card.dart';

/// Figma frame `05 · Child registry` (node 2:84) — backed by Drift/SQLite.
class ChildRegistryScreen extends ConsumerWidget {
  const ChildRegistryScreen({super.key});

  String _activeChip(ChildRegistryFilter f) {
    if (f.classification == NutritionalClassification.sam) return 'SAM';
    if (f.classification == NutritionalClassification.mam) return 'MAM';
    if (f.classification == NutritionalClassification.normal) return 'Normal';
    if (f.outcome == FollowUpAttendanceOutcome.pending) return 'Pending';
    return 'All';
  }

  void _selectChip(WidgetRef ref, String chip) {
    final curr = ref.read(childRegistryFilterProvider);
    final next = switch (chip) {
      'SAM' => curr.copyWith(
          classification: NutritionalClassification.sam,
          clearOutcome: true,
        ),
      'MAM' => curr.copyWith(
          classification: NutritionalClassification.mam,
          clearOutcome: true,
        ),
      'Normal' => curr.copyWith(
          classification: NutritionalClassification.normal,
          clearOutcome: true,
        ),
      'Pending' => curr.copyWith(
          clearClassification: true,
          outcome: FollowUpAttendanceOutcome.pending,
        ),
      _ => curr.copyWith(clearClassification: true, clearOutcome: true),
    };
    ref.read(childRegistryFilterProvider.notifier).update(next);
  }

  Future<void> _openFilterSheet(BuildContext context, WidgetRef ref) async {
    final awcs = await ref.read(dbAwcListProvider.future);
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _RegistryFilterSheet(awcs: awcs),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(childRegistryFilterProvider);
    final childrenAsync = ref.watch(dbChildSummariesProvider);
    final awcsAsync = ref.watch(dbAwcListProvider);
    final surfaceMode = ref.watch(previewSurfaceModeProvider);
    final chip = _activeChip(filter);
    final awcCount = awcsAsync.value?.length ?? 0;

    return Scaffold(
      body: Column(
        children: [
          NtTabHeaderBar(
            title: 'Children',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NtRoundIconButton(
                  icon: Icon(
                    Icons.tune_rounded,
                    size: 20,
                    color: filter.hasAdvancedFilters
                        ? AppColors.primary
                        : AppColors.textPrimary,
                  ),
                  backgroundColor: filter.hasAdvancedFilters
                      ? AppColors.primaryContainer
                      : AppColors.surfaceIconTile,
                  tooltip: 'More filters',
                  onTap: () => _openFilterSheet(context, ref),
                ),
                const SizedBox(width: 8),
                NtRoundIconButton(
                  icon: const NtSvgIcon(NtAssets.search, size: 20),
                  tooltip: 'Search children',
                  onTap: () => context.push('/children/search'),
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (surfaceMode) {
              PreviewSurfaceMode.loading => const NtLoadingState(
                  message: 'Loading registered children…',
                ),
              PreviewSurfaceMode.error => NtErrorState(
                  title: 'Could not load registry',
                  message: 'Try again to reload local child records.',
                  onRetry: () => ref
                      .read(previewSurfaceModeProvider.notifier)
                      .setMode(PreviewSurfaceMode.normal),
                ),
              PreviewSurfaceMode.empty => NtEmptyState(
                  title: 'No children registered',
                  message: 'Add your first child to start tracking visits.',
                  actionLabel: 'Register New Child',
                  onAction: () => context.push('/children/register'),
                ),
              PreviewSurfaceMode.normal => childrenAsync.when(
                  loading: () => const NtLoadingState(
                    message: 'Loading registered children…',
                  ),
                  error: (_, _) => NtErrorState(
                    title: 'Could not load registry',
                    message: 'Unable to read local SQLite child records.',
                    onRetry: () =>
                        ref.read(registryRevisionProvider.notifier).bump(),
                  ),
                  data: (children) => Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.screenX,
                            6,
                            AppSpacing.screenX,
                            16,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const NtEyebrow('CHILD REGISTRY'),
                              const SizedBox(height: 6),
                              const Text(
                                'Registered children',
                                style: AppTypography.displayTitle,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${children.length} ${children.length == 1 ? "child" : "children"} across $awcCount ${awcCount == 1 ? "centre" : "centres"}',
                                style: AppTypography.body,
                              ),
                              const SizedBox(height: 14),
                              NtSearchBar(
                                hintText: 'Search name, Child ID, alias or AWC',
                                readOnly: true,
                                onTap: () => context.push('/children/search'),
                              ),
                              const SizedBox(height: 12),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    for (final label in [
                                      'All',
                                      'SAM',
                                      'MAM',
                                      'Normal',
                                      'Pending',
                                    ]) ...[
                                      NtFilterChip(
                                        label: label,
                                        selected: chip == label,
                                        onTap: () => _selectChip(ref, label),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'All children',
                                      style: AppTypography.sectionTitle,
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => ref
                                        .read(childRegistryFilterProvider
                                            .notifier)
                                        .update(
                                          filter.copyWith(
                                            sortAscending:
                                                !filter.sortAscending,
                                          ),
                                        ),
                                    child: Text(
                                      filter.sortAscending
                                          ? 'Sort by name'
                                          : 'Sort Z–A',
                                      style: AppTypography.captionBold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              if (children.isEmpty)
                                NtEmptyState(
                                  title: filter.hasAdvancedFilters ||
                                          chip != 'All'
                                      ? 'No matching children'
                                      : 'No children registered yet',
                                  message: filter.hasAdvancedFilters ||
                                          chip != 'All'
                                      ? 'Adjust or clear filters to view records.'
                                      : 'Register a child to create a permanent ID offline.',
                                  actionLabel: filter.hasAdvancedFilters ||
                                          chip != 'All'
                                      ? 'Clear filters'
                                      : 'Register New Child',
                                  onAction: () {
                                    if (filter.hasAdvancedFilters ||
                                        chip != 'All') {
                                      ref
                                          .read(childRegistryFilterProvider
                                              .notifier)
                                          .reset();
                                    } else {
                                      context.push('/children/register');
                                    }
                                  },
                                )
                              else
                                ...children.map(
                                  (child) => Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: NtDbChildCard(
                                      child: child,
                                      onTap: () => context
                                          .push('/children/${child.id}'),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenX,
                          8,
                          AppSpacing.screenX,
                          12,
                        ),
                        child: NtSecondaryButton(
                          label: 'Register New Child',
                          onPressed: () => context.push('/children/register'),
                        ),
                      ),
                    ],
                  ),
                ),
            },
          ),
        ],
      ),
    );
  }
}

class _RegistryFilterSheet extends ConsumerWidget {
  const _RegistryFilterSheet({required this.awcs});

  final List<dynamic> awcs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(childRegistryFilterProvider);
    final notifier = ref.read(childRegistryFilterProvider.notifier);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Filter children', style: AppTypography.appBarTitle),
              const SizedBox(height: 14),
              const Text('Gender', style: AppTypography.label),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  NtFilterChip(
                    label: 'Any',
                    selected: filter.gender == null,
                    onTap: () =>
                        notifier.update(filter.copyWith(clearGender: true)),
                  ),
                  NtFilterChip(
                    label: 'Male',
                    selected: filter.gender == Gender.male,
                    onTap: () =>
                        notifier.update(filter.copyWith(gender: Gender.male)),
                  ),
                  NtFilterChip(
                    label: 'Female',
                    selected: filter.gender == Gender.female,
                    onTap: () =>
                        notifier.update(filter.copyWith(gender: Gender.female)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text('Transition since previous visit',
                  style: AppTypography.label),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  NtFilterChip(
                    label: 'Any',
                    selected: filter.transitionCategory == null,
                    onTap: () => notifier.update(
                      filter.copyWith(clearTransitionCategory: true),
                    ),
                  ),
                  for (final tc in StatusTransitionCategory.values)
                    NtFilterChip(
                      label: tc.code.replaceAll('_', ' '),
                      selected: filter.transitionCategory == tc,
                      onTap: () => notifier.update(
                        filter.copyWith(transitionCategory: tc),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const Text('Follow-up outcome', style: AppTypography.label),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  NtFilterChip(
                    label: 'Any',
                    selected: filter.outcome == null,
                    onTap: () =>
                        notifier.update(filter.copyWith(clearOutcome: true)),
                  ),
                  for (final o in FollowUpAttendanceOutcome.values)
                    NtFilterChip(
                      label: o.name,
                      selected: filter.outcome == o,
                      onTap: () => notifier.update(filter.copyWith(outcome: o)),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              if (awcs.isNotEmpty) ...[
                const Text('Anganwadi centre', style: AppTypography.label),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    NtFilterChip(
                      label: 'All AWCs',
                      selected: filter.awcId == null,
                      onTap: () =>
                          notifier.update(filter.copyWith(clearAwc: true)),
                    ),
                    for (final a in awcs)
                      NtFilterChip(
                        label: a.name as String,
                        selected: filter.awcId == a.id,
                        onTap: () =>
                            notifier.update(filter.copyWith(awcId: a.id as String)),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Referred only', style: AppTypography.bodyBold),
                value: filter.onlyReferred,
                onChanged: (v) =>
                    notifier.update(filter.copyWith(onlyReferred: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Include archived children',
                  style: AppTypography.bodyBold,
                ),
                value: filter.includeArchived,
                onChanged: (v) =>
                    notifier.update(filter.copyWith(includeArchived: v)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NtOutlinedButton(
                      label: 'Reset',
                      onPressed: () {
                        notifier.reset();
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NtPrimaryButton(
                      label: 'Apply',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

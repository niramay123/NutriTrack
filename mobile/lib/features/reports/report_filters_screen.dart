import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_inputs.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/state/app_providers.dart';
import 'reports_service.dart';
import 'visit_coverage_analytics.dart';

/// Figma frame `18 · Report filters` (node 2:1194) — full combinable report
/// filters: Year, Visit, Month, 140-AWC dropdown, Group by, AWC visit status,
/// Cohort / inferred status, Classification, Gender, and Transition category.
class ReportFiltersScreen extends ConsumerStatefulWidget {
  const ReportFiltersScreen({super.key});

  @override
  ConsumerState<ReportFiltersScreen> createState() =>
      _ReportFiltersScreenState();
}

class _ReportFiltersScreenState extends ConsumerState<ReportFiltersScreen> {
  late LiveReportFilter _draft;

  @override
  void initState() {
    super.initState();
    _draft = ref.read(liveReportFilterProvider);
  }

  @override
  Widget build(BuildContext context) {
    final awcs = ref.watch(dbAwcListProvider).value ?? const [];
    final months =
        ref.watch(dbReportSnapshotProvider).value?.availableMonths ?? const [];

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Report filters',
        onBack: () => context.pop(),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenX,
                8,
                AppSpacing.screenX,
                24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Choose a reporting scope',
                    style: AppTypography.displayTitle,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Combine year, visit, month, Anganwadi centre, visit coverage, cohort, classification, gender, and transition filters.',
                    style: AppTypography.body,
                  ),
                  const SizedBox(height: 18),
                  const Text('Screening year', style: AppTypography.label),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (v, label) in [
                        ('2026-27', '2026-27'),
                        ('ALL', 'All years'),
                      ])
                        NtFilterChip(
                          label: label,
                          selected: _draft.screeningYear == v,
                          onTap: () => setState(
                            () => _draft = _draft.copyWith(screeningYear: v),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text('Visit cycle', style: AppTypography.label),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (v, label) in [
                        ('ALL', 'All visits'),
                        ('VISIT_1', 'Visit 1 · Apr–Sep'),
                        ('VISIT_2', 'Visit 2 · Oct–Mar'),
                      ])
                        NtFilterChip(
                          label: label,
                          selected: _draft.visit == v,
                          onTap: () =>
                              setState(() => _draft = _draft.copyWith(visit: v)),
                        ),
                    ],
                  ),
                  if (months.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Text('Month', style: AppTypography.label),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        NtFilterChip(
                          label: 'All months',
                          selected: _draft.monthKey == null,
                          onTap: () => setState(
                            () => _draft = _draft.copyWith(clearMonth: true),
                          ),
                        ),
                        for (final mo in months)
                          NtFilterChip(
                            label: mo.label,
                            selected: _draft.monthKey == mo.key,
                            onTap: () => setState(
                              () => _draft = _draft.copyWith(monthKey: mo.key),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text('Anganwadi centre', style: AppTypography.label),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    initialValue: awcs.any((a) => a.id == _draft.awcId)
                        ? _draft.awcId
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: AppColors.surfaceMuted,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadii.input),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                    ),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text('All Anganwadi centres (${awcs.length})'),
                      ),
                      for (final a in awcs)
                        DropdownMenuItem<String?>(
                          value: a.id,
                          child: Text(
                            '${a.name}${a.code != null ? " (${a.code})" : ""}',
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(
                      () => _draft = v == null
                          ? _draft.copyWith(clearAwc: true)
                          : _draft.copyWith(awcId: v),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text('AWC visit status', style: AppTypography.label),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (v, label) in [
                        ('ALL', 'All centres'),
                        ('V1_VISITED', 'V1 Visited (SAM & MAM Screened)'),
                        ('V2_VISITED', 'V2 Visited (SAM & MAM Screened)'),
                        ('BOTH_VISITED', 'Both V1 & V2'),
                        ('PENDING_V2', 'V2 pending'),
                        ('NEVER_VISITED', 'Not visited'),
                      ])
                        NtFilterChip(
                          label: label,
                          selected: _draft.awcVisitFilter == v,
                          onTap: () => setState(
                            () => _draft = _draft.copyWith(awcVisitFilter: v),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Cohort / inferred status',
                    style: AppTypography.label,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      NtFilterChip(
                        label: 'All cohorts',
                        selected: _draft.cohortFilter == null,
                        onTap: () => setState(
                          () => _draft = _draft.copyWith(clearCohort: true),
                        ),
                      ),
                      for (final st in ChildCohortStatus.values
                          .where((e) => e != ChildCohortStatus.other))
                        NtFilterChip(
                          label: st.label,
                          selected: _draft.cohortFilter == st.code,
                          onTap: () => setState(
                            () => _draft = _draft.copyWith(cohortFilter: st.code),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text('Classification', style: AppTypography.label),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (v, label) in [
                        (null, 'All'),
                        ('SAM', 'SAM'),
                        ('MAM', 'MAM'),
                        ('NORMAL', 'Normal'),
                        ('NOT_ASSESSED', 'Not assessed'),
                      ])
                        NtFilterChip(
                          label: label,
                          selected: _draft.classificationFilter == v,
                          onTap: () => setState(
                            () => _draft = v == null
                                ? _draft.copyWith(clearClassification: true)
                                : _draft.copyWith(classificationFilter: v),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text('Gender', style: AppTypography.label),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (v, label) in [
                        (null, 'All'),
                        ('MALE', 'Male'),
                        ('FEMALE', 'Female'),
                      ])
                        NtFilterChip(
                          label: label,
                          selected: _draft.genderFilter == v,
                          onTap: () => setState(
                            () => _draft = v == null
                                ? _draft.copyWith(clearGender: true)
                                : _draft.copyWith(genderFilter: v),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text('Transition', style: AppTypography.label),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (v, label) in [
                        (null, 'All'),
                        ('IMPROVED', 'Improved'),
                        ('DETERIORATED', 'Deteriorated'),
                        ('UNCHANGED', 'Unchanged'),
                        ('INFERRED_HEALTHY', 'Inferred healthy'),
                        ('NON_COMPARABLE', 'Non-comparable'),
                      ])
                        NtFilterChip(
                          label: label,
                          selected: _draft.transitionCategoryFilter == v,
                          onTap: () => setState(
                            () => _draft = v == null
                                ? _draft.copyWith(clearTransition: true)
                                : _draft.copyWith(transitionCategoryFilter: v),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text('Group summary by', style: AppTypography.label),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final g in ['AWC', 'SUBCENTER', 'PHC', 'BLOCK'])
                        NtFilterChip(
                          label: g,
                          selected: _draft.groupBy == g,
                          onTap: () =>
                              setState(() => _draft = _draft.copyWith(groupBy: g)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          NtBottomActionBar(
            child: Column(
              children: [
                NtPrimaryButton(
                  label: 'Apply filters',
                  onPressed: () {
                    ref.read(liveReportFilterProvider.notifier).update(_draft);
                    context.go('/reports');
                  },
                ),
                const SizedBox(height: 8),
                NtSecondaryButton(
                  label: 'Reset all filters',
                  onPressed: () {
                    ref.read(liveReportFilterProvider.notifier).reset();
                    context.go('/reports');
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

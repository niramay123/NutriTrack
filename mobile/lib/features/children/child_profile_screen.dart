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
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/domain/nutritrack_enums.dart';
import '../../shared/models/child_registry_models.dart';
import '../../shared/state/app_providers.dart';
import '../../shared/state/preview_providers.dart';
import 'widgets/child_measurement_chart.dart';

/// Figma frame `07 · Child profile` (node 2:139) — backed by Drift/SQLite.
/// Shows full screening details & Edit action for EVERY visit (Visit 1 & Visit 2),
/// displays Absent/Migrated visit statuses directly in Screening History, and
/// omits treatment & guardian details per programme owner specification.
class ChildProfileScreen extends ConsumerWidget {
  const ChildProfileScreen({super.key, required this.childId});

  final String childId;

  String _formatOutcomeLabel(FollowUpAttendanceOutcome o) => switch (o) {
        FollowUpAttendanceOutcome.notAvailable => 'Absent / Not available',
        FollowUpAttendanceOutcome.transferred => 'Migrated / Transferred',
        _ => o.label,
      };

  Future<void> _showEditDialog(
    BuildContext context,
    WidgetRef ref,
    ChildProfileDetail profile,
  ) async {
    final nameCtrl = TextEditingController(text: profile.displayName);
    final reasonCtrl = TextEditingController();
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: const Text(
            'Edit basic details',
            style: AppTypography.sectionTitle,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NtLabeledField(
                  label: 'Display name',
                  child: NtTextField(controller: nameCtrl),
                ),
                const SizedBox(height: 10),
                NtLabeledField(
                  label: 'Reason for correction (required)',
                  helper: error,
                  child: NtTextField(
                    controller: reasonCtrl,
                    hintText: 'e.g. Fixed spelling typo',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty ||
                    reasonCtrl.text.trim().isEmpty) {
                  setState(() => error = 'Name and reason are required.');
                  return;
                }
                await ref
                    .read(localChildrenRepositoryProvider)
                    .updateBasicInfo(
                      childId: profile.id,
                      expectedVersion: profile.version,
                      displayName: nameCtrl.text,
                      reason: reasonCtrl.text,
                    );
                ref.read(registryRevisionProvider.notifier).bump();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    reasonCtrl.dispose();
  }

  Future<void> _showVisitStatusDialog(
    BuildContext context,
    WidgetRef ref,
    ChildProfileDetail profile,
  ) async {
    var cycleId = 'cyc-2026-27-v2';
    final notesCtrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              20 + MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Set visit status',
                  style: AppTypography.appBarTitle,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Absent/Migrated status appears inside Screening History (never changes nutrition status to Normal).',
                  style: AppTypography.caption,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    NtFilterChip(
                      label: 'Visit 1 · Apr–Sep',
                      selected: cycleId == 'cyc-2026-27-v1',
                      onTap: () => setSheetState(
                        () => cycleId = 'cyc-2026-27-v1',
                      ),
                    ),
                    const SizedBox(width: 8),
                    NtFilterChip(
                      label: 'Visit 2 · Oct–Mar',
                      selected: cycleId == 'cyc-2026-27-v2',
                      onTap: () => setSheetState(
                        () => cycleId = 'cyc-2026-27-v2',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                NtTextField(
                  controller: notesCtrl,
                  hintText: 'Optional note (e.g. family migrated to Gujarat)',
                ),
                const SizedBox(height: 10),
                for (final outcome in [
                  FollowUpAttendanceOutcome.notAvailable,
                  FollowUpAttendanceOutcome.transferred,
                  FollowUpAttendanceOutcome.notFound,
                  FollowUpAttendanceOutcome.notConducted,
                ])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      _formatOutcomeLabel(outcome),
                      style: AppTypography.bodyBold,
                    ),
                    onTap: () async {
                      await ref
                          .read(localScreeningRepositoryProvider)
                          .recordFollowUpOutcome(
                            childId: profile.id,
                            awcId: profile.currentAwcId,
                            cycleId: cycleId,
                            outcome: outcome,
                            notes: notesCtrl.text,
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
    notesCtrl.dispose();
  }

  Future<void> _showAddAliasDialog(
    BuildContext context,
    WidgetRef ref,
    ChildProfileDetail profile,
  ) async {
    final aliasCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Add name alias', style: AppTypography.sectionTitle),
        content: NtLabeledField(
          label: 'Alternate spelling',
          helper: 'Searching this spelling will also retrieve this child.',
          child: NtTextField(
            controller: aliasCtrl,
            hintText: 'e.g. Lacky Patil',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              final text = aliasCtrl.text.trim();
              if (text.isEmpty) return;
              await ref.read(localChildrenRepositoryProvider).addAlias(
                    childId: profile.id,
                    aliasName: text,
                    type: AliasType.manual,
                  );
              ref.read(registryRevisionProvider.notifier).bump();
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    aliasCtrl.dispose();
  }

  Future<void> _showTransferDialog(
    BuildContext context,
    WidgetRef ref,
    ChildProfileDetail profile,
  ) async {
    final awcs = await ref.read(dbAwcListProvider.future);
    final candidates =
        awcs.where((a) => a.id != profile.currentAwcId).toList();
    if (!context.mounted) return;
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add another AWC first to transfer this child.'),
        ),
      );
      return;
    }
    var selectedAwcId = candidates.first.id;
    final reasonCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: const Text('Transfer AWC', style: AppTypography.sectionTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Past screening records keep their original AWC snapshot and permanent Child ID stays unchanged.',
                style: AppTypography.caption,
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final a in candidates)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(a.name, style: AppTypography.bodyBold),
                          trailing: selectedAwcId == a.id
                              ? const Icon(
                                  Icons.check_rounded,
                                  color: AppColors.primary,
                                )
                              : null,
                          onTap: () => setState(() => selectedAwcId = a.id),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              NtLabeledField(
                label: 'Reason (optional)',
                child: NtTextField(
                  controller: reasonCtrl,
                  hintText: 'e.g. Family relocated',
                ),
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
                await ref
                    .read(localChildrenRepositoryProvider)
                    .transferChildAwc(
                      childId: profile.id,
                      toAwcId: selectedAwcId,
                      effectiveDate: DateTime.now().toUtc(),
                      reason: reasonCtrl.text,
                    );
                ref.read(registryRevisionProvider.notifier).bump();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Transfer'),
            ),
          ],
        ),
      ),
    );
    reasonCtrl.dispose();
  }

  Future<void> _showArchiveDialog(
    BuildContext context,
    WidgetRef ref,
    ChildProfileDetail profile,
  ) async {
    final reasonCtrl = TextEditingController();
    String? error;
    final archiving = !profile.isArchived;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(
            archiving ? 'Archive child?' : 'Restore child?',
            style: AppTypography.sectionTitle,
          ),
          content: NtLabeledField(
            label: 'Reason (required)',
            helper: error ??
                'All historical screening records remain permanently preserved.',
            child: NtTextField(
              controller: reasonCtrl,
              hintText: archiving ? 'e.g. Migrated out of block' : 'Returned',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () async {
                if (reasonCtrl.text.trim().isEmpty) {
                  setState(() => error = 'Please enter a reason.');
                  return;
                }
                await ref.read(localChildrenRepositoryProvider).setArchived(
                      childId: profile.id,
                      archived: archiving,
                      reason: reasonCtrl.text,
                    );
                ref.read(registryRevisionProvider.notifier).bump();
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: Text(archiving ? 'Archive' : 'Restore'),
            ),
          ],
        ),
      ),
    );
    reasonCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(dbChildProfileProvider(childId));

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Child profile',
        onBack: () => context.pop(),
        trailing: profileAsync.value == null
            ? null
            : PopupMenuButton<String>(
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: AppColors.textPrimary,
                ),
                onSelected: (value) {
                  final p = profileAsync.value!;
                  switch (value) {
                    case 'edit':
                      _showEditDialog(context, ref, p);
                    case 'alias':
                      _showAddAliasDialog(context, ref, p);
                    case 'transfer':
                      _showTransferDialog(context, ref, p);
                    case 'status':
                      _showVisitStatusDialog(context, ref, p);
                    case 'archive':
                      _showArchiveDialog(context, ref, p);
                  }
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: Text('Edit basic details'),
                  ),
                  const PopupMenuItem(
                    value: 'status',
                    child: Text('Set visit status (Absent/Migrated)'),
                  ),
                  const PopupMenuItem(
                    value: 'alias',
                    child: Text('Add spelling alias'),
                  ),
                  const PopupMenuItem(
                    value: 'transfer',
                    child: Text('Transfer AWC'),
                  ),
                  PopupMenuItem(
                    value: 'archive',
                    child: Text(
                      profileAsync.value!.isArchived
                          ? 'Restore child'
                          : 'Archive child',
                    ),
                  ),
                ],
              ),
      ),
      body: profileAsync.when(
        loading: () => const NtLoadingState(message: 'Loading child profile…'),
        error: (_, _) => NtErrorState(
          title: 'Could not load profile',
          message: 'Unable to read this child from local storage.',
          onRetry: () => ref.read(registryRevisionProvider.notifier).bump(),
        ),
        data: (profile) {
          if (profile == null) {
            return NtEmptyState(
              title: 'Child not found',
              message: 'This child record is not available on this device.',
              actionLabel: 'Back to registry',
              onAction: () => context.go('/children'),
            );
          }

          final latest = profile.latestScreening;
          final currentStatus =
              latest?.classification ?? NutritionalClassification.notAssessed;
          final hasV1 = profile.screenings.any((s) => s.visitType == 'VISIT_1');
          final hasV2 = profile.screenings.any((s) => s.visitType == 'VISIT_2');
          final nonCompletedOutcomes = profile.visitOutcomes
              .where((o) =>
                  o.outcome != FollowUpAttendanceOutcome.pending &&
                  o.outcome != FollowUpAttendanceOutcome.completed)
              .toList();

          return Column(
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
                      // Mint identity card (Guardian removed per user request!)
                      NtTintCard(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      NtEyebrow(profile.permanentChildId),
                                      const SizedBox(height: 4),
                                      Text(
                                        profile.displayName,
                                        style:
                                            AppTypography.displayTitle.copyWith(
                                          fontSize: 25,
                                          height: 31 / 25,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                NtBadge.forClassification(currentStatus),
                              ],
                            ),
                            if (profile.isArchived) ...[
                              const SizedBox(height: 8),
                              NtBadge(
                                label:
                                    'Archived · ${profile.archiveReason ?? "Preserved"}',
                                backgroundColor: AppColors.surfaceMuted,
                                textColor: AppColors.textSecondary,
                              ),
                            ],
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                _InfoField(
                                  label: 'Date of birth',
                                  value: formatDisplayDate(profile.dob),
                                ),
                                _InfoField(
                                  label: 'Age',
                                  value: formatAgeLabel(
                                    profile.dob,
                                    asOf: latest?.screeningDate,
                                  ),
                                ),
                                _InfoField(
                                  label: 'Gender',
                                  value: switch (profile.gender) {
                                    Gender.male => 'Boy',
                                    Gender.female => 'Girl',
                                    Gender.other => 'Other',
                                    Gender.unknown => 'Unknown',
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _InfoField(
                              label: 'Anganwadi centre',
                              value: profile.currentAwcCode == null
                                  ? profile.locationBreadcrumb
                                  : '${profile.currentAwcCode} · ${profile.currentAwcName}',
                              wrappedInRow: false,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      ChildMeasurementChartCard(screenings: profile.screenings),
                      if (profile.aliases.length > 1) ...[
                        const SizedBox(height: 18),
                        const Text(
                          'Name aliases',
                          style: AppTypography.sectionTitle,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final a in profile.aliases)
                              NtBadge(
                                label: a,
                                backgroundColor: AppColors.surfaceMuted,
                                textColor: AppColors.textPrimary,
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Screening history (all visits)',
                              style: AppTypography.sectionTitle,
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                _showVisitStatusDialog(context, ref, profile),
                            child: const Text(
                              'Set status',
                              style: AppTypography.captionBold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Absent / Migrated / Not found statuses shown directly inside Screening History!
                      for (final o in nonCompletedOutcomes) ...[
                        NtCard(
                          color: AppColors.mamBg.withValues(alpha: 0.45),
                          borderColor: AppColors.mamText.withValues(alpha: 0.3),
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.event_busy_outlined,
                                size: 20,
                                color: AppColors.mamText,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${o.visitType} · ${_formatOutcomeLabel(o.outcome)}',
                                      style: AppTypography.bodyBold.copyWith(
                                        color: AppColors.mamText,
                                      ),
                                    ),
                                    Text(
                                      'Recorded ${formatDisplayDate(o.outcomeDate)}'
                                      '${(o.notes?.isNotEmpty ?? false) ? " · ${o.notes}" : ""}',
                                      style: AppTypography.caption,
                                    ),
                                  ],
                                ),
                              ),
                              TextButton(
                                onPressed: () => context.push(
                                  '/screening/${profile.id}?visit=${o.visitType}',
                                ),
                                child: const Text(
                                  'Screen',
                                  style: AppTypography.captionBold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (profile.screenings.isEmpty &&
                          nonCompletedOutcomes.isEmpty)
                        const Text(
                          'No screenings recorded yet for this child.',
                          style: AppTypography.body,
                        )
                      else
                        // Full details card for EVERY visit (Treatment omitted!)
                        ...profile.screenings.map(
                          (entry) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: NtCard(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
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
                                              formatDisplayDate(
                                                entry.screeningDate,
                                                monthOnlyLabel: entry
                                                            .screeningDatePrecision ==
                                                        'MONTH'
                                                    ? entry.screeningMonthLabel
                                                    : null,
                                              ),
                                              style: AppTypography.cardTitle,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${entry.visitType} · ${entry.screeningYear} · ${entry.awcName}',
                                              style: AppTypography.caption,
                                            ),
                                          ],
                                        ),
                                      ),
                                      NtBadge.forClassification(
                                        entry.classification,
                                      ),
                                      const SizedBox(width: 4),
                                      IconButton(
                                        tooltip: 'Edit screening',
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 18,
                                          color: AppColors.primary,
                                        ),
                                        onPressed: () => context.push(
                                          '/screening/${profile.id}?edit=${entry.id}',
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      _MeasureTile(
                                        label: 'Weight',
                                        value: entry.weightKg == null
                                            ? '—'
                                            : '${entry.weightKg} kg',
                                      ),
                                      _MeasureTile(
                                        label: 'Height',
                                        value: entry.heightCm == null
                                            ? '—'
                                            : '${entry.heightCm} cm',
                                      ),
                                      _MeasureTile(
                                        label: 'MUAC',
                                        value: entry.muacCm == null
                                            ? '—'
                                            : '${entry.muacCm} cm',
                                      ),
                                      _MeasureTile(
                                        label: 'SD score',
                                        value: entry.sdScoreRaw ?? '—',
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 4,
                                    children: [
                                      if (entry.headCircumferenceCm != null)
                                        Text(
                                          'Head circum.: ${entry.headCircumferenceCm} cm',
                                          style: AppTypography.caption,
                                        ),
                                      if (entry.oedemaCode != 'UNKNOWN')
                                        Text(
                                          'Oedema: ${entry.oedemaCode}',
                                          style: AppTypography.caption,
                                        ),
                                      if (entry.immunizationCode != 'UNKNOWN')
                                        Text(
                                          'Immunized: ${entry.immunizationCode}',
                                          style: AppTypography.caption,
                                        ),
                                      if (entry.defectsCode?.isNotEmpty ??
                                          false)
                                        Text(
                                          'Defects: ${entry.defectsCode}',
                                          style: AppTypography.caption,
                                        ),
                                      if (entry.deficienciesCode?.isNotEmpty ??
                                          false)
                                        Text(
                                          'Deficiencies: ${entry.deficienciesCode}',
                                          style: AppTypography.caption,
                                        ),
                                      if (entry.diseasesCode?.isNotEmpty ??
                                          false)
                                        Text(
                                          'Diseases: ${entry.diseasesCode}',
                                          style: AppTypography.caption,
                                        ),
                                      if (entry.delaysCode?.isNotEmpty ?? false)
                                        Text(
                                          'Dev. delays: ${entry.delaysCode}',
                                          style: AppTypography.caption,
                                        ),
                                    ],
                                  ),
                                  if ((entry.referralSummary?.isNotEmpty ??
                                          false) ||
                                      (entry.feedbackStatus?.isNotEmpty ??
                                          false) ||
                                      (entry.otherObservations?.isNotEmpty ??
                                          false) ||
                                      (entry.remarks?.isNotEmpty ?? false)) ...[
                                    const Padding(
                                      padding:
                                          EdgeInsets.symmetric(vertical: 8),
                                      child: Divider(height: 1),
                                    ),
                                    if (entry.referralSummary?.isNotEmpty ??
                                        false)
                                      Text(
                                        'Referral: ${entry.referralSummary}',
                                        style: AppTypography.caption,
                                      ),
                                    if (entry.feedbackStatus?.isNotEmpty ??
                                        false)
                                      Text(
                                        'Feedback: ${entry.feedbackStatus}',
                                        style: AppTypography.caption,
                                      ),
                                    if (entry.otherObservations?.isNotEmpty ??
                                        false)
                                      Text(
                                        'Observations: ${entry.otherObservations}',
                                        style: AppTypography.caption,
                                      ),
                                    if (entry.remarks?.isNotEmpty ?? false)
                                      Text(
                                        'Remarks: ${entry.remarks}',
                                        style: AppTypography.caption,
                                      ),
                                  ],
                                  if (entry.transitionCategory != null &&
                                      entry.transitionCategory !=
                                          StatusTransitionCategory
                                              .nonComparable) ...[
                                    const SizedBox(height: 8),
                                    NtBadge(
                                      label:
                                          '${entry.transitionCode?.replaceAll("_TO_", " → ") ?? ""} · ${entry.transitionCategory!.code}',
                                      backgroundColor:
                                          entry.transitionCategory ==
                                                  StatusTransitionCategory
                                                      .improved
                                              ? AppColors.primaryContainer
                                              : (entry.transitionCategory ==
                                                      StatusTransitionCategory
                                                          .deteriorated
                                                  ? AppColors.samBg
                                                  : AppColors.surfaceMuted),
                                      textColor: entry.transitionCategory ==
                                              StatusTransitionCategory.improved
                                          ? AppColors.primary
                                          : (entry.transitionCategory ==
                                                  StatusTransitionCategory
                                                      .deteriorated
                                              ? AppColors.samText
                                              : AppColors.textSecondary),
                                    ),
                                  ],
                                  if (entry.correctionReason?.isNotEmpty ??
                                      false) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Edited: ${entry.correctionReason}',
                                      style: AppTypography.caption.copyWith(
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              NtBottomActionBar(
                child: Row(
                  children: [
                    if (!hasV1) ...[
                      Expanded(
                        child: NtSecondaryButton(
                          label: 'Add Visit 1',
                          onPressed: () {
                            ref
                                .read(screeningDraftProvider.notifier)
                                .startForChild(profile.id);
                            context.push(
                              '/screening/${profile.id}?visit=VISIT_1',
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: NtPrimaryButton(
                        label: hasV2 ? 'Add Follow-up' : 'Add Visit 2',
                        onPressed: () {
                          ref
                              .read(screeningDraftProvider.notifier)
                              .startForChild(profile.id);
                          context.push(
                            '/screening/${profile.id}?visit=VISIT_2',
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InfoField extends StatelessWidget {
  const _InfoField({
    required this.label,
    required this.value,
    this.wrappedInRow = true,
  });

  final String label;
  final String value;
  final bool wrappedInRow;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.caption),
        const SizedBox(height: 2),
        Text(value, style: AppTypography.label),
      ],
    );
    return wrappedInRow ? Expanded(child: content) : content;
  }
}

class _MeasureTile extends StatelessWidget {
  const _MeasureTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTypography.caption),
          const SizedBox(height: 3),
          Text(value, style: AppTypography.bodyBold),
        ],
      ),
    );
  }
}

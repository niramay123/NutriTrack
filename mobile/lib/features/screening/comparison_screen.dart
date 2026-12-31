import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/utils/date_age_utils.dart';
import '../../core/utils/transition_engine.dart';
import '../../core/widgets/nt_badges.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_svg_icon.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/domain/nutritrack_enums.dart';
import '../../shared/state/app_providers.dart';

/// Figma frame `09 · Comparison` (node 2:173) — commits append-only screening
/// record, treatment, referral, immutable transition link, audit log & sync
/// queue inside ONE atomic SQLite transaction with double-submit guard.
class ComparisonScreen extends ConsumerStatefulWidget {
  const ComparisonScreen({super.key, required this.childId});

  final String childId;

  @override
  ConsumerState<ComparisonScreen> createState() => _ComparisonScreenState();
}

class _ComparisonScreenState extends ConsumerState<ComparisonScreen> {
  bool _saving = false;
  String? _saveError;

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(dbChildProfileProvider(widget.childId));
    final draft = ref.watch(activeScreeningDraftProvider);

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Review screening',
        onBack: () => context.pop(),
      ),
      body: profileAsync.when(
        loading: () => const NtLoadingState(message: 'Loading comparison…'),
        error: (_, _) => const NtErrorState(
          title: 'Could not load child',
          message: 'Unable to read previous screening from local storage.',
        ),
        data: (profile) {
          if (profile == null || draft == null) {
            return NtEmptyState(
              title: 'No screening draft',
              message: 'Enter measurements before reviewing.',
              actionLabel: 'Back to screening',
              onAction: () => context.pop(),
            );
          }

          final prev = profile.latestScreening;
          final transition = StatusTransitionEngine.compute(
            previous: prev?.classification,
            current: draft.classification,
          );
          final parsedDate =
              DateTime.tryParse(draft.screeningDateIso) ?? DateTime.now().toUtc();
          final currentDateLabel = draft.monthOnly
              ? (draft.monthLabel ?? formatMonthYear(parsedDate))
              : formatDisplayDate(parsedDate);
          final visitShort = switch (draft.visitType) {
            ScreeningCycleType.visit1 => 'Visit 1',
            ScreeningCycleType.visit2 => 'Visit 2',
            ScreeningCycleType.additional => 'Additional',
          };

          final (cardBg, accentFg, icon, label) = switch (transition.category) {
            StatusTransitionCategory.improved => (
                AppColors.primaryContainer,
                AppColors.primary,
                Icons.trending_up_rounded,
                'Improved',
              ),
            StatusTransitionCategory.deteriorated => (
                AppColors.samBg,
                AppColors.samText,
                Icons.trending_down_rounded,
                'Deteriorated',
              ),
            StatusTransitionCategory.unchanged => (
                AppColors.surfaceMuted,
                AppColors.textPrimary,
                Icons.trending_flat_rounded,
                'Unchanged',
              ),
            StatusTransitionCategory.nonComparable => (
                AppColors.surfaceMuted,
                AppColors.textSecondary,
                Icons.remove_rounded,
                'Non-comparable',
              ),
          };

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
                      NtEyebrow(
                        '${profile.permanentChildId} · ${profile.displayName.toUpperCase()}',
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Previous vs current',
                        style: AppTypography.displayTitle,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Review the measurements and classification before confirming.',
                        style: AppTypography.body,
                      ),
                      const SizedBox(height: 18),
                      NtTintCard(
                        color: cardBg,
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(icon, color: accentFg, size: 22),
                                const SizedBox(width: 8),
                                Text(
                                  label,
                                  style: AppTypography.sectionTitle.copyWith(
                                    color: accentFg,
                                    fontSize: 19,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        prev == null
                                            ? 'No prior visit'
                                            : '${formatDisplayDate(prev.screeningDate, monthOnlyLabel: prev.screeningDatePrecision == 'MONTH' ? prev.screeningMonthLabel : null)} · ${prev.visitType}',
                                        style: AppTypography.captionMedium,
                                      ),
                                      const SizedBox(height: 6),
                                      prev == null
                                          ? const NtBadge(
                                              label: 'None',
                                              backgroundColor: Colors.white,
                                              textColor:
                                                  AppColors.textSecondary,
                                            )
                                          : NtBadge.forClassification(
                                              prev.classification,
                                            ),
                                    ],
                                  ),
                                ),
                                const NtSvgIcon(NtAssets.chevronRight, size: 18),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '$currentDateLabel · $visitShort',
                                        style: AppTypography.captionMedium,
                                      ),
                                      const SizedBox(height: 6),
                                      NtBadge.forClassification(
                                        draft.classification,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Based on the classification you entered, not an automated diagnosis.',
                              style: AppTypography.captionMedium.copyWith(
                                color: accentFg,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      NtCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Column(
                          children: [
                            const _ComparisonRow(
                              measure: 'Measure',
                              previous: 'Previous',
                              current: 'Current',
                              isHeader: true,
                            ),
                            const Divider(height: 16),
                            _ComparisonRow(
                              measure: 'Weight',
                              previous: prev?.weightKg == null
                                  ? '—'
                                  : '${prev!.weightKg} kg',
                              current: draft.weightKg.isEmpty
                                  ? '—'
                                  : '${draft.weightKg} kg',
                            ),
                            const Divider(height: 16),
                            _ComparisonRow(
                              measure: 'Height',
                              previous: prev?.heightCm == null
                                  ? '—'
                                  : '${prev!.heightCm} cm',
                              current: draft.heightCm.isEmpty
                                  ? '—'
                                  : '${draft.heightCm} cm',
                            ),
                            const Divider(height: 16),
                            _ComparisonRow(
                              measure: 'MUAC',
                              previous: prev?.muacCm == null
                                  ? '—'
                                  : '${prev!.muacCm} cm',
                              current: draft.muacCm.isEmpty
                                  ? '—'
                                  : '${draft.muacCm} cm',
                            ),
                            const Divider(height: 16),
                            _ComparisonRow(
                              measure: 'SD score',
                              previous: prev?.sdScoreRaw ?? '—',
                              current:
                                  draft.sdScore.isEmpty ? '—' : draft.sdScore,
                            ),
                          ],
                        ),
                      ),
                      if (_saveError != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _saveError!,
                          style: AppTypography.captionBold.copyWith(
                            color: AppColors.samText,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      const Row(
                        children: [
                          NtSvgIcon(NtAssets.sync, size: 17),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "This record will be saved on the device and synced when you're back online.",
                              style: AppTypography.helper,
                            ),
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
                      label: _saving ? 'Saving…' : 'Confirm and save',
                      onPressed: _saving
                          ? null
                          : () async {
                              setState(() {
                                _saving = true;
                                _saveError = null;
                              });
                              try {
                                final db = ref.read(appDatabaseProvider);
                                final cycle = await db.screeningDao.findCycle(
                                  draft.screeningYear,
                                  draft.visitType.code,
                                );
                                final cycleId = cycle?.id ?? 'cyc-2026-27-v2';

                                await ref
                                    .read(localScreeningRepositoryProvider)
                                    .addScreening(
                                      childId: profile.id,
                                      awcId: profile.currentAwcId,
                                      cycleId: cycleId,
                                      screeningYear: draft.screeningYear,
                                      visitType: draft.visitType,
                                      screeningDate: parsedDate,
                                      screeningDatePrecision:
                                          draft.monthOnly ? 'MONTH' : 'DAY',
                                      screeningMonthLabel: draft.monthOnly
                                          ? (draft.monthLabel ??
                                              formatMonthYear(parsedDate))
                                          : null,
                                      heightCm: double.tryParse(draft.heightCm),
                                      weightKg: double.tryParse(draft.weightKg),
                                      muacCm: double.tryParse(draft.muacCm),
                                      headCircumferenceCm: double.tryParse(
                                        draft.headCircumferenceCm,
                                      ),
                                      sdScoreRaw: draft.sdScore.isEmpty
                                          ? null
                                          : draft.sdScore,
                                      bilateralPittingOedema: draft.oedema,
                                      immunizationStatus: draft.immunization,
                                      classification: draft.classification,
                                      defectsAtBirthCode:
                                          draft.defectsCode.isEmpty
                                              ? null
                                              : draft.defectsCode,
                                      deficienciesCode:
                                          draft.deficienciesCode.isEmpty
                                              ? null
                                              : draft.deficienciesCode,
                                      diseasesCode: draft.diseasesCode.isEmpty
                                          ? null
                                          : draft.diseasesCode,
                                      developmentalDelaysCode:
                                          draft.delaysCode.isEmpty
                                              ? null
                                              : draft.delaysCode,
                                      otherObservations:
                                          draft.otherObservations.isEmpty
                                              ? null
                                              : draft.otherObservations,
                                      remarks: draft.remarks.isEmpty
                                          ? null
                                          : draft.remarks,
                                      treatmentGiven: draft.treatmentGiven,
                                      treatmentDescription:
                                          draft.treatmentDescription,
                                      isReferred: draft.isReferred,
                                      referredLocationRaw:
                                          draft.referredLocation,
                                      feedbackStatus: draft.feedbackStatus,
                                      clientMutationId: draft.clientMutationId,
                                    );

                                await ref
                                    .read(screeningDraftStoreProvider)
                                    .clear(profile.id);
                                ref
                                    .read(activeScreeningDraftProvider.notifier)
                                    .clear();
                                ref
                                    .read(lastSavedScreeningProvider.notifier)
                                    .setSummary(
                                      LastSavedScreeningSummary(
                                        childId: profile.id,
                                        childName: profile.displayName,
                                        permanentChildId:
                                            profile.permanentChildId,
                                        dateDisplay: currentDateLabel,
                                        visitLabel: visitShort,
                                        classification: draft.classification,
                                      ),
                                    );
                                ref
                                    .read(registryRevisionProvider.notifier)
                                    .bump();
                                if (context.mounted) {
                                  context.pushReplacement(
                                    '/screening/${profile.id}/saved',
                                  );
                                }
                              } catch (e) {
                                if (mounted) {
                                  setState(
                                    () => _saveError =
                                        'Could not save screening (duplicate submission or storage error).',
                                  );
                                }
                              } finally {
                                if (mounted) setState(() => _saving = false);
                              }
                            },
                    ),
                    const SizedBox(height: 8),
                    NtOutlinedButton(
                      label: 'Edit measurements',
                      onPressed: _saving ? null : () => context.pop(),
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

class _ComparisonRow extends StatelessWidget {
  const _ComparisonRow({
    required this.measure,
    required this.previous,
    required this.current,
    this.isHeader = false,
  });

  final String measure;
  final String previous;
  final String current;
  final bool isHeader;

  @override
  Widget build(BuildContext context) {
    final labelStyle =
        isHeader ? AppTypography.caption : AppTypography.bodyMedium;
    final prevStyle = isHeader
        ? AppTypography.caption
        : AppTypography.bodyMedium.copyWith(color: AppColors.textPrimary);
    final currStyle = isHeader ? AppTypography.caption : AppTypography.bodyBold;

    return Row(
      children: [
        Expanded(flex: 5, child: Text(measure, style: labelStyle)),
        Expanded(flex: 4, child: Text(previous, style: prevStyle)),
        Expanded(flex: 4, child: Text(current, style: currStyle)),
      ],
    );
  }
}

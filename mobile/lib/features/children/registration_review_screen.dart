import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/nt_badges.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/state/app_providers.dart';
import '../../shared/state/preview_providers.dart';

/// Figma frame `20 · Registration review` (node 2:1358) — performs live
/// multi-signal duplicate candidate check against SQLite before saving.
class RegistrationReviewScreen extends ConsumerStatefulWidget {
  const RegistrationReviewScreen({super.key});

  @override
  ConsumerState<RegistrationReviewScreen> createState() =>
      _RegistrationReviewScreenState();
}

class _RegistrationReviewScreenState
    extends ConsumerState<RegistrationReviewScreen> {
  bool _confirmedDifferent = false;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(dbRegistrationDraftProvider);
    final dupesAsync = ref.watch(registrationDuplicateCheckProvider);
    final hasDupes = (dupesAsync.value ?? const []).isNotEmpty;
    final canSave = !_saving && (!hasDupes || _confirmedDifferent);

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Review child',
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
                  const NtEyebrow('CONFIRM REGISTRATION'),
                  const SizedBox(height: 6),
                  const Text(
                    'Review details',
                    style: AppTypography.displayTitle,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Confirm the details below to assign a permanent Child ID.',
                    style: AppTypography.body,
                  ),
                  const SizedBox(height: 18),
                  NtCard(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      children: [
                        _ReviewRow(
                          'Name',
                          draft.displayName.isEmpty ? '—' : draft.displayName,
                        ),
                        const Divider(height: 18),
                        _ReviewRow(
                          'Date of birth',
                          draft.dobRaw.isEmpty ? 'Not recorded' : draft.dobRaw,
                        ),
                        const Divider(height: 18),
                        _ReviewRow('Gender', draft.gender.code),
                        const Divider(height: 18),
                        _ReviewRow(
                          'Anganwadi centre',
                          draft.awcName.isEmpty ? '—' : draft.awcName,
                        ),
                        const Divider(height: 18),
                        _ReviewRow(
                          'Guardian',
                          draft.guardianName.isEmpty
                              ? 'Not recorded'
                              : draft.guardianName,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  dupesAsync.when(
                    loading: () => const NtLoadingState(
                      message: 'Checking for possible duplicates…',
                    ),
                    error: (_, _) => const NtNoticeCard(
                      eyebrow: 'DUPLICATE CHECK UNAVAILABLE',
                      message: 'Could not run local duplicate check.',
                    ),
                    data: (candidates) {
                      if (candidates.isEmpty) {
                        return const NtNoticeCard(
                          eyebrow: 'NO POSSIBLE DUPLICATES FOUND',
                          message:
                              'Checked existing names, aliases, DOB, gender, guardian, and AWC on this device.',
                          tinted: true,
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          NtTintCard(
                            color: AppColors.mamBg,
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${candidates.length} possible ${candidates.length == 1 ? "match" : "matches"} found',
                                  style: AppTypography.cardTitle.copyWith(
                                    color: AppColors.mamText,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'NutriTrack never auto-merges. Open an existing child or confirm this is a different child.',
                                  style: AppTypography.caption.copyWith(
                                    color: AppColors.mamText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          for (final c in candidates) ...[
                            NtCard(
                              padding: const EdgeInsets.all(14),
                              onTap: () => context
                                  .push('/children/${c.target.childId}'),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          c.target.displayName,
                                          style: AppTypography.cardTitle,
                                        ),
                                      ),
                                      NtBadge.forConfidence(c.tier),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${c.target.permanentChildId} · ${c.target.awcLabel ?? "Unknown AWC"}',
                                    style: AppTypography.caption,
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (final reason in c.reasons)
                                        NtBadge(
                                          label: reason,
                                          backgroundColor:
                                              reason.contains('(!)')
                                                  ? AppColors.samBg
                                                  : AppColors.surfaceMuted,
                                          textColor: reason.contains('(!)')
                                              ? AppColors.samText
                                              : AppColors.textSecondary,
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _confirmedDifferent,
                            onChanged: (v) =>
                                setState(() => _confirmedDifferent = v ?? false),
                            title: const Text(
                              'These are different children — create a new permanent Child ID',
                              style: AppTypography.label,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          NtBottomActionBar(
            child: Column(
              children: [
                NtPrimaryButton(
                  label: _saving ? 'Saving…' : 'Confirm and register',
                  onPressed: !canSave
                      ? null
                      : () async {
                          final awcId = draft.awcId;
                          if (awcId == null) return;
                          setState(() => _saving = true);
                          try {
                            final saved = await ref
                                .read(localChildrenRepositoryProvider)
                                .registerChild(
                                  displayName: draft.displayName,
                                  currentAwcId: awcId,
                                  registrationDate: DateTime.now().toUtc(),
                                  dob: draft.dob,
                                  gender: draft.gender,
                                  guardianName: draft.guardianName,
                                  guardianRelation: draft.guardianRelation,
                                  guardianContact: draft.guardianContact,
                                );
                            ref
                                .read(lastRegisteredIdProvider.notifier)
                                .setId(saved.permanentChildId);
                            ref.read(registryRevisionProvider.notifier).bump();
                            ref
                                .read(dbRegistrationDraftProvider.notifier)
                                .reset();
                            if (context.mounted) {
                              context
                                  .pushReplacement('/children/register/saved');
                            }
                          } finally {
                            if (mounted) setState(() => _saving = false);
                          }
                        },
                ),
                const SizedBox(height: 8),
                NtOutlinedButton(
                  label: 'Edit details',
                  onPressed: () => context.pop(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: AppTypography.body)),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: AppTypography.bodyBold,
          ),
        ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/utils/date_age_utils.dart';
import '../../core/widgets/nt_badges.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/domain/nutritrack_enums.dart';
import '../../shared/state/app_providers.dart';

/// Figma frame `17 · Next child state` (node 2:345) — backed by live SQLite queue.
class NextChildScreen extends ConsumerWidget {
  const NextChildScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queueAsync = ref.watch(followUpQueueProvider);

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Next child',
        onBack: () => context.go('/follow-ups'),
      ),
      body: queueAsync.when(
        loading: () => const NtLoadingState(message: 'Finding next child…'),
        error: (_, _) => const NtErrorState(
          title: 'Could not load queue',
          message: 'Unable to load pending children.',
        ),
        data: (queue) {
          final pending = queue
              .where((c) => c.latestOutcome == FollowUpAttendanceOutcome.pending)
              .toList();
          if (pending.isEmpty) {
            return NtEmptyState(
              title: 'All caught up!',
              message: 'No pending follow-ups remain for this centre and cycle.',
              actionLabel: 'Back to follow-ups',
              onAction: () => context.go('/follow-ups'),
            );
          }
          final next = pending.first;

          return Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenX,
                    12,
                    AppSpacing.screenX,
                    24,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      NtEyebrow('${next.awcName.toUpperCase()} · QUEUE'),
                      const SizedBox(height: 6),
                      const Text(
                        'Ready for the next child',
                        style: AppTypography.displayTitle,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${pending.length} pending follow-ups remaining (prioritising SAM/MAM first).',
                        style: AppTypography.body,
                      ),
                      const SizedBox(height: 18),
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
                                      NtEyebrow(next.permanentChildId),
                                      const SizedBox(height: 4),
                                      Text(
                                        next.displayName,
                                        style: AppTypography.appBarTitle,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${formatAgeLabel(next.dob)} · ${next.gender.code} · ${next.awcName}',
                                        style: AppTypography.caption,
                                      ),
                                    ],
                                  ),
                                ),
                                NtBadge.forClassification(
                                  next.currentClassification,
                                ),
                              ],
                            ),
                            if (next.lastScreeningDate != null) ...[
                              const SizedBox(height: 14),
                              const Divider(),
                              const SizedBox(height: 10),
                              Text(
                                'Last screened · ${formatDisplayDate(next.lastScreeningDate, monthOnlyLabel: next.lastScreeningMonthLabel)}',
                                style: AppTypography.caption,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              NtBottomActionBar(
                child: Column(
                  children: [
                    NtPrimaryButton(
                      label:
                          'Start screening ${next.displayName.split(" ").first}',
                      onPressed: () => context.push('/screening/${next.id}'),
                    ),
                    const SizedBox(height: 8),
                    NtOutlinedButton(
                      label: 'Back to follow-ups',
                      onPressed: () => context.go('/follow-ups'),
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

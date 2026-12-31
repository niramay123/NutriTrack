import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_inputs.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/state/app_providers.dart';
import 'widgets/child_card.dart';

/// Figma frame `06 · Child search` (node 2:122) — live offline SQLite search
/// covering partial name, permanent Child ID, guardian, AWC, and aliases.
class ChildSearchScreen extends ConsumerStatefulWidget {
  const ChildSearchScreen({super.key});

  @override
  ConsumerState<ChildSearchScreen> createState() => _ChildSearchScreenState();
}

class _ChildSearchScreenState extends ConsumerState<ChildSearchScreen> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: ref.read(dbChildSearchQueryProvider),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectedChip = ref.watch(dbChildSearchChipProvider);
    final resultsAsync = ref.watch(dbChildSearchResultsProvider);

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Search children',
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
            const NtEyebrow('CHILD LOOKUP'),
            const SizedBox(height: 6),
            const Text('Find a child', style: AppTypography.displayTitle),
            const SizedBox(height: 6),
            const Text(
              'Search by name, alias, Child ID, guardian or Anganwadi centre.',
              style: AppTypography.body,
            ),
            const SizedBox(height: 16),
            NtSearchBar(
              controller: _controller,
              hintText: 'Search name, alias, Child ID or AWC',
              onChanged: (v) =>
                  ref.read(dbChildSearchQueryProvider.notifier).setQuery(v),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final chip in [
                    'All',
                    'SAM',
                    'MAM',
                    'Normal',
                    'Pending',
                  ]) ...[
                    NtFilterChip(
                      label: chip,
                      selected: selectedChip == chip,
                      onTap: () => ref
                          .read(dbChildSearchChipProvider.notifier)
                          .setChip(chip),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            resultsAsync.when(
              loading: () => const NtLoadingState(message: 'Searching…'),
              error: (_, _) => const NtErrorState(
                title: 'Search failed',
                message: 'Could not query local child records.',
              ),
              data: (matches) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${matches.length} ${matches.length == 1 ? "matching child" : "matching children"}',
                          style: AppTypography.sectionTitle,
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          _controller.clear();
                          ref
                              .read(dbChildSearchQueryProvider.notifier)
                              .setQuery('');
                          ref
                              .read(dbChildSearchChipProvider.notifier)
                              .setChip('All');
                        },
                        child: const Text(
                          'Clear search',
                          style: AppTypography.captionBold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (matches.isEmpty)
                    const NtEmptyState(
                      title: 'No matching children',
                      message: 'Check spelling, try an alias, or clear filters.',
                    )
                  else
                    ...matches.map(
                      (child) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: NtDbChildCard(
                          child: child,
                          onTap: () => context.push('/children/${child.id}'),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            const NtNoticeCard(
              eyebrow: 'ON THIS DEVICE',
              message:
                  'You can search records and spelling aliases from your assigned centres without a connection.',
            ),
          ],
        ),
      ),
    );
  }
}

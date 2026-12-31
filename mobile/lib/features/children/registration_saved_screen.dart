import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/state/preview_providers.dart';

/// Figma frame `21 · Registration saved` (node 2:1413).
class RegistrationSavedScreen extends ConsumerWidget {
  const RegistrationSavedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final permanentId = ref.watch(lastRegisteredIdProvider);

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Registration saved',
        onBack: () => context.go('/children'),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenX,
                24,
                AppSpacing.screenX,
                24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const NtIconTile(
                    size: 64,
                    radius: 20,
                    child: Icon(
                      Icons.check_rounded,
                      color: AppColors.primary,
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const NtEyebrow('CHILD REGISTERED'),
                  const SizedBox(height: 6),
                  const Text(
                    'Permanent ID assigned',
                    style: AppTypography.displayTitle,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Saved locally on this device and queued for sync. The child is now searchable by name, alias, and ID.',
                    style: AppTypography.body,
                  ),
                  const SizedBox(height: 20),
                  NtTintCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const NtEyebrow('PERMANENT CHILD ID'),
                        const SizedBox(height: 4),
                        Text(
                          permanentId,
                          style: AppTypography.heroYear.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Persisted in SQLite and preserved across all future screening years and AWC transfers.',
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          NtBottomActionBar(
            child: NtPrimaryButton(
              label: 'View child registry',
              onPressed: () => context.go('/children'),
            ),
          ),
        ],
      ),
    );
  }
}

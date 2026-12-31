import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import 'nt_buttons.dart';
import 'nt_cards.dart';
import 'nt_svg_icon.dart';

class NtOfflineBanner extends StatelessWidget {
  const NtOfflineBanner({
    super.key,
    required this.message,
    required this.onTap,
    this.isWarning = false,
  });

  final String message;
  final VoidCallback onTap;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final bg = isWarning ? AppColors.mamBg : AppColors.primaryContainer;
    final fg = isWarning ? AppColors.mamText : AppColors.primaryAccent;
    return NtTintCard(
      color: bg,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      onTap: onTap,
      child: Row(
        children: [
          NtSvgIcon(NtAssets.sync, size: 17, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: AppTypography.captionBold.copyWith(color: fg),
            ),
          ),
          NtSvgIcon(NtAssets.chevronRightAccent, size: 15, color: fg),
        ],
      ),
    );
  }
}

class NtNoticeCard extends StatelessWidget {
  const NtNoticeCard({
    super.key,
    required this.eyebrow,
    required this.message,
    this.tinted = false,
  });

  final String eyebrow;
  final String message;
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    return NtCard(
      color: tinted ? AppColors.primaryContainer : AppColors.surfaceMuted,
      borderColor: null,
      padding: const EdgeInsets.all(14),
      radius: AppRadii.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NtEyebrow(eyebrow),
          const SizedBox(height: 5),
          Text(message, style: AppTypography.helper),
        ],
      ),
    );
  }
}

class NtLoadingState extends StatelessWidget {
  const NtLoadingState({super.key, this.message = 'Loading records…'});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 14),
            Text(message, style: AppTypography.body),
          ],
        ),
      ),
    );
  }
}

class NtEmptyState extends StatelessWidget {
  const NtEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NtIconTile(
              size: 56,
              radius: 16,
              child: const NtSvgIcon(
                NtAssets.search,
                size: 24,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 14),
            Text(title,
                style: AppTypography.sectionTitle, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(message,
                style: AppTypography.body, textAlign: TextAlign.center),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              NtSecondaryButton(
                label: actionLabel!,
                onPressed: onAction,
                expand: false,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class NtErrorState extends StatelessWidget {
  const NtErrorState({
    super.key,
    required this.title,
    required this.message,
    this.retryLabel = 'Try again',
    this.onRetry,
  });

  final String title;
  final String message;
  final String retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.samBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                color: AppColors.samText,
                size: 28,
              ),
            ),
            const SizedBox(height: 14),
            Text(title,
                style: AppTypography.sectionTitle, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(message,
                style: AppTypography.body, textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              NtPrimaryButton(
                label: retryLabel,
                onPressed: onRetry,
                expand: false,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

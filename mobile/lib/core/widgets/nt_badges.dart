import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../shared/domain/nutritrack_enums.dart';
import '../../shared/models/preview_models.dart';

class NtBadge extends StatelessWidget {
  const NtBadge({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.textColor,
  });

  final String label;
  final Color backgroundColor;
  final Color textColor;

  factory NtBadge.forClassification(NutritionalClassification classification) {
    return switch (classification) {
      NutritionalClassification.sam => const NtBadge(
          label: 'SAM',
          backgroundColor: AppColors.samBg,
          textColor: AppColors.samText,
        ),
      NutritionalClassification.mam => const NtBadge(
          label: 'MAM',
          backgroundColor: AppColors.mamBg,
          textColor: AppColors.mamText,
        ),
      NutritionalClassification.normal => const NtBadge(
          label: 'Normal',
          backgroundColor: AppColors.normalBg,
          textColor: AppColors.normalText,
        ),
      NutritionalClassification.notAssessed => const NtBadge(
          label: 'Not assessed',
          backgroundColor: AppColors.notAssessedBg,
          textColor: AppColors.notAssessedText,
        ),
    };
  }

  factory NtBadge.forConfidence(DuplicateConfidenceTier tier) {
    return switch (tier) {
      DuplicateConfidenceTier.high => const NtBadge(
          label: 'HIGH',
          backgroundColor: AppColors.samBg,
          textColor: AppColors.samText,
        ),
      DuplicateConfidenceTier.medium => const NtBadge(
          label: 'MEDIUM',
          backgroundColor: AppColors.mamBg,
          textColor: AppColors.mamText,
        ),
      DuplicateConfidenceTier.low => const NtBadge(
          label: 'LOW',
          backgroundColor: AppColors.surfaceMuted,
          textColor: AppColors.textSecondary,
        ),
    };
  }

  factory NtBadge.forStatus(NutritionStatus status) {
    return switch (status) {
      NutritionStatus.sam => const NtBadge(
          label: 'SAM',
          backgroundColor: AppColors.samBg,
          textColor: AppColors.samText,
        ),
      NutritionStatus.mam => const NtBadge(
          label: 'MAM',
          backgroundColor: AppColors.mamBg,
          textColor: AppColors.mamText,
        ),
      NutritionStatus.normal => const NtBadge(
          label: 'Normal',
          backgroundColor: AppColors.normalBg,
          textColor: AppColors.normalText,
        ),
      NutritionStatus.notAssessed => const NtBadge(
          label: 'Not assessed',
          backgroundColor: AppColors.notAssessedBg,
          textColor: AppColors.notAssessedText,
        ),
    };
  }

  factory NtBadge.forOutcome(FollowUpOutcome outcome) {
    return switch (outcome) {
      FollowUpOutcome.pending => const NtBadge(
          label: 'Pending',
          backgroundColor: AppColors.mamBg,
          textColor: AppColors.mamText,
        ),
      FollowUpOutcome.completed => const NtBadge(
          label: 'Completed',
          backgroundColor: AppColors.normalBg,
          textColor: AppColors.normalText,
        ),
      FollowUpOutcome.notAvailable => const NtBadge(
          label: 'Not available',
          backgroundColor: AppColors.surfaceMuted,
          textColor: AppColors.textSecondary,
        ),
      FollowUpOutcome.notFound => const NtBadge(
          label: 'Not found',
          backgroundColor: AppColors.surfaceMuted,
          textColor: AppColors.textSecondary,
        ),
      FollowUpOutcome.transferred => const NtBadge(
          label: 'Transferred',
          backgroundColor: AppColors.surfaceMuted,
          textColor: AppColors.primaryAccent,
        ),
      FollowUpOutcome.notConducted => const NtBadge(
          label: 'Not conducted',
          backgroundColor: AppColors.surfaceMuted,
          textColor: AppColors.textSecondary,
        ),
    };
  }

  factory NtBadge.visitCycle(String label) {
    return NtBadge(
      label: label,
      backgroundColor: AppColors.heroBadgeBg,
      textColor: AppColors.primary,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppRadii.badge),
      ),
      child: Text(
        label,
        style: AppTypography.badge.copyWith(color: textColor),
      ),
    );
  }
}

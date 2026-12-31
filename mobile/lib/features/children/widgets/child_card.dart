import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/utils/date_age_utils.dart';
import '../../../core/widgets/nt_badges.dart';
import '../../../core/widgets/nt_cards.dart';
import '../../../core/widgets/nt_svg_icon.dart';
import '../../../shared/models/child_registry_models.dart';
import '../../../shared/models/preview_models.dart';

/// Database-backed child summary card matching Figma `05 · Child registry`
/// and `06 · Child search`.
class NtDbChildCard extends StatelessWidget {
  const NtDbChildCard({
    super.key,
    required this.child,
    required this.onTap,
  });

  final ChildSummaryItem child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ageLabel = formatAgeLabel(child.dob);
    final awcTag = child.awcCode ?? child.awcName;
    final prevLabel = child.previousClassification?.label ?? 'None';
    final dateLabel = child.lastScreeningDate == null
        ? 'Not screened yet'
        : 'Last screened ${formatDisplayDate(child.lastScreeningDate, monthOnlyLabel: child.lastScreeningMonthLabel)}';

    return NtCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            child.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.cardTitle,
                          ),
                        ),
                        if (child.isArchived) ...[
                          const SizedBox(width: 6),
                          const NtBadge(
                            label: 'Archived',
                            backgroundColor: AppColors.surfaceMuted,
                            textColor: AppColors.textSecondary,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$ageLabel · $awcTag · ${child.permanentChildId}',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              NtBadge.forClassification(child.currentClassification),
              const SizedBox(width: 8),
              const NtSvgIcon(NtAssets.chevronRightSm, size: 16),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Previous: $prevLabel · $dateLabel',
            style: AppTypography.caption,
          ),
        ],
      ),
    );
  }
}

/// Shared child summary card matching Figma `05 · Child registry` & `06 · Child search`.
class NtChildCard extends StatelessWidget {
  const NtChildCard({
    super.key,
    required this.child,
    required this.onTap,
    this.showOutcomeInsteadOfStatus = false,
  });

  final PreviewChild child;
  final VoidCallback onTap;
  final bool showOutcomeInsteadOfStatus;

  @override
  Widget build(BuildContext context) {
    final subtitle = showOutcomeInsteadOfStatus
        ? '${child.permanentChildId} · ${child.ageLabel}'
        : '${child.ageLabel} · ${child.awcCode} · ${child.permanentChildId}';
    final footer = showOutcomeInsteadOfStatus
        ? 'Previous visit: ${child.previousStatus?.label ?? "None"} · ${child.lastScreenedLabel}'
        : 'Previous: ${child.previousStatus?.label ?? "None"} · Last screened ${child.lastScreenedLabel}';

    return NtCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(child.name, style: AppTypography.cardTitle),
                    const SizedBox(height: 3),
                    Text(subtitle, style: AppTypography.caption),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              showOutcomeInsteadOfStatus
                  ? NtBadge.forOutcome(child.outcome)
                  : NtBadge.forStatus(child.currentStatus),
              if (!showOutcomeInsteadOfStatus) ...[
                const SizedBox(width: 8),
                const NtSvgIcon(NtAssets.chevronRightSm, size: 16),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(footer, style: AppTypography.caption),
        ],
      ),
    );
  }
}

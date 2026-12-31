import '../../shared/domain/nutritrack_enums.dart';

/// Pure Status Transition Engine (docs/SCREENING_WORKFLOW.md §6).
///
/// Strictly compares two human-confirmed nutritional classifications.
/// Never coerces NOT_ASSESSED or missing data into a nutritional category.
class StatusTransitionResult {
  const StatusTransitionResult({
    required this.transitionCode,
    required this.category,
  });

  final String transitionCode;
  final StatusTransitionCategory category;
}

abstract final class StatusTransitionEngine {
  static const List<String> comparableCodes = [
    'SAM_TO_SAM',
    'SAM_TO_MAM',
    'SAM_TO_NORMAL',
    'MAM_TO_SAM',
    'MAM_TO_MAM',
    'MAM_TO_NORMAL',
    'NORMAL_TO_SAM',
    'NORMAL_TO_MAM',
    'NORMAL_TO_NORMAL',
  ];

  static StatusTransitionResult compute({
    required NutritionalClassification? previous,
    required NutritionalClassification current,
  }) {
    if (previous == null ||
        previous == NutritionalClassification.notAssessed ||
        current == NutritionalClassification.notAssessed) {
      return const StatusTransitionResult(
        transitionCode: 'NON_COMPARABLE',
        category: StatusTransitionCategory.nonComparable,
      );
    }

    int severity(NutritionalClassification c) => switch (c) {
          NutritionalClassification.sam => 2,
          NutritionalClassification.mam => 1,
          NutritionalClassification.normal => 0,
          NutritionalClassification.notAssessed => -1,
        };

    final code = '${previous.code}_TO_${current.code}';
    final prevRank = severity(previous);
    final currRank = severity(current);
    final category = currRank < prevRank
        ? StatusTransitionCategory.improved
        : (currRank > prevRank
            ? StatusTransitionCategory.deteriorated
            : StatusTransitionCategory.unchanged);

    return StatusTransitionResult(transitionCode: code, category: category);
  }
}

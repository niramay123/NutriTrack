import 'dart:math' as math;

import '../../shared/domain/nutritrack_enums.dart';
import 'normaliser.dart';

/// Configurable thresholds for multi-signal duplicate matching
/// (docs/DUPLICATE_MATCHING_DESIGN.md).
///
/// HARD SAFETY RULES:
/// - Never auto-merge children, even in the HIGH confidence tier.
/// - Never rely on fuzzy name score alone.
/// - Missing values are UNKNOWN, never counted as matches.
class MatchingConfig {
  const MatchingConfig({
    this.highNameSimilarity = 0.88,
    this.mediumNameSimilarity = 0.78,
    this.lowNameSimilarity = 0.72,
    this.sameDobLowerNameFloor = 0.65,
    this.enableTransliterationFolding = true,
  });

  final double highNameSimilarity;
  final double mediumNameSimilarity;
  final double lowNameSimilarity;
  final double sameDobLowerNameFloor;
  final bool enableTransliterationFolding;
}

class MatchSubject {
  const MatchSubject({
    required this.name,
    this.aliases = const [],
    this.dob,
    this.genderCode,
    this.guardianName,
    this.guardianContact,
    this.awcId,
    this.awcNameRaw,
  });

  final String name;
  final List<String> aliases;
  final DateTime? dob;
  final String? genderCode;
  final String? guardianName;
  final String? guardianContact;
  final String? awcId;
  final String? awcNameRaw;
}

class ExistingMatchTarget {
  const ExistingMatchTarget({
    required this.childId,
    required this.permanentChildId,
    required this.displayName,
    required this.subject,
    this.awcLabel,
    this.latestClassification,
  });

  final String childId;
  final String permanentChildId;
  final String displayName;
  final MatchSubject subject;
  final String? awcLabel;
  final String? latestClassification;
}

class DuplicateCandidateResult {
  const DuplicateCandidateResult({
    required this.target,
    required this.tier,
    required this.compositeScore,
    required this.nameSimilarity,
    required this.tokenSimilarity,
    required this.reasons,
    required this.hasContradiction,
    required this.signalBreakdown,
  });

  final ExistingMatchTarget target;
  final DuplicateConfidenceTier tier;
  final double compositeScore;
  final double nameSimilarity;
  final double tokenSimilarity;
  final List<String> reasons;
  final bool hasContradiction;
  final Map<String, Object?> signalBreakdown;
}

/// Pure, deterministic multi-signal duplicate matcher.
class DuplicateMatcher {
  const DuplicateMatcher({this.config = const MatchingConfig()});

  final MatchingConfig config;

  List<DuplicateCandidateResult> findCandidates({
    required MatchSubject source,
    required List<ExistingMatchTarget> existingTargets,
  }) {
    final results = <DuplicateCandidateResult>[];
    for (final target in existingTargets) {
      final res = evaluatePair(source, target);
      if (res != null) results.add(res);
    }
    int tierRank(DuplicateConfidenceTier t) => switch (t) {
          DuplicateConfidenceTier.high => 0,
          DuplicateConfidenceTier.medium => 1,
          DuplicateConfidenceTier.low => 2,
        };
    results.sort((a, b) {
      final cmp = tierRank(a.tier).compareTo(tierRank(b.tier));
      if (cmp != 0) return cmp;
      return b.compositeScore.compareTo(a.compositeScore);
    });
    return results;
  }

  DuplicateCandidateResult? evaluatePair(
    MatchSubject source,
    ExistingMatchTarget target,
  ) {
    final srcNorm = normaliseNameForComparison(source.name);
    if (srcNorm.isEmpty) return null;

    final targetNames = <String>{
      normaliseNameForComparison(target.subject.name),
      ...target.subject.aliases.map(normaliseNameForComparison),
    }..removeWhere((s) => s.isEmpty);

    var exactName = false;
    var bestLevSim = 0.0;
    var bestJwSim = 0.0;
    var bestTokenSim = 0.0;
    var translitMatch = false;

    final srcFold = foldTransliteration(srcNorm);
    for (final tn in targetNames) {
      if (srcNorm == tn) {
        exactName = true;
        bestLevSim = 1.0;
        bestJwSim = 1.0;
        bestTokenSim = 1.0;
        break;
      }
      final lev = normalisedLevenshtein(srcNorm, tn);
      final jw = jaroWinkler(srcNorm, tn);
      final tokSim = tokenSimilarity(srcNorm, tn);
      if (lev > bestLevSim) bestLevSim = lev;
      if (jw > bestJwSim) bestJwSim = jw;
      if (tokSim > bestTokenSim) bestTokenSim = tokSim;
      if (config.enableTransliterationFolding &&
          srcFold.isNotEmpty &&
          srcFold == foldTransliteration(tn)) {
        translitMatch = true;
      }
    }

    // Never let Jaro-Winkler alone drive the candidate gate: shared local
    // surnames/common characters otherwise push unrelated children past 0.72.
    final nameScore = math.max(bestLevSim, bestTokenSim);
    final reasons = <String>[];
    var hasContradiction = false;

    if (exactName) {
      reasons.add('Exact name match');
    } else if (nameScore >= config.lowNameSimilarity) {
      final pct = (nameScore * 100).round();
      if (bestTokenSim > bestLevSim && bestTokenSim >= 0.99) {
        reasons.add('Reordered name tokens');
      } else {
        reasons.add('Similar name ($pct% match)');
      }
    }
    if (translitMatch && !exactName) {
      reasons.add('Possible spelling/transliteration variant');
    }

    // DOB signal (missing = UNKNOWN, never a match!)
    final dobSignal = _compareDob(source.dob, target.subject.dob);
    switch (dobSignal) {
      case 'EXACT':
        reasons.add('Same date of birth');
      case 'TRANSPOSED':
        reasons.add('Possible day-month swap in DOB');
      case 'CLOSE_DRIFT':
        reasons.add('DOB differs by 1–3 days');
      case 'MISMATCH':
        hasContradiction = true;
        reasons.add('Different date of birth (!)');
      default:
        break;
    }

    // Gender signal
    final srcG = normaliseGenderCode(source.genderCode);
    final tgtG = normaliseGenderCode(target.subject.genderCode);
    final String genderSignal;
    if (srcG == 'UNKNOWN' || tgtG == 'UNKNOWN') {
      genderSignal = 'UNKNOWN';
    } else if (srcG == tgtG) {
      genderSignal = 'MATCH';
      reasons.add('Same gender');
    } else {
      genderSignal = 'MISMATCH';
      hasContradiction = true;
      reasons.add('Different gender (!)');
    }

    // Guardian name signal
    final srcGuard = source.guardianName == null
        ? ''
        : normaliseNameForComparison(source.guardianName!);
    final tgtGuard = target.subject.guardianName == null
        ? ''
        : normaliseNameForComparison(target.subject.guardianName!);
    final String guardianSignal;
    if (srcGuard.isEmpty || tgtGuard.isEmpty) {
      guardianSignal = 'UNKNOWN';
    } else {
      final gSim = math.max(
        normalisedLevenshtein(srcGuard, tgtGuard),
        jaroWinkler(srcGuard, tgtGuard),
      );
      if (gSim >= 0.90) {
        guardianSignal = 'MATCH';
        reasons.add('Same guardian name');
      } else if (gSim >= 0.78) {
        guardianSignal = 'SIMILAR';
        reasons.add('Similar guardian name');
      } else {
        guardianSignal = 'MISMATCH';
        hasContradiction = true;
        reasons.add('Different guardian name (!)');
      }
    }

    // Contact signal
    final srcPhone = source.guardianContact == null
        ? ''
        : normaliseContact(source.guardianContact!);
    final tgtPhone = target.subject.guardianContact == null
        ? ''
        : normaliseContact(target.subject.guardianContact!);
    final String contactSignal;
    if (srcPhone.isEmpty || tgtPhone.isEmpty) {
      contactSignal = 'UNKNOWN';
    } else if (srcPhone == tgtPhone) {
      contactSignal = 'MATCH';
      reasons.add('Same contact number');
    } else {
      contactSignal = 'MISMATCH';
    }

    // AWC signal: prefer matching IDs, and fall back to format-normalised /
    // transliteration-folded raw names so un-reconciled duplicate IDs never
    // produce false "Different Anganwadi Centre" badges (e.g. TAKLI vs Takali).
    final String awcSignal;
    if (source.awcId != null &&
        target.subject.awcId != null &&
        source.awcId == target.subject.awcId) {
      awcSignal = 'SAME_AWC';
    } else if (source.awcNameRaw != null && target.subject.awcNameRaw != null) {
      final a = normaliseLocationForComparison(source.awcNameRaw!);
      final b = normaliseLocationForComparison(target.subject.awcNameRaw!);
      final exactAwc = a.isNotEmpty && a == b;
      final translitAwc = config.enableTransliterationFolding &&
          a.isNotEmpty &&
          foldTransliteration(a) == foldTransliteration(b);
      awcSignal = (exactAwc || translitAwc) ? 'SAME_AWC' : 'DIFF_AWC';
    } else if (source.awcId != null && target.subject.awcId != null) {
      awcSignal = 'DIFF_AWC';
    } else {
      awcSignal = 'UNKNOWN';
    }
    if (awcSignal == 'SAME_AWC') {
      reasons.add('Same Anganwadi Centre');
    } else if (awcSignal == 'DIFF_AWC') {
      reasons.add('Different Anganwadi Centre');
    }

    // Candidate gate: never flood reviewers with unrelated children.
    // Impossible match when both DOB and gender contradict.
    if (dobSignal == 'MISMATCH' && genderSignal == 'MISMATCH') return null;

    final sameDob = dobSignal == 'EXACT';
    final nearDob = dobSignal == 'TRANSPOSED' || dobSignal == 'CLOSE_DRIFT';
    final unknownDob = dobSignal == 'UNKNOWN';
    final sameContact = contactSignal == 'MATCH';

    final passesExactDobGate = sameDob &&
        (exactName ||
            translitMatch ||
            nameScore >= config.sameDobLowerNameFloor);
    final passesNearDobGate = nearDob &&
        (exactName ||
            translitMatch ||
            nameScore >= config.lowNameSimilarity);
    final passesUnknownDobGate =
        unknownDob && (exactName || translitMatch || nameScore >= 0.80);
    final passesMismatchDobGate = dobSignal == 'MISMATCH' &&
        (exactName ||
            translitMatch ||
            bestLevSim >= config.highNameSimilarity);
    final passesPhoneGate = sameContact && nameScore >= 0.55;
    if (!passesExactDobGate &&
        !passesNearDobGate &&
        !passesUnknownDobGate &&
        !passesMismatchDobGate &&
        !passesPhoneGate) {
      return null;
    }

    // Composite weighted score (UNKNOWN contributes 0 — never free points!).
    var score = nameScore * 0.35 + bestTokenSim * 0.15;
    if (translitMatch) score += 0.05;
    if (dobSignal == 'EXACT') {
      score += 0.25;
    } else if (dobSignal == 'TRANSPOSED' || dobSignal == 'CLOSE_DRIFT') {
      score += 0.12;
    } else if (dobSignal == 'MISMATCH') {
      score -= 0.20;
    }
    if (genderSignal == 'MATCH') {
      score += 0.08;
    } else if (genderSignal == 'MISMATCH') {
      score -= 0.20;
    }
    if (guardianSignal == 'MATCH') {
      score += 0.07;
    } else if (guardianSignal == 'SIMILAR') {
      score += 0.04;
    } else if (guardianSignal == 'MISMATCH') {
      score -= 0.08;
    }
    if (awcSignal == 'SAME_AWC') score += 0.05;
    if (sameContact) score += 0.12;
    final composite = score.clamp(0.0, 1.0);

    // Explainable confidence tier (strictly review priority — NEVER auto-merge).
    final strongCorroboration = sameDob ||
        sameContact ||
        (awcSignal == 'SAME_AWC' &&
            genderSignal == 'MATCH' &&
            (guardianSignal == 'MATCH' || guardianSignal == 'SIMILAR'));

    final DuplicateConfidenceTier tier;
    if (!hasContradiction &&
        (exactName || nameScore >= config.highNameSimilarity || translitMatch) &&
        strongCorroboration) {
      tier = DuplicateConfidenceTier.high;
    } else if (!hasContradiction &&
        ((nameScore >= config.mediumNameSimilarity &&
                (awcSignal == 'SAME_AWC' || genderSignal == 'MATCH')) ||
            exactName ||
            (sameDob &&
                awcSignal == 'SAME_AWC' &&
                nameScore >= config.sameDobLowerNameFloor))) {
      tier = DuplicateConfidenceTier.medium;
    } else {
      tier = DuplicateConfidenceTier.low;
    }

    return DuplicateCandidateResult(
      target: target,
      tier: tier,
      compositeScore: composite,
      nameSimilarity: bestLevSim,
      tokenSimilarity: bestTokenSim,
      reasons: reasons,
      hasContradiction: hasContradiction,
      signalBreakdown: {
        'exactName': exactName,
        'charSimilarity': double.parse(bestLevSim.toStringAsFixed(3)),
        'jaroWinkler': double.parse(bestJwSim.toStringAsFixed(3)),
        'tokenSimilarity': double.parse(bestTokenSim.toStringAsFixed(3)),
        'transliterationMatch': translitMatch,
        'dob': dobSignal,
        'gender': genderSignal,
        'guardian': guardianSignal,
        'contact': contactSignal,
        'awc': awcSignal,
      },
    );
  }

  String _compareDob(DateTime? a, DateTime? b) {
    if (a == null || b == null) return 'UNKNOWN';
    if (a.year == b.year && a.month == b.month && a.day == b.day) {
      return 'EXACT';
    }
    // Check day-month swap (common Excel MDY/DMY hazard!).
    if (a.year == b.year && a.month == b.day && a.day == b.month) {
      return 'TRANSPOSED';
    }
    // Check minor 1-3 day drift (observed in real workbook e.g. 29 Nov vs 1 Dec).
    final diffDays = a.difference(b).inDays.abs();
    if (diffDays <= 3) return 'CLOSE_DRIFT';
    return 'MISMATCH';
  }
}

/// Cautious auxiliary transliteration folding tailored to observed Marathi/Hindi
/// Romanisations (`w<->v`, `sh<->s`, `aa<->a`, `ee<->i`, `oo<->u`, `are<->re`).
String foldTransliteration(String normalised) {
  return normalised
      .replaceAll('sh', 's')
      .replaceAll('ph', 'f')
      .replaceAll('w', 'v')
      .replaceAll('aa', 'a')
      .replaceAll('ee', 'i')
      .replaceAll('oo', 'u')
      .replaceAll('are', 're');
}

int levenshteinDistance(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final curr = List<int>.filled(b.length + 1, 0);
    curr[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      curr[j] = math.min(
        math.min(prev[j] + 1, curr[j - 1] + 1),
        prev[j - 1] + cost,
      );
    }
    prev = curr;
  }
  return prev[b.length];
}

double normalisedLevenshtein(String a, String b) {
  final maxLen = math.max(a.length, b.length);
  if (maxLen == 0) return 1.0;
  return 1.0 - (levenshteinDistance(a, b) / maxLen);
}

double jaroWinkler(String a, String b) {
  if (a == b) return 1.0;
  if (a.isEmpty || b.isEmpty) return 0.0;

  final matchDistance = math.max((math.max(a.length, b.length) ~/ 2) - 1, 0);
  final aMatches = List<bool>.filled(a.length, false);
  final bMatches = List<bool>.filled(b.length, false);

  var matches = 0;
  for (var i = 0; i < a.length; i++) {
    final start = math.max(0, i - matchDistance);
    final end = math.min(i + matchDistance + 1, b.length);
    for (var j = start; j < end; j++) {
      if (bMatches[j] || a.codeUnitAt(i) != b.codeUnitAt(j)) continue;
      aMatches[i] = true;
      bMatches[j] = true;
      matches++;
      break;
    }
  }
  if (matches == 0) return 0.0;

  var t = 0;
  var k = 0;
  for (var i = 0; i < a.length; i++) {
    if (!aMatches[i]) continue;
    while (!bMatches[k]) {
      k++;
    }
    if (a.codeUnitAt(i) != b.codeUnitAt(k)) t++;
    k++;
  }

  final m = matches.toDouble();
  final jaro = ((m / a.length) + (m / b.length) + ((m - t / 2.0) / m)) / 3.0;

  var prefix = 0;
  final maxPrefix = math.min(4, math.min(a.length, b.length));
  for (var i = 0; i < maxPrefix; i++) {
    if (a.codeUnitAt(i) == b.codeUnitAt(i)) {
      prefix++;
    } else {
      break;
    }
  }
  return jaro + prefix * 0.1 * (1.0 - jaro);
}

/// Token-sort similarity using pure token Jaccard: handles reordered name
/// parts (`Patil Lucky` vs `Lucky Patil`) without inflating unrelated pairs
/// that merely share a surname or common characters.
double tokenSimilarity(String normA, String normB) {
  final tokensA = normA.split(' ').where((t) => t.isNotEmpty).toList()..sort();
  final tokensB = normB.split(' ').where((t) => t.isNotEmpty).toList()..sort();
  if (tokensA.isEmpty || tokensB.isEmpty) return 0.0;
  final sortedA = tokensA.join(' ');
  final sortedB = tokensB.join(' ');
  if (sortedA == sortedB) return 1.0;

  final setA = tokensA.toSet();
  final setB = tokensB.toSet();
  final intersection = setA.intersection(setB).length;
  final union = setA.union(setB).length;
  return union == 0 ? 0.0 : intersection / union;
}

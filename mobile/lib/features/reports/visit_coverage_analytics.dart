import '../../core/database/app_database.dart';
import '../../shared/domain/nutritrack_enums.dart';

/// Derived visit-coverage cohort state for each child (STRICTLY ANALYTICAL —
/// never fabricates fake `NORMAL` clinical `screening_records` rows).
enum ChildCohortStatus {
  repeated('REPEATED', 'Repeated (V1 & V2)'),
  inferredHealthy('INFERRED_HEALTHY', 'Inferred healthy · V2 Visited (SAM & MAM Screened)'),
  pendingUnvisitedAwc('PENDING_AWC_UNVISITED', 'Pending (AWC not visited in V2)'),
  newInV2V1Visited('NEW_V2_V1_VISITED', 'New in V2 (healthy/absent in V1)'),
  newInV2V1NotVisited('NEW_V2_V1_UNVISITED', 'New in V2 (AWC unvisited in V1)'),
  other('OTHER', 'Other / not screened');

  const ChildCohortStatus(this.code, this.label);
  final String code;
  final String label;
}

class AwcVisitCoverageStats {
  const AwcVisitCoverageStats({
    required this.location,
    required this.v1Visited,
    required this.v2Visited,
    required this.v1Total,
    required this.v1Sam,
    required this.v1Mam,
    required this.v1Normal,
    required this.v2Total,
    required this.v2Sam,
    required this.v2Mam,
    required this.v2Normal,
    required this.repeatedCount,
    required this.inferredHealthyCount,
    required this.pendingUnvisitedCount,
    required this.newInV2HealthyOrAbsentV1,
    required this.newInV2AwcUnvisitedV1,
    required this.v1Months,
    required this.v2Months,
  });

  final Location location;
  final bool v1Visited;
  final bool v2Visited;
  final int v1Total;
  final int v1Sam;
  final int v1Mam;
  final int v1Normal;
  final int v2Total;
  final int v2Sam;
  final int v2Mam;
  final int v2Normal;
  final int repeatedCount;
  final int inferredHealthyCount;
  final int pendingUnvisitedCount;
  final int newInV2HealthyOrAbsentV1;
  final int newInV2AwcUnvisitedV1;
  final List<String> v1Months;
  final List<String> v2Months;

  int get newInV2Total => newInV2HealthyOrAbsentV1 + newInV2AwcUnvisitedV1;
  int get uniqueChildrenInYear => v1Total + newInV2Total;
  bool get bothVisited => v1Visited && v2Visited;
}

class ChildCohortRow {
  const ChildCohortRow({
    required this.childId,
    required this.permanentChildId,
    required this.displayName,
    required this.gender,
    required this.awcId,
    required this.awcName,
    required this.subcenterName,
    required this.phcName,
    required this.blockName,
    required this.v1Classification,
    required this.v1MonthLabel,
    required this.v1MonthKey,
    required this.v2Classification,
    required this.v2MonthLabel,
    required this.v2MonthKey,
    required this.cohortStatus,
    required this.inferredTransitionCode,
    required this.inferredTransitionLabel,
  });

  final String childId;
  final String permanentChildId;
  /// In-app display only — NEVER exported to CSV or XLSX (zero-PII exports).
  final String displayName;
  final String gender;
  final String awcId;
  final String awcName;
  final String subcenterName;
  final String phcName;
  final String blockName;
  final NutritionalClassification? v1Classification;
  final String? v1MonthLabel;
  final String? v1MonthKey;
  final NutritionalClassification? v2Classification;
  final String? v2MonthLabel;
  final String? v2MonthKey;
  final ChildCohortStatus cohortStatus;
  final String inferredTransitionCode;
  final String inferredTransitionLabel;
}

class CohortSummaryTotals {
  const CohortSummaryTotals({
    required this.totalAwcs,
    required this.awcsVisitedV1,
    required this.awcsVisitedV2,
    required this.awcsVisitedBoth,
    required this.awcsPendingV2,
    required this.awcsNeverVisited,
    required this.repeatedTotal,
    required this.inferredHealthyFromSam,
    required this.inferredHealthyFromMam,
    required this.pendingFromSam,
    required this.pendingFromMam,
    required this.newInV2HealthyOrAbsentV1,
    required this.newInV2AwcUnvisitedV1,
    required this.inferredTransitionCounts,
  });

  final int totalAwcs;
  final int awcsVisitedV1;
  final int awcsVisitedV2;
  final int awcsVisitedBoth;
  final int awcsPendingV2;
  final int awcsNeverVisited;
  final int repeatedTotal;
  final int inferredHealthyFromSam;
  final int inferredHealthyFromMam;
  final int pendingFromSam;
  final int pendingFromMam;
  final int newInV2HealthyOrAbsentV1;
  final int newInV2AwcUnvisitedV1;
  final Map<String, int> inferredTransitionCounts;

  int get inferredHealthyTotal =>
      inferredHealthyFromSam + inferredHealthyFromMam;
  int get pendingUnvisitedTotal => pendingFromSam + pendingFromMam;
  int get newInV2Total => newInV2HealthyOrAbsentV1 + newInV2AwcUnvisitedV1;
}

class MonthlyVisitBreakdown {
  const MonthlyVisitBreakdown({
    required this.monthKey,
    required this.monthLabel,
    required this.visitType,
    required this.awcsVisitedCount,
    required this.screeningRecordsCount,
    required this.samCount,
    required this.mamCount,
    required this.normalCount,
    required this.improvedCount,
    required this.deterioratedCount,
    required this.unchangedCount,
    required this.newInV2Count,
    required this.avgWeightKg,
    required this.avgHeightCm,
    required this.avgMuacCm,
  });

  final String monthKey;
  final String monthLabel;
  final String visitType;
  final int awcsVisitedCount;
  final int screeningRecordsCount;
  final int samCount;
  final int mamCount;
  final int normalCount;
  final int improvedCount;
  final int deterioratedCount;
  final int unchangedCount;
  final int newInV2Count;
  final double? avgWeightKg;
  final double? avgHeightCm;
  final double? avgMuacCm;
}

class VisitCoverageSnapshot {
  const VisitCoverageSnapshot({
    required this.totals,
    required this.awcStats,
    required this.childRows,
    required this.monthly,
  });

  final CohortSummaryTotals totals;
  final List<AwcVisitCoverageStats> awcStats;
  final List<ChildCohortRow> childRows;
  final List<MonthlyVisitBreakdown> monthly;
}

const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String monthKeyOf(DateTime dt) =>
    '${dt.year}-${dt.month.toString().padLeft(2, '0')}';

String monthLabelOf(DateTime dt) => '${_monthNames[dt.month - 1]} ${dt.year}';

/// Single source of truth for:
/// - Visit-wise AWC coverage (`visited` iff >=1 SAM/MAM screening in that cycle)
/// - Inferred cohort states (Inferred Healthy vs Pending vs New in V2)
/// - Monthly tracking & transition counts
///
/// IMPORTANT: Never modifies `screening_records` or fabricates `NORMAL` rows.
VisitCoverageSnapshot computeVisitCoverage({
  required List<Location> allLocations,
  required List<Child> activeChildren,
  required List<ScreeningRecord> yearScreenings,
  required List<StatusTransition> allTransitions,
}) {
  final locById = {for (final l in allLocations) l.id: l};
  final awcLocations = allLocations
      .where((l) => l.type == LocationType.awc.code && l.isActive)
      .toList()
    ..sort((a, b) => a.name.compareTo(b.name));

  String ancestorName(String awcId, LocationType type) {
    var cur = locById[awcId];
    var guard = 0;
    while (cur != null && guard < 8) {
      if (cur.type == type.code) return cur.name;
      cur = cur.parentId == null ? null : locById[cur.parentId];
      guard++;
    }
    return '—';
  }

  final childIds = {for (final c in activeChildren) c.id};
  final scopedScreenings = yearScreenings
      .where((s) => !s.isSuperseded && childIds.contains(s.childId))
      .toList()
    ..sort((a, b) {
      final dCmp = b.screeningDate.compareTo(a.screeningDate);
      if (dCmp != 0) return dCmp;
      return b.createdAt.compareTo(a.createdAt);
    });

  // 1. Determine which AWCs were visited in V1 and/or V2 (>=1 screening row).
  final v1VisitedAwcs = <String>{};
  final v2VisitedAwcs = <String>{};
  final v1MonthsByAwc = <String, Map<String, String>>{};
  final v2MonthsByAwc = <String, Map<String, String>>{};

  final latestV1ByChild = <String, ScreeningRecord>{};
  final latestV2ByChild = <String, ScreeningRecord>{};

  for (final s in scopedScreenings) {
    final mk = monthKeyOf(s.screeningDate);
    final ml = s.screeningMonthLabel ?? monthLabelOf(s.screeningDate);
    if (s.visitType == ScreeningCycleType.visit1.code) {
      v1VisitedAwcs.add(s.awcId);
      v1MonthsByAwc.putIfAbsent(s.awcId, () => {})[mk] = ml;
      latestV1ByChild.putIfAbsent(s.childId, () => s);
    } else if (s.visitType == ScreeningCycleType.visit2.code) {
      v2VisitedAwcs.add(s.awcId);
      v2MonthsByAwc.putIfAbsent(s.awcId, () => {})[mk] = ml;
      latestV2ByChild.putIfAbsent(s.childId, () => s);
    }
  }

  // 2. Classify every child into an explicit derived cohort state.
  final childRows = <ChildCohortRow>[];
  final inferredCounts = <String, int>{};

  // Per-AWC counters
  final v1SamByAwc = <String, int>{};
  final v1MamByAwc = <String, int>{};
  final v1NormByAwc = <String, int>{};
  final v2SamByAwc = <String, int>{};
  final v2MamByAwc = <String, int>{};
  final v2NormByAwc = <String, int>{};
  final repeatedByAwc = <String, int>{};
  final infHealthyByAwc = <String, int>{};
  final pendingByAwc = <String, int>{};
  final newV2V1VisitedByAwc = <String, int>{};
  final newV2V1UnvisitedByAwc = <String, int>{};

  var repeatedTotal = 0;
  var infHealthyFromSam = 0;
  var infHealthyFromMam = 0;
  var pendingFromSam = 0;
  var pendingFromMam = 0;
  var newV2HealthyTotal = 0;
  var newV2UnvisitedTotal = 0;

  final newV2ChildIds = <String>{};

  for (final child in activeChildren) {
    final s1 = latestV1ByChild[child.id];
    final s2 = latestV2ByChild[child.id];
    final c1 = s1 == null
        ? null
        : NutritionalClassification.fromCode(s1.classification);
    final c2 = s2 == null
        ? null
        : NutritionalClassification.fromCode(s2.classification);

    if (s1 != null) {
      switch (c1!) {
        case NutritionalClassification.sam:
          v1SamByAwc[s1.awcId] = (v1SamByAwc[s1.awcId] ?? 0) + 1;
        case NutritionalClassification.mam:
          v1MamByAwc[s1.awcId] = (v1MamByAwc[s1.awcId] ?? 0) + 1;
        case NutritionalClassification.normal:
          v1NormByAwc[s1.awcId] = (v1NormByAwc[s1.awcId] ?? 0) + 1;
        case NutritionalClassification.notAssessed:
          break;
      }
    }
    if (s2 != null) {
      switch (c2!) {
        case NutritionalClassification.sam:
          v2SamByAwc[s2.awcId] = (v2SamByAwc[s2.awcId] ?? 0) + 1;
        case NutritionalClassification.mam:
          v2MamByAwc[s2.awcId] = (v2MamByAwc[s2.awcId] ?? 0) + 1;
        case NutritionalClassification.normal:
          v2NormByAwc[s2.awcId] = (v2NormByAwc[s2.awcId] ?? 0) + 1;
        case NutritionalClassification.notAssessed:
          break;
      }
    }

    final ChildCohortStatus status;
    final String trCode;
    final String trLabel;
    final primaryAwcId = s2?.awcId ?? s1?.awcId ?? child.currentAwcId;

    if (s1 != null && s2 != null) {
      status = ChildCohortStatus.repeated;
      repeatedTotal++;
      repeatedByAwc[s1.awcId] = (repeatedByAwc[s1.awcId] ?? 0) + 1;
      trCode = '${c1!.code}_TO_${c2!.code}';
      trLabel = '${c1.code} → ${c2.code}';
    } else if (s1 != null && s2 == null) {
      final isV1AtRisk = c1 == NutritionalClassification.sam ||
          c1 == NutritionalClassification.mam;
      final v2Visited = v2VisitedAwcs.contains(s1.awcId);
      if (isV1AtRisk && v2Visited) {
        status = ChildCohortStatus.inferredHealthy;
        infHealthyByAwc[s1.awcId] = (infHealthyByAwc[s1.awcId] ?? 0) + 1;
        if (c1 == NutritionalClassification.sam) {
          infHealthyFromSam++;
          trCode = 'SAM_TO_INFERRED_HEALTHY';
          trLabel = 'SAM → Inferred healthy';
        } else {
          infHealthyFromMam++;
          trCode = 'MAM_TO_INFERRED_HEALTHY';
          trLabel = 'MAM → Inferred healthy';
        }
      } else if (isV1AtRisk && !v2Visited) {
        status = ChildCohortStatus.pendingUnvisitedAwc;
        pendingByAwc[s1.awcId] = (pendingByAwc[s1.awcId] ?? 0) + 1;
        if (c1 == NutritionalClassification.sam) {
          pendingFromSam++;
          trCode = 'SAM_PENDING_AWC_UNVISITED';
          trLabel = 'SAM → Pending (V2 not visited)';
        } else {
          pendingFromMam++;
          trCode = 'MAM_PENDING_AWC_UNVISITED';
          trLabel = 'MAM → Pending (V2 not visited)';
        }
      } else {
        status = ChildCohortStatus.other;
        trCode = 'V1_ONLY_OTHER';
        trLabel = '${c1!.code} (V1 only)';
      }
    } else if (s1 == null && s2 != null) {
      newV2ChildIds.add(child.id);
      if (v1VisitedAwcs.contains(s2.awcId)) {
        status = ChildCohortStatus.newInV2V1Visited;
        newV2HealthyTotal++;
        newV2V1VisitedByAwc[s2.awcId] =
            (newV2V1VisitedByAwc[s2.awcId] ?? 0) + 1;
        trCode = 'NEW_V2_FROM_V1_VISITED';
        trLabel = 'New in V2 (healthy/absent in V1)';
      } else {
        status = ChildCohortStatus.newInV2V1NotVisited;
        newV2UnvisitedTotal++;
        newV2V1UnvisitedByAwc[s2.awcId] =
            (newV2V1UnvisitedByAwc[s2.awcId] ?? 0) + 1;
        trCode = 'NEW_V2_V1_UNVISITED';
        trLabel = 'New in V2 (V1 not visited)';
      }
    } else {
      status = ChildCohortStatus.other;
      trCode = 'NOT_SCREENED';
      trLabel = 'Not screened yet';
    }

    inferredCounts[trCode] = (inferredCounts[trCode] ?? 0) + 1;

    childRows.add(
      ChildCohortRow(
        childId: child.id,
        permanentChildId: child.permanentChildId,
        displayName: child.displayName,
        gender: child.gender,
        awcId: primaryAwcId,
        awcName: locById[primaryAwcId]?.name ?? 'Unknown AWC',
        subcenterName: ancestorName(primaryAwcId, LocationType.subcenter),
        phcName: ancestorName(primaryAwcId, LocationType.phc),
        blockName: ancestorName(primaryAwcId, LocationType.block),
        v1Classification: c1,
        v1MonthLabel:
            s1 == null ? null : (s1.screeningMonthLabel ?? monthLabelOf(s1.screeningDate)),
        v1MonthKey: s1 == null ? null : monthKeyOf(s1.screeningDate),
        v2Classification: c2,
        v2MonthLabel:
            s2 == null ? null : (s2.screeningMonthLabel ?? monthLabelOf(s2.screeningDate)),
        v2MonthKey: s2 == null ? null : monthKeyOf(s2.screeningDate),
        cohortStatus: status,
        inferredTransitionCode: trCode,
        inferredTransitionLabel: trLabel,
      ),
    );
  }

  // 3. Build per-AWC stats for all active AWCs (140 canonical centres).
  final awcStats = <AwcVisitCoverageStats>[];
  var visitedV1Count = 0;
  var visitedV2Count = 0;
  var visitedBothCount = 0;
  var pendingAwcCount = 0;
  var neverVisitedCount = 0;

  for (final awc in awcLocations) {
    final v1v = v1VisitedAwcs.contains(awc.id);
    final v2v = v2VisitedAwcs.contains(awc.id);
    if (v1v) visitedV1Count++;
    if (v2v) visitedV2Count++;
    if (v1v && v2v) visitedBothCount++;
    if (v1v && !v2v) pendingAwcCount++;
    if (!v1v && !v2v) neverVisitedCount++;

    final v1s = v1SamByAwc[awc.id] ?? 0;
    final v1m = v1MamByAwc[awc.id] ?? 0;
    final v1n = v1NormByAwc[awc.id] ?? 0;
    final v2s = v2SamByAwc[awc.id] ?? 0;
    final v2m = v2MamByAwc[awc.id] ?? 0;
    final v2n = v2NormByAwc[awc.id] ?? 0;

    final m1Map = v1MonthsByAwc[awc.id] ?? const {};
    final m2Map = v2MonthsByAwc[awc.id] ?? const {};
    final m1Keys = m1Map.keys.toList()..sort();
    final m2Keys = m2Map.keys.toList()..sort();

    awcStats.add(
      AwcVisitCoverageStats(
        location: awc,
        v1Visited: v1v,
        v2Visited: v2v,
        v1Total: v1s + v1m + v1n,
        v1Sam: v1s,
        v1Mam: v1m,
        v1Normal: v1n,
        v2Total: v2s + v2m + v2n,
        v2Sam: v2s,
        v2Mam: v2m,
        v2Normal: v2n,
        repeatedCount: repeatedByAwc[awc.id] ?? 0,
        inferredHealthyCount: infHealthyByAwc[awc.id] ?? 0,
        pendingUnvisitedCount: pendingByAwc[awc.id] ?? 0,
        newInV2HealthyOrAbsentV1: newV2V1VisitedByAwc[awc.id] ?? 0,
        newInV2AwcUnvisitedV1: newV2V1UnvisitedByAwc[awc.id] ?? 0,
        v1Months: [for (final k in m1Keys) m1Map[k]!],
        v2Months: [for (final k in m2Keys) m2Map[k]!],
      ),
    );
  }

  // 4. Monthly breakdown across all screenings in scope.
  final transitionByScreening = {
    for (final t in allTransitions) t.currentScreeningId: t,
  };
  final byMonth = <String, List<ScreeningRecord>>{};
  for (final s in scopedScreenings) {
    final mk = monthKeyOf(s.screeningDate);
    byMonth.putIfAbsent(mk, () => []).add(s);
  }
  final monthKeys = byMonth.keys.toList()..sort();
  final monthly = <MonthlyVisitBreakdown>[];
  for (final mk in monthKeys) {
    final rows = byMonth[mk]!;
    final awcsSet = {for (final r in rows) r.awcId};
    var sam = 0, mam = 0, normal = 0;
    var imp = 0, det = 0, unc = 0, newV2 = 0;
    final seenNew = <String>{};
    for (final r in rows) {
      switch (NutritionalClassification.fromCode(r.classification)) {
        case NutritionalClassification.sam:
          sam++;
        case NutritionalClassification.mam:
          mam++;
        case NutritionalClassification.normal:
          normal++;
        case NutritionalClassification.notAssessed:
          break;
      }
      final tr = transitionByScreening[r.id];
      if (tr != null) {
        switch (StatusTransitionCategory.fromCode(tr.transitionCategory)) {
          case StatusTransitionCategory.improved:
            imp++;
          case StatusTransitionCategory.deteriorated:
            det++;
          case StatusTransitionCategory.unchanged:
            unc++;
          case StatusTransitionCategory.nonComparable:
            break;
        }
      }
      if (r.visitType == ScreeningCycleType.visit2.code &&
          newV2ChildIds.contains(r.childId) &&
          seenNew.add(r.childId)) {
        newV2++;
      }
    }
    double? avg(Iterable<double?> vals) {
      final clean = vals.whereType<double>().toList();
      if (clean.isEmpty) return null;
      return clean.reduce((a, b) => a + b) / clean.length;
    }

    final firstDate = rows.first.screeningDate;
    final visitType = (firstDate.month >= 4 && firstDate.month <= 9)
        ? ScreeningCycleType.visit1.code
        : ScreeningCycleType.visit2.code;

    monthly.add(
      MonthlyVisitBreakdown(
        monthKey: mk,
        monthLabel: monthLabelOf(firstDate),
        visitType: visitType,
        awcsVisitedCount: awcsSet.length,
        screeningRecordsCount: rows.length,
        samCount: sam,
        mamCount: mam,
        normalCount: normal,
        improvedCount: imp,
        deterioratedCount: det,
        unchangedCount: unc,
        newInV2Count: newV2,
        avgWeightKg: avg(rows.map((r) => r.weightKg)),
        avgHeightCm: avg(rows.map((r) => r.heightCm)),
        avgMuacCm: avg(rows.map((r) => r.muacCm)),
      ),
    );
  }

  return VisitCoverageSnapshot(
    totals: CohortSummaryTotals(
      totalAwcs: awcLocations.length,
      awcsVisitedV1: visitedV1Count,
      awcsVisitedV2: visitedV2Count,
      awcsVisitedBoth: visitedBothCount,
      awcsPendingV2: pendingAwcCount,
      awcsNeverVisited: neverVisitedCount,
      repeatedTotal: repeatedTotal,
      inferredHealthyFromSam: infHealthyFromSam,
      inferredHealthyFromMam: infHealthyFromMam,
      pendingFromSam: pendingFromSam,
      pendingFromMam: pendingFromMam,
      newInV2HealthyOrAbsentV1: newV2HealthyTotal,
      newInV2AwcUnvisitedV1: newV2UnvisitedTotal,
      inferredTransitionCounts: inferredCounts,
    ),
    awcStats: awcStats,
    childRows: childRows,
    monthly: monthly,
  );
}

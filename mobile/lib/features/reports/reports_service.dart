import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/database/app_database.dart';
import '../../core/utils/transition_engine.dart';
import '../../shared/domain/nutritrack_enums.dart';
import '../../shared/models/child_registry_models.dart';
import '../../shared/state/app_providers.dart';
import 'csv_export_helper.dart';
import 'visit_coverage_analytics.dart';
import 'xlsx_exporter.dart';

const _uuid = Uuid();

class LiveReportFilter {
  const LiveReportFilter({
    this.screeningYear = '2026-27',
    this.visit = 'VISIT_2',
    this.monthKey,
    this.awcId,
    this.groupBy = 'AWC', // AWC | SUBCENTER | PHC | BLOCK
    this.awcVisitFilter = 'ALL', // ALL | V1_VISITED | V2_VISITED | BOTH_VISITED | PENDING_V2 | NEVER_VISITED
    this.cohortFilter, // ChildCohortStatus.code
    this.classificationFilter, // SAM | MAM | NORMAL | NOT_ASSESSED
    this.genderFilter, // MALE | FEMALE
    this.transitionCategoryFilter, // IMPROVED | DETERIORATED | UNCHANGED | INFERRED_HEALTHY | NON_COMPARABLE
  });

  final String screeningYear;
  final String visit; // VISIT_1 | VISIT_2 | ALL
  final String? monthKey; // e.g. '2026-10'
  final String? awcId;
  final String groupBy;
  final String awcVisitFilter;
  final String? cohortFilter;
  final String? classificationFilter;
  final String? genderFilter;
  final String? transitionCategoryFilter;

  String get visitLabel => switch (visit) {
        'VISIT_1' => 'Visit 1',
        'VISIT_2' => 'Visit 2',
        _ => 'All visits',
      };

  String get cycleId => switch (visit) {
        'VISIT_1' => 'cyc-$screeningYear-v1',
        _ => 'cyc-$screeningYear-v2',
      };

  int get advancedFilterCount {
    var n = 0;
    if (monthKey != null) n++;
    if (awcVisitFilter != 'ALL') n++;
    if (cohortFilter != null) n++;
    if (classificationFilter != null) n++;
    if (genderFilter != null) n++;
    if (transitionCategoryFilter != null) n++;
    return n;
  }

  LiveReportFilter copyWith({
    String? screeningYear,
    String? visit,
    String? monthKey,
    bool clearMonth = false,
    String? awcId,
    bool clearAwc = false,
    String? groupBy,
    String? awcVisitFilter,
    String? cohortFilter,
    bool clearCohort = false,
    String? classificationFilter,
    bool clearClassification = false,
    String? genderFilter,
    bool clearGender = false,
    String? transitionCategoryFilter,
    bool clearTransition = false,
  }) {
    return LiveReportFilter(
      screeningYear: screeningYear ?? this.screeningYear,
      visit: visit ?? this.visit,
      monthKey: clearMonth ? null : (monthKey ?? this.monthKey),
      awcId: clearAwc ? null : (awcId ?? this.awcId),
      groupBy: groupBy ?? this.groupBy,
      awcVisitFilter: awcVisitFilter ?? this.awcVisitFilter,
      cohortFilter: clearCohort ? null : (cohortFilter ?? this.cohortFilter),
      classificationFilter: clearClassification
          ? null
          : (classificationFilter ?? this.classificationFilter),
      genderFilter: clearGender ? null : (genderFilter ?? this.genderFilter),
      transitionCategoryFilter: clearTransition
          ? null
          : (transitionCategoryFilter ?? this.transitionCategoryFilter),
    );
  }
}

class VisitDistribution {
  const VisitDistribution({
    required this.sam,
    required this.mam,
    required this.normal,
    required this.notAssessed,
    required this.screeningRecordsCount,
  });

  final int sam;
  final int mam;
  final int normal;
  final int notAssessed;
  final int screeningRecordsCount;

  int get uniqueChildren => sam + mam + normal + notAssessed;
}

class ReportOutcomeCounts {
  const ReportOutcomeCounts({
    required this.completed,
    required this.pending,
    required this.notAvailable,
    required this.notFound,
    required this.transferred,
    required this.notConducted,
  });

  final int completed;
  final int pending;
  final int notAvailable;
  final int notFound;
  final int transferred;
  final int notConducted;
}

class LocationGroupSummary {
  const LocationGroupSummary({
    required this.groupId,
    required this.label,
    required this.subtitle,
    required this.isAwc,
    required this.uniqueChildren,
    required this.sam,
    required this.mam,
    required this.normal,
    required this.notAssessed,
  });

  final String groupId;
  final String label;
  final String subtitle;
  final bool isAwc;
  final int uniqueChildren;
  final int sam;
  final int mam;
  final int normal;
  final int notAssessed;
}

class MonthlyTrendPoint {
  const MonthlyTrendPoint({
    required this.monthLabel,
    required this.sortKey,
    required this.avgWeightKg,
    required this.avgHeightCm,
    required this.avgMuacCm,
    required this.screeningRecordsCount,
  });

  final String monthLabel;
  final String sortKey;
  final double? avgWeightKg;
  final double? avgHeightCm;
  final double? avgMuacCm;
  final int screeningRecordsCount;
}

class LiveReportSnapshot {
  const LiveReportSnapshot({
    required this.filter,
    required this.uniqueChildren,
    required this.totalActiveScreenings,
    required this.visit1,
    required this.visit2,
    required this.selectedDistribution,
    required this.transitionMatrix,
    required this.outcomes,
    required this.groups,
    required this.trends,
    required this.coverage,
    required this.availableMonths,
  });

  final LiveReportFilter filter;
  final int uniqueChildren;
  final int totalActiveScreenings;
  final VisitDistribution visit1;
  final VisitDistribution visit2;
  final VisitDistribution selectedDistribution;
  final TransitionMatrixSummary transitionMatrix;
  final ReportOutcomeCounts outcomes;
  final List<LocationGroupSummary> groups;
  final List<MonthlyTrendPoint> trends;
  final VisitCoverageSnapshot coverage;
  final List<({String key, String label})> availableMonths;
}

class ReportsQueryService {
  ReportsQueryService({required this.db, required this.deviceId});

  final AppDatabase db;
  final String deviceId;

  Future<VisitCoverageSnapshot> buildCoverageSnapshot({
    String screeningYear = '2026-27',
  }) async {
    final allLocs = await db.select(db.locations).get();
    final allChildren = await (db.select(db.children)
          ..where((c) => c.mergedIntoChildId.isNull() & c.isArchived.equals(false)))
        .get();
    final allActiveScreenings = await (db.select(db.screeningRecords)
          ..where((s) => s.isSuperseded.equals(false)))
        .get();
    final yearScreenings = screeningYear == 'ALL'
        ? allActiveScreenings
        : allActiveScreenings
            .where((s) => s.screeningYear == screeningYear)
            .toList();
    final allTransitions = await db.select(db.statusTransitions).get();

    return computeVisitCoverage(
      allLocations: allLocs,
      activeChildren: allChildren,
      yearScreenings: yearScreenings,
      allTransitions: allTransitions,
    );
  }

  Future<LiveReportSnapshot> buildSnapshot(LiveReportFilter filter) async {
    final allLocs = await db.select(db.locations).get();
    final locById = {for (final l in allLocs) l.id: l};

    final allChildren = await (db.select(db.children)
          ..where((c) => c.mergedIntoChildId.isNull() & c.isArchived.equals(false)))
        .get();

    final allActiveScreenings = await (db.select(db.screeningRecords)
          ..where((s) => s.isSuperseded.equals(false))
          ..orderBy([
            (s) => OrderingTerm.desc(s.screeningDate),
            (s) => OrderingTerm.desc(s.createdAt),
          ]))
        .get();
    final fullYearScreenings = allActiveScreenings
        .where((s) =>
            filter.screeningYear == 'ALL' ||
            s.screeningYear == filter.screeningYear)
        .toList();
    final allTransitions = await db.select(db.statusTransitions).get();

    // Collect available month chips across full year before applying month filter.
    final availMonthMap = <String, String>{};
    for (final s in fullYearScreenings) {
      final mk = monthKeyOf(s.screeningDate);
      availMonthMap[mk] = monthLabelOf(s.screeningDate);
    }
    final sortedMonthKeys = availMonthMap.keys.toList()..sort();
    final availableMonths = [
      for (final mk in sortedMonthKeys) (key: mk, label: availMonthMap[mk]!),
    ];

    // Compute full visit-coverage snapshot first so AWC visit statuses &
    // inferred healthy/pending/new cohorts reflect actual centre coverage.
    final fullCoverage = computeVisitCoverage(
      allLocations: allLocs,
      activeChildren: allChildren,
      yearScreenings: fullYearScreenings,
      allTransitions: allTransitions,
    );

    final allowedAwcIds = <String>{
      for (final a in fullCoverage.awcStats)
        if (_matchesAwcVisitFilter(a, filter.awcVisitFilter) &&
            (filter.awcId == null || a.location.id == filter.awcId))
          a.location.id,
    };

    final cohortByChild = {
      for (final r in fullCoverage.childRows) r.childId: r,
    };
    final transitionByChild = <String, Set<String>>{};
    final screeningById = {for (final s in fullYearScreenings) s.id: s};
    for (final t in allTransitions) {
      final s = screeningById[t.currentScreeningId];
      if (s != null) {
        transitionByChild.putIfAbsent(s.childId, () => {}).add(t.transitionCategory);
      }
    }

    // Apply all combinable child-level filters.
    final scopedChildren = allChildren.where((c) {
      if (filter.awcId != null && c.currentAwcId != filter.awcId) return false;
      if (filter.awcVisitFilter != 'ALL' &&
          !allowedAwcIds.contains(c.currentAwcId)) {
        return false;
      }
      if (filter.genderFilter != null && c.gender != filter.genderFilter) {
        return false;
      }
      final cr = cohortByChild[c.id];
      if (filter.cohortFilter != null &&
          cr?.cohortStatus.code != filter.cohortFilter) {
        return false;
      }
      if (filter.monthKey != null && cr != null) {
        final inMonth = cr.v1MonthKey == filter.monthKey ||
            cr.v2MonthKey == filter.monthKey;
        if (!inMonth) return false;
      }
      if (filter.transitionCategoryFilter != null) {
        if (filter.transitionCategoryFilter == 'INFERRED_HEALTHY') {
          if (cr?.cohortStatus != ChildCohortStatus.inferredHealthy) {
            return false;
          }
        } else {
          final cats = transitionByChild[c.id] ?? const {};
          if (!cats.contains(filter.transitionCategoryFilter)) return false;
        }
      }
      return true;
    }).toList();

    final scopedIds = {for (final c in scopedChildren) c.id};

    final yearScreenings = fullYearScreenings
        .where((s) =>
            (filter.awcId == null || s.awcId == filter.awcId) &&
            (filter.awcVisitFilter == 'ALL' ||
                allowedAwcIds.contains(s.awcId)) &&
            (filter.monthKey == null ||
                monthKeyOf(s.screeningDate) == filter.monthKey) &&
            scopedIds.contains(s.childId))
        .toList();

    // Optional classification filter narrows children to those with that class.
    final finalChildren = filter.classificationFilter == null
        ? scopedChildren
        : () {
            final latestByChild = <String, String>{};
            for (final s in yearScreenings) {
              if (filter.visit != 'ALL' && s.visitType != filter.visit) continue;
              latestByChild.putIfAbsent(s.childId, () => s.classification);
            }
            return scopedChildren.where((c) {
              final cls = latestByChild[c.id] ??
                  NutritionalClassification.notAssessed.code;
              return cls == filter.classificationFilter;
            }).toList();
          }();
    final finalIds = {for (final c in finalChildren) c.id};
    final finalScreenings =
        yearScreenings.where((s) => finalIds.contains(s.childId)).toList();

    final scopedCoverage = computeVisitCoverage(
      allLocations: allLocs,
      activeChildren: finalChildren,
      yearScreenings: finalScreenings,
      allTransitions: allTransitions,
    );

    final v1Dist = _distributionForVisit(
      finalChildren,
      finalScreenings,
      ScreeningCycleType.visit1.code,
    );
    final v2Dist = _distributionForVisit(
      finalChildren,
      finalScreenings,
      ScreeningCycleType.visit2.code,
    );
    final selectedDist = switch (filter.visit) {
      'VISIT_1' => v1Dist,
      'VISIT_2' => v2Dist,
      _ => _distributionForVisit(finalChildren, finalScreenings, null),
    };

    // Build 3x3 transition matrix strictly over screening records in scope.
    final scopedScreeningIds = finalScreenings
        .where((s) => filter.visit == 'ALL' || s.visitType == filter.visit)
        .map((s) => s.id)
        .toSet();
    final counts = <String, int>{};
    var improved = 0;
    var deteriorated = 0;
    var unchanged = 0;
    var nonComparable = 0;
    for (final t in allTransitions) {
      if (!scopedScreeningIds.contains(t.currentScreeningId)) continue;
      final cat = StatusTransitionCategory.fromCode(t.transitionCategory);
      switch (cat) {
        case StatusTransitionCategory.improved:
          improved++;
          counts[t.transitionCode] = (counts[t.transitionCode] ?? 0) + 1;
        case StatusTransitionCategory.deteriorated:
          deteriorated++;
          counts[t.transitionCode] = (counts[t.transitionCode] ?? 0) + 1;
        case StatusTransitionCategory.unchanged:
          unchanged++;
          counts[t.transitionCode] = (counts[t.transitionCode] ?? 0) + 1;
        case StatusTransitionCategory.nonComparable:
          nonComparable++;
      }
    }
    for (final k in StatusTransitionEngine.comparableCodes) {
      counts.putIfAbsent(k, () => 0);
    }
    final matrix = TransitionMatrixSummary(
      countsByCode: counts,
      improved: improved,
      deteriorated: deteriorated,
      unchanged: unchanged,
      nonComparable: nonComparable,
    );

    // Distinct attendance outcomes (NEVER merged into NutritionalClassification).
    final outcomesRows = await (db.select(db.followUpOutcomes)
          ..where((f) => f.cycleId.equals(filter.cycleId)))
        .get();
    final outcomeByChild = <String, FollowUpAttendanceOutcome>{};
    for (final row in outcomesRows) {
      if (finalIds.contains(row.childId)) {
        outcomeByChild[row.childId] =
            FollowUpAttendanceOutcome.fromCode(row.outcome);
      }
    }
    var completed = 0,
        pending = 0,
        notAvailable = 0,
        notFound = 0,
        transferred = 0,
        notConducted = 0;
    for (final c in finalChildren) {
      switch (outcomeByChild[c.id] ?? FollowUpAttendanceOutcome.pending) {
        case FollowUpAttendanceOutcome.completed:
          completed++;
        case FollowUpAttendanceOutcome.pending:
          pending++;
        case FollowUpAttendanceOutcome.notAvailable:
          notAvailable++;
        case FollowUpAttendanceOutcome.notFound:
          notFound++;
        case FollowUpAttendanceOutcome.transferred:
          transferred++;
        case FollowUpAttendanceOutcome.notConducted:
          notConducted++;
      }
    }

    // Latest classification per child for group rollups.
    final latestClassByChild = <String, NutritionalClassification>{};
    for (final s in finalScreenings) {
      if (filter.visit != 'ALL' && s.visitType != filter.visit) continue;
      latestClassByChild.putIfAbsent(
        s.childId,
        () => NutritionalClassification.fromCode(s.classification),
      );
    }

    final groups = _buildGroups(
      finalChildren,
      latestClassByChild,
      locById,
      filter.groupBy,
    );

    final trends = _buildMonthlyTrends(
      finalScreenings
          .where((s) => filter.visit == 'ALL' || s.visitType == filter.visit)
          .toList(),
    );

    return LiveReportSnapshot(
      filter: filter,
      uniqueChildren: finalChildren.length,
      totalActiveScreenings: finalScreenings.length,
      visit1: v1Dist,
      visit2: v2Dist,
      selectedDistribution: selectedDist,
      transitionMatrix: matrix,
      outcomes: ReportOutcomeCounts(
        completed: completed,
        pending: pending,
        notAvailable: notAvailable,
        notFound: notFound,
        transferred: transferred,
        notConducted: notConducted,
      ),
      groups: groups,
      trends: trends,
      coverage: VisitCoverageSnapshot(
        totals: fullCoverage.totals,
        awcStats: fullCoverage.awcStats
            .where((a) => allowedAwcIds.contains(a.location.id))
            .toList(),
        childRows: scopedCoverage.childRows,
        monthly: scopedCoverage.monthly,
      ),
      availableMonths: availableMonths,
    );
  }

  bool _matchesAwcVisitFilter(AwcVisitCoverageStats a, String filter) {
    return switch (filter) {
      'V1_VISITED' => a.v1Visited,
      'V2_VISITED' => a.v2Visited,
      'BOTH_VISITED' => a.bothVisited,
      'PENDING_V2' => a.v1Visited && !a.v2Visited,
      'NEVER_VISITED' => !a.v1Visited && !a.v2Visited,
      _ => true,
    };
  }

  VisitDistribution _distributionForVisit(
    List<Child> scopedChildren,
    List<ScreeningRecord> yearScreenings,
    String? visitType,
  ) {
    final matching = visitType == null
        ? yearScreenings
        : yearScreenings.where((s) => s.visitType == visitType).toList();
    final latestByChild = <String, NutritionalClassification>{};
    for (final s in matching) {
      latestByChild.putIfAbsent(
        s.childId,
        () => NutritionalClassification.fromCode(s.classification),
      );
    }
    var sam = 0, mam = 0, normal = 0, notAssessed = 0;
    for (final c in scopedChildren) {
      switch (latestByChild[c.id] ?? NutritionalClassification.notAssessed) {
        case NutritionalClassification.sam:
          sam++;
        case NutritionalClassification.mam:
          mam++;
        case NutritionalClassification.normal:
          normal++;
        case NutritionalClassification.notAssessed:
          notAssessed++;
      }
    }
    return VisitDistribution(
      sam: sam,
      mam: mam,
      normal: normal,
      notAssessed: notAssessed,
      screeningRecordsCount: matching.length,
    );
  }

  List<LocationGroupSummary> _buildGroups(
    List<Child> children,
    Map<String, NutritionalClassification> latestClass,
    Map<String, Location> locById,
    String groupBy,
  ) {
    Location? ancestorOfType(String awcId, String targetType) {
      var cur = locById[awcId];
      var guard = 0;
      while (cur != null && guard < 8) {
        if (cur.type == targetType) return cur;
        cur = cur.parentId == null ? null : locById[cur.parentId];
        guard++;
      }
      return null;
    }

    final buckets = <String, List<Child>>{};
    final meta = <String, (String label, String subtitle, bool isAwc)>{};
    for (final c in children) {
      final awc = locById[c.currentAwcId];
      final target =
          groupBy == 'AWC' ? awc : ancestorOfType(c.currentAwcId, groupBy);
      final key = target?.id ?? 'unassigned-$groupBy';
      final label = target?.name ?? 'Unassigned ($groupBy)';
      final subtitle = target?.code ?? (groupBy == 'AWC' ? 'AWC' : groupBy);
      meta.putIfAbsent(key, () => (label, subtitle, groupBy == 'AWC'));
      buckets.putIfAbsent(key, () => []).add(c);
    }

    final out = <LocationGroupSummary>[];
    for (final entry in buckets.entries) {
      var sam = 0, mam = 0, normal = 0, notAssessed = 0;
      for (final c in entry.value) {
        switch (latestClass[c.id] ?? NutritionalClassification.notAssessed) {
          case NutritionalClassification.sam:
            sam++;
          case NutritionalClassification.mam:
            mam++;
          case NutritionalClassification.normal:
            normal++;
          case NutritionalClassification.notAssessed:
            notAssessed++;
        }
      }
      final m = meta[entry.key]!;
      out.add(
        LocationGroupSummary(
          groupId: entry.key,
          label: m.$1,
          subtitle: m.$2,
          isAwc: m.$3,
          uniqueChildren: entry.value.length,
          sam: sam,
          mam: mam,
          normal: normal,
          notAssessed: notAssessed,
        ),
      );
    }
    out.sort((a, b) => a.label.compareTo(b.label));
    return out;
  }

  List<MonthlyTrendPoint> _buildMonthlyTrends(List<ScreeningRecord> records) {
    final buckets = <String, List<ScreeningRecord>>{};
    for (final r in records) {
      final key = monthKeyOf(r.screeningDate);
      buckets.putIfAbsent(key, () => []).add(r);
    }
    final keys = buckets.keys.toList()..sort();
    return [
      for (final k in keys)
        () {
          final rows = buckets[k]!;
          double? avg(Iterable<double?> vals) {
            final clean = vals.whereType<double>().toList();
            if (clean.isEmpty) return null;
            return clean.reduce((a, b) => a + b) / clean.length;
          }

          return MonthlyTrendPoint(
            monthLabel: monthLabelOf(rows.first.screeningDate),
            sortKey: k,
            avgWeightKg: avg(rows.map((r) => r.weightKg)),
            avgHeightCm: avg(rows.map((r) => r.heightCm)),
            avgMuacCm: avg(rows.map((r) => r.muacCm)),
            screeningRecordsCount: rows.length,
          );
        }(),
    ];
  }

  /// Generates an aggregate CSV report (zero child PII).
  String buildAggregateCsv(LiveReportSnapshot snap) {
    final cov = snap.coverage.totals;
    final sb = StringBuffer();
    sb.writeln('Section,Metric Unit,Label,Value');
    sb.writeln('Scope,METADATA,Screening Year,${snap.filter.screeningYear}');
    sb.writeln('Scope,METADATA,Visit,${snap.filter.visitLabel}');
    sb.writeln('AWC Coverage,AWCS,Total Canonical AWCs,${cov.totalAwcs}');
    sb.writeln('AWC Coverage,AWCS,V1 Visited (SAM & MAM Screened),${cov.awcsVisitedV1}');
    sb.writeln('AWC Coverage,AWCS,V2 Visited (SAM & MAM Screened),${cov.awcsVisitedV2}');
    sb.writeln('AWC Coverage,AWCS,Pending Visit 2,${cov.awcsPendingV2}');
    sb.writeln(
      'Scope,UNIQUE_CHILDREN,Total Unique Children,${snap.uniqueChildren}',
    );
    sb.writeln(
      'Scope,SCREENING_RECORDS,Active Screening Records,${snap.totalActiveScreenings}',
    );
    sb.writeln('Distribution V1,UNIQUE_CHILDREN,SAM,${snap.visit1.sam}');
    sb.writeln('Distribution V1,UNIQUE_CHILDREN,MAM,${snap.visit1.mam}');
    sb.writeln('Distribution V1,UNIQUE_CHILDREN,Normal,${snap.visit1.normal}');
    sb.writeln(
      'Distribution V1,UNIQUE_CHILDREN,Not Assessed,${snap.visit1.notAssessed}',
    );
    sb.writeln('Distribution V2,UNIQUE_CHILDREN,SAM,${snap.visit2.sam}');
    sb.writeln('Distribution V2,UNIQUE_CHILDREN,MAM,${snap.visit2.mam}');
    sb.writeln('Distribution V2,UNIQUE_CHILDREN,Normal,${snap.visit2.normal}');
    sb.writeln(
      'Distribution V2,UNIQUE_CHILDREN,Not Assessed,${snap.visit2.notAssessed}',
    );
    sb.writeln(
      'Inferred Cohort,UNIQUE_CHILDREN,Repeated (V1 & V2),${cov.repeatedTotal}',
    );
    sb.writeln(
      'Inferred Cohort,UNIQUE_CHILDREN,Inferred Healthy - V2 Visited (SAM & MAM Screened),${cov.inferredHealthyTotal}',
    );
    sb.writeln(
      'Inferred Cohort,UNIQUE_CHILDREN,Pending (V2 not visited),${cov.pendingUnvisitedTotal}',
    );
    sb.writeln(
      'Inferred Cohort,UNIQUE_CHILDREN,New in V2 - V1 Visited (SAM & MAM Screened),${cov.newInV2HealthyOrAbsentV1}',
    );
    sb.writeln(
      'Inferred Cohort,UNIQUE_CHILDREN,New in V2 (V1 not visited),${cov.newInV2AwcUnvisitedV1}',
    );
    sb.writeln(
      'Transitions,SCREENING_RECORDS,Improved,${snap.transitionMatrix.improved}',
    );
    sb.writeln(
      'Transitions,SCREENING_RECORDS,Deteriorated,${snap.transitionMatrix.deteriorated}',
    );
    sb.writeln(
      'Transitions,SCREENING_RECORDS,Unchanged,${snap.transitionMatrix.unchanged}',
    );
    sb.writeln(
      'Transitions,SCREENING_RECORDS,Non-comparable,${snap.transitionMatrix.nonComparable}',
    );
    for (final code in StatusTransitionEngine.comparableCodes) {
      sb.writeln(
        'Transition Matrix,SCREENING_RECORDS,$code,${snap.transitionMatrix.countsByCode[code] ?? 0}',
      );
    }
    sb.writeln(
      'Follow-up Outcomes,FOLLOW_UP_OUTCOMES,Completed,${snap.outcomes.completed}',
    );
    sb.writeln(
      'Follow-up Outcomes,FOLLOW_UP_OUTCOMES,Pending,${snap.outcomes.pending}',
    );
    sb.writeln(
      'Follow-up Outcomes,FOLLOW_UP_OUTCOMES,Not Available,${snap.outcomes.notAvailable}',
    );
    sb.writeln(
      'Follow-up Outcomes,FOLLOW_UP_OUTCOMES,Not Found,${snap.outcomes.notFound}',
    );
    sb.writeln(
      'Follow-up Outcomes,FOLLOW_UP_OUTCOMES,Transferred,${snap.outcomes.transferred}',
    );
    sb.writeln(
      'Follow-up Outcomes,FOLLOW_UP_OUTCOMES,Not Conducted,${snap.outcomes.notConducted}',
    );
    for (final g in snap.groups) {
      final safeLabel = g.label.replaceAll(',', ' ');
      sb.writeln(
        'Group (${snap.filter.groupBy}),UNIQUE_CHILDREN,$safeLabel (Total),${g.uniqueChildren}',
      );
      sb.writeln(
        'Group (${snap.filter.groupBy}),UNIQUE_CHILDREN,$safeLabel (SAM/MAM/Normal/NA),${g.sam}/${g.mam}/${g.normal}/${g.notAssessed}',
      );
    }
    return sb.toString();
  }

  Future<String> exportAggregateCsvToTemp(LiveReportSnapshot snap) async {
    final safeYear =
        snap.filter.screeningYear.replaceAll(RegExp(r'[^0-9A-Za-z_-]'), '_');
    final fileName =
        'nutritrack_report_${safeYear}_${snap.filter.visit.toLowerCase()}.csv';
    final exportedLabel = await writeAggregateCsvFile(
      fileName: fileName,
      content: buildAggregateCsv(snap),
    );
    await _auditExport(safeYear, snap, 'CSV');
    return exportedLabel;
  }

  Future<String> exportReportXlsx(LiveReportSnapshot snap) async {
    final safeYear =
        snap.filter.screeningYear.replaceAll(RegExp(r'[^0-9A-Za-z_-]'), '_');
    final fileName =
        'nutritrack_report_${safeYear}_${snap.filter.visit.toLowerCase()}.xlsx';
    final bytes = buildReportXlsxBytes(snap);
    final exportedLabel = await saveExportBytes(
      fileName: fileName,
      bytes: bytes,
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    await _auditExport(safeYear, snap, 'XLSX');
    return exportedLabel;
  }

  Future<String> exportVisitedAwcsXlsx(VisitCoverageSnapshot cov) async {
    final count = cov.totals.awcsVisitedV2;
    final fileName = 'nutritrack_visited_${count}_awcs_v1_v2.xlsx';
    final bytes = buildVisitedAwcsXlsxBytes(cov);
    final exportedLabel = await saveExportBytes(
      fileName: fileName,
      bytes: bytes,
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    await db.syncAndAuditDao.appendAudit(
      AuditRecordsCompanion.insert(
        id: _uuid.v4(),
        deviceId: deviceId,
        source: 'MOBILE_APP',
        action: 'EXPORT_DOWNLOADED',
        entityType: 'REPORT',
        entityId: 'VISITED_AWCS:$count',
        newValuesJson: Value(
          '{"format":"XLSX","visitedAwcs":$count,"includeNames":true}',
        ),
        occurredAt: DateTime.now().toUtc(),
      ),
    );
    return exportedLabel;
  }

  Future<String> exportTransitionsWithNamesXlsx(
    List<ChildCohortRow> childRows,
  ) async {
    final fileName = 'nutritrack_transitions_with_names.xlsx';
    final bytes = buildTransitionsWithNamesXlsxBytes(childRows);
    final exportedLabel = await saveExportBytes(
      fileName: fileName,
      bytes: bytes,
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    await db.syncAndAuditDao.appendAudit(
      AuditRecordsCompanion.insert(
        id: _uuid.v4(),
        deviceId: deviceId,
        source: 'MOBILE_APP',
        action: 'EXPORT_DOWNLOADED',
        entityType: 'REPORT',
        entityId: 'TRANSITIONS_WITH_NAMES',
        newValuesJson: Value(
          '{"format":"XLSX","students":${childRows.length},"includeNames":true}',
        ),
        occurredAt: DateTime.now().toUtc(),
      ),
    );
    return exportedLabel;
  }

  Future<void> _auditExport(
    String safeYear,
    LiveReportSnapshot snap,
    String format,
  ) {
    return db.syncAndAuditDao.appendAudit(
      AuditRecordsCompanion.insert(
        id: _uuid.v4(),
        deviceId: deviceId,
        source: 'MOBILE_APP',
        action: 'EXPORT_DOWNLOADED',
        entityType: 'REPORT',
        entityId: '$safeYear:${snap.filter.visit}:${snap.filter.awcId ?? "ALL"}',
        newValuesJson: Value(
          '{"format":"$format","metricUnit":"AGGREGATE","uniqueChildren":${snap.uniqueChildren}}',
        ),
        occurredAt: DateTime.now().toUtc(),
      ),
    );
  }
}

class LiveReportFilterNotifier extends Notifier<LiveReportFilter> {
  @override
  LiveReportFilter build() => const LiveReportFilter();

  void update(LiveReportFilter next) => state = next;
  void reset() => state = const LiveReportFilter();
}

final liveReportFilterProvider =
    NotifierProvider<LiveReportFilterNotifier, LiveReportFilter>(
  LiveReportFilterNotifier.new,
);

final reportsQueryServiceProvider = Provider<ReportsQueryService>((ref) {
  return ReportsQueryService(
    db: ref.watch(appDatabaseProvider),
    deviceId: ref.watch(deviceIdProvider),
  );
});

final dbReportSnapshotProvider =
    FutureProvider<LiveReportSnapshot>((ref) async {
  ref.watch(registryRevisionProvider);
  final filter = ref.watch(liveReportFilterProvider);
  return ref.watch(reportsQueryServiceProvider).buildSnapshot(filter);
});

final dbAwcVisitCoverageProvider =
    FutureProvider<VisitCoverageSnapshot>((ref) async {
  ref.watch(registryRevisionProvider);
  return ref.watch(reportsQueryServiceProvider).buildCoverageSnapshot();
});

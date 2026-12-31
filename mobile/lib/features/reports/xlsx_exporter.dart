import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../core/utils/transition_engine.dart';
import '../../shared/domain/nutritrack_enums.dart';
import 'reports_service.dart';
import 'visit_coverage_analytics.dart';

/// Pure-Dart multi-sheet OpenXML `.xlsx` generator (zero external Excel deps).
/// Produces a valid workbook with 5 formatted worksheets:
/// 1. `Summary`
/// 2. `AWC Visit Coverage` (all 140 canonical AWCs)
/// 3. `Monthly Breakdown`
/// 4. `Transitions` (confirmed 3x3 + inferred visit-coverage cohorts)
/// 5. `Child Cohort (No PII)` (permanent ID only — zero names/DOBs/phones)
Uint8List buildReportXlsxBytes(LiveReportSnapshot snap) {
  final cov = snap.coverage;
  final sheets = <({String name, List<List<Object?>> rows})>[
    (
      name: 'Summary',
      rows: [
        ['NutriTrack Nutrition & Visit Coverage Report', ''],
        ['Metric', 'Value'],
        ['Screening Year', snap.filter.screeningYear],
        ['Visit Scope', snap.filter.visitLabel],
        ['Month Filter', snap.filter.monthKey ?? 'All months'],
        ['AWC Visit Filter', snap.filter.awcVisitFilter],
        ['Cohort Filter', snap.filter.cohortFilter ?? 'All cohorts'],
        ['Gender Filter', snap.filter.genderFilter ?? 'All genders'],
        ['Classification Filter', snap.filter.classificationFilter ?? 'All'],
        ['Total Canonical AWCs', cov.totals.totalAwcs],
        ['AWCs Visited (SAM & MAM Screened) in Visit 1 · Apr–Sep', cov.totals.awcsVisitedV1],
        ['AWCs Visited (SAM & MAM Screened) in Visit 2 · Oct–Mar', cov.totals.awcsVisitedV2],
        ['AWCs Visited (SAM & MAM Screened) in Both V1 & V2', cov.totals.awcsVisitedBoth],
        ['AWCs Pending Visit 2 (V1 Only)', cov.totals.awcsPendingV2],
        ['AWCs Not Yet Visited (No SAM/MAM)', cov.totals.awcsNeverVisited],
        ['Unique Children in Filter Scope', snap.uniqueChildren],
        ['Active Screening Records', snap.totalActiveScreenings],
        ['Repeated (V1 & V2)', cov.totals.repeatedTotal],
        ['Inferred Healthy · Not in V2 list, AWC Visited (SAM & MAM Screened)', cov.totals.inferredHealthyTotal],
        ['  - From Visit 1 SAM', cov.totals.inferredHealthyFromSam],
        ['  - From Visit 1 MAM', cov.totals.inferredHealthyFromMam],
        ['Pending (V1 child, AWC NOT visited in V2)', cov.totals.pendingUnvisitedTotal],
        ['  - From Visit 1 SAM', cov.totals.pendingFromSam],
        ['  - From Visit 1 MAM', cov.totals.pendingFromMam],
        ['New in V2 · AWC Visited (SAM & MAM Screened) in V1 — healthy/absent in V1', cov.totals.newInV2HealthyOrAbsentV1],
        ['New in V2 (AWC NOT visited in V1)', cov.totals.newInV2AwcUnvisitedV1],
        ['Privacy Notice', 'Zero child PII included (aggregate + permanent IDs only).'],
        ['Clinical Notice', 'Inferred healthy status is derived from AWC Visit 2 coverage, not fabricated clinical diagnoses.'],
      ],
    ),
    (
      name: 'AWC Visit Coverage',
      rows: [
        [
          'Sr. No.',
          'AWC Name',
          'Code',
          'V1 Visited (SAM & MAM Screened)',
          'V2 Visited (SAM & MAM Screened)',
          'V1 Total',
          'V1 SAM',
          'V1 MAM',
          'V2 Total',
          'V2 SAM',
          'V2 MAM',
          'Repeated (V1&V2)',
          'Inferred Healthy · V2 Visited (SAM & MAM Screened)',
          'Pending (V2 Not Visited)',
          'New in V2 (Healthy/Absent V1)',
          'New in V2 (V1 Not Visited)',
          'V1 Months',
          'V2 Months',
        ],
        for (var i = 0; i < cov.awcStats.length; i++)
          () {
            final a = cov.awcStats[i];
            return <Object?>[
              i + 1,
              a.location.name,
              a.location.code ?? '',
              a.v1Visited ? 'YES' : 'NO',
              a.v2Visited ? 'YES' : 'NO',
              a.v1Total,
              a.v1Sam,
              a.v1Mam,
              a.v2Total,
              a.v2Sam,
              a.v2Mam,
              a.repeatedCount,
              a.inferredHealthyCount,
              a.pendingUnvisitedCount,
              a.newInV2HealthyOrAbsentV1,
              a.newInV2AwcUnvisitedV1,
              a.v1Months.join(', '),
              a.v2Months.join(', '),
            ];
          }(),
      ],
    ),
    (
      name: 'Monthly Breakdown',
      rows: [
        [
          'Month',
          'Visit Cycle',
          'AWCs Visited (SAM & MAM Screened)',
          'Screening Records',
          'SAM',
          'MAM',
          'Normal',
          'Improved',
          'Deteriorated',
          'Unchanged',
          'New in V2',
          'Avg Weight (kg)',
          'Avg Height (cm)',
          'Avg MUAC (cm)',
        ],
        for (final m in cov.monthly)
          [
            m.monthLabel,
            m.visitType,
            m.awcsVisitedCount,
            m.screeningRecordsCount,
            m.samCount,
            m.mamCount,
            m.normalCount,
            m.improvedCount,
            m.deterioratedCount,
            m.unchangedCount,
            m.newInV2Count,
            m.avgWeightKg == null ? '' : double.parse(m.avgWeightKg!.toStringAsFixed(2)),
            m.avgHeightCm == null ? '' : double.parse(m.avgHeightCm!.toStringAsFixed(2)),
            m.avgMuacCm == null ? '' : double.parse(m.avgMuacCm!.toStringAsFixed(2)),
          ],
      ],
    ),
    (
      name: 'Transitions',
      rows: [
        ['Type', 'Transition', 'Count', 'Unit'],
        for (final code in StatusTransitionEngine.comparableCodes)
          [
            'Confirmed 3x3',
            code,
            snap.transitionMatrix.countsByCode[code] ?? 0,
            'SCREENING_RECORDS',
          ],
        ['Confirmed 3x3', 'NON_COMPARABLE', snap.transitionMatrix.nonComparable, 'SCREENING_RECORDS'],
        ['Inferred Cohort', 'SAM → Inferred healthy · V2 Visited (SAM & MAM Screened)', cov.totals.inferredHealthyFromSam, 'UNIQUE_CHILDREN'],
        ['Inferred Cohort', 'MAM → Inferred healthy · V2 Visited (SAM & MAM Screened)', cov.totals.inferredHealthyFromMam, 'UNIQUE_CHILDREN'],
        ['Inferred Cohort', 'SAM → Pending (V2 not visited)', cov.totals.pendingFromSam, 'UNIQUE_CHILDREN'],
        ['Inferred Cohort', 'MAM → Pending (V2 not visited)', cov.totals.pendingFromMam, 'UNIQUE_CHILDREN'],
        ['Inferred Cohort', 'New in V2 · V1 Visited (SAM & MAM Screened) — healthy/absent', cov.totals.newInV2HealthyOrAbsentV1, 'UNIQUE_CHILDREN'],
        ['Inferred Cohort', 'New in V2 (V1 not visited)', cov.totals.newInV2AwcUnvisitedV1, 'UNIQUE_CHILDREN'],
      ],
    ),
    (
      name: 'Child Cohort (No PII)',
      rows: [
        [
          'Permanent Child ID',
          'Gender',
          'AWC',
          'Subcenter',
          'PHC',
          'Block',
          'V1 Status',
          'V1 Month',
          'V2 Status',
          'V2 Month',
          'Cohort Status',
          'Transition',
        ],
        for (final r in cov.childRows)
          [
            r.permanentChildId,
            r.gender,
            r.awcName,
            r.subcenterName,
            r.phcName,
            r.blockName,
            r.v1Classification?.code ?? '—',
            r.v1MonthLabel ?? '—',
            r.v2Classification?.code ?? '—',
            r.v2MonthLabel ?? '—',
            r.cohortStatus.label,
            r.inferredTransitionLabel,
          ],
      ],
    ),
  ];

  return _encodeWorkbook(sheets);
}

/// Builds a multi-sheet `.xlsx` strictly for AWCs already visited in Visit 2
/// (e.g. 55/140 or 70/140 dynamically), pulling cumulative Visit 1 + Visit 2
/// SAM & MAM student lists together (with names for programme follow-up).
Uint8List buildVisitedAwcsXlsxBytes(VisitCoverageSnapshot cov) {
  final v2Awcs = cov.awcStats.where((a) => a.v2Visited).toList();
  final v2AwcIds = {for (final a in v2Awcs) a.location.id};
  final scoped = cov.childRows
      .where((r) => v2AwcIds.contains(r.awcId))
      .toList()
    ..sort((a, b) => a.displayName.compareTo(b.displayName));

  final v1Sam = v2Awcs.fold<int>(0, (s, a) => s + a.v1Sam);
  final v1Mam = v2Awcs.fold<int>(0, (s, a) => s + a.v1Mam);
  final v2Sam = v2Awcs.fold<int>(0, (s, a) => s + a.v2Sam);
  final v2Mam = v2Awcs.fold<int>(0, (s, a) => s + a.v2Mam);
  final repeated =
      scoped.where((r) => r.cohortStatus == ChildCohortStatus.repeated).length;
  final followUp = scoped
      .where((r) => r.cohortStatus == ChildCohortStatus.inferredHealthy)
      .length;
  final newV2 = scoped
      .where((r) =>
          r.cohortStatus == ChildCohortStatus.newInV2V1Visited ||
          r.cohortStatus == ChildCohortStatus.newInV2V1NotVisited)
      .length;

  final v1List = scoped
      .where((r) =>
          r.v1Classification == NutritionalClassification.sam ||
          r.v1Classification == NutritionalClassification.mam)
      .toList();
  final v2List = scoped
      .where((r) =>
          r.v2Classification == NutritionalClassification.sam ||
          r.v2Classification == NutritionalClassification.mam)
      .toList();

  List<Object?> studentRow(ChildCohortRow r) => [
        r.displayName,
        r.permanentChildId,
        r.gender,
        r.awcName,
        r.v1Classification?.code ?? '—',
        r.v1MonthLabel ?? '—',
        r.v2Classification?.code ?? '—',
        r.v2MonthLabel ?? '—',
        r.cohortStatus == ChildCohortStatus.inferredHealthy
            ? 'Follow-up (absent in V2)'
            : r.cohortStatus.label,
        r.inferredTransitionLabel,
      ];

  const studentHeader = [
    'Child Name',
    'Permanent Child ID',
    'Gender',
    'AWC',
    'V1 Status',
    'V1 Date / Month',
    'V2 Status',
    'V2 Date / Month',
    'Follow-up Status',
    'Transition',
  ];

  final v1SamRows = scoped
      .where((r) => r.v1Classification == NutritionalClassification.sam)
      .toList();

  final sheets = <({String name, List<List<Object?>> rows})>[
    (
      name: 'Visited AWCs Summary',
      rows: [
        ['Metric', 'Value'],
        ['Total Canonical AWCs', cov.totals.totalAwcs],
        ['AWCs Visited (SAM & MAM Screened) in Visit 2', v2Awcs.length],
        ['V1 SAM · AWCs Visited (SAM & MAM Screened)', v1Sam],
        ['V1 MAM · AWCs Visited (SAM & MAM Screened)', v1Mam],
        ['V1 Total SAM+MAM · AWCs Visited (SAM & MAM Screened)', v1Sam + v1Mam],
        ['V2 SAM · AWCs Visited (SAM & MAM Screened)', v2Sam],
        ['V2 MAM · AWCs Visited (SAM & MAM Screened)', v2Mam],
        ['V2 Total SAM+MAM · AWCs Visited (SAM & MAM Screened)', v2Sam + v2Mam],
        ['Repeated (V1 & V2)', repeated],
        ['Follow-up (In V1, absent in V2 list)', followUp],
        ['New in V2 (Not in V1 list)', newV2],
        ['SAM → MAM', scoped.where((r) => r.inferredTransitionCode == 'SAM_TO_MAM').length],
        ['MAM → SAM', scoped.where((r) => r.inferredTransitionCode == 'MAM_TO_SAM').length],
        ['SAM → SAM', scoped.where((r) => r.inferredTransitionCode == 'SAM_TO_SAM').length],
        ['MAM → MAM', scoped.where((r) => r.inferredTransitionCode == 'MAM_TO_MAM').length],
      ],
    ),
    (
      name: 'AWC Breakdown',
      rows: [
        [
          'AWC Name',
          'Code',
          'V1 Visited (SAM & MAM Screened)',
          'V1 SAM',
          'V1 MAM',
          'V2 SAM',
          'V2 MAM',
          'Repeated',
          'Follow-up (absent V2)',
          'New V2',
          'V1 Months',
          'V2 Months',
        ],
        for (final a in v2Awcs)
          [
            a.location.name,
            a.location.code ?? '',
            a.v1Visited ? 'YES' : 'NO',
            a.v1Sam,
            a.v1Mam,
            a.v2Sam,
            a.v2Mam,
            a.repeatedCount,
            a.inferredHealthyCount,
            a.newInV2Total,
            a.v1Months.join(', '),
            a.v2Months.join(', '),
          ],
      ],
    ),
    (
      name: 'V1 SAM & MAM List',
      rows: [studentHeader, for (final r in v1List) studentRow(r)],
    ),
    (
      name: 'V2 SAM & MAM List',
      rows: [studentHeader, for (final r in v2List) studentRow(r)],
    ),
    (
      name: 'V1 SAM Transitions',
      rows: [
        [
          'Child Name',
          'Permanent Child ID',
          'Gender',
          'AWC',
          'V1 Status',
          'V1 Month',
          'V2 Status',
          'V2 Month',
          'Transition',
        ],
        for (final r in v1SamRows)
          [
            r.displayName,
            r.permanentChildId,
            r.gender,
            r.awcName,
            r.v1Classification?.code ?? '—',
            r.v1MonthLabel ?? '—',
            r.v2Classification?.code ?? '—',
            r.v2MonthLabel ?? '—',
            r.cohortStatus == ChildCohortStatus.inferredHealthy
                ? 'SAM → Follow-up'
                : r.inferredTransitionLabel,
          ],
      ],
    ),
  ];

  return _encodeWorkbook(sheets);
}

/// Builds a multi-sheet `.xlsx` listing student names grouped by transition
/// (`SAM → MAM`, `MAM → SAM`, unchanged `SAM/MAM`, `Follow-up`, `New in V2`).
Uint8List buildTransitionsWithNamesXlsxBytes(List<ChildCohortRow> childRows) {
  final sorted = [...childRows]
    ..sort((a, b) => a.displayName.compareTo(b.displayName));

  const header = [
    'Child Name',
    'Permanent Child ID',
    'Gender',
    'AWC',
    'V1 Status',
    'V1 Date / Month',
    'V2 Status',
    'V2 Date / Month',
    'Transition',
  ];

  List<Object?> rowOf(ChildCohortRow r) => [
        r.displayName,
        r.permanentChildId,
        r.gender,
        r.awcName,
        r.v1Classification?.code ?? '—',
        r.v1MonthLabel ?? '—',
        r.v2Classification?.code ?? '—',
        r.v2MonthLabel ?? '—',
        r.cohortStatus == ChildCohortStatus.inferredHealthy
            ? 'Follow-up (absent in V2)'
            : r.inferredTransitionLabel,
      ];

  final samToMam =
      sorted.where((r) => r.inferredTransitionCode == 'SAM_TO_MAM').toList();
  final mamToSam =
      sorted.where((r) => r.inferredTransitionCode == 'MAM_TO_SAM').toList();
  final unchanged = sorted
      .where((r) =>
          r.inferredTransitionCode == 'SAM_TO_SAM' ||
          r.inferredTransitionCode == 'MAM_TO_MAM' ||
          r.inferredTransitionCode == 'NORMAL_TO_NORMAL')
      .toList();
  final followUp = sorted
      .where((r) => r.cohortStatus == ChildCohortStatus.inferredHealthy)
      .toList();
  final newV2 = sorted
      .where((r) =>
          r.cohortStatus == ChildCohortStatus.newInV2V1Visited ||
          r.cohortStatus == ChildCohortStatus.newInV2V1NotVisited)
      .toList();
  final v1SamOnly = sorted
      .where((r) => r.v1Classification == NutritionalClassification.sam)
      .toList();
  final v1MamOnly = sorted
      .where((r) => r.v1Classification == NutritionalClassification.mam)
      .toList();

  final sheets = <({String name, List<List<Object?>> rows})>[
    (
      name: 'Summary',
      rows: [
        ['Transition Group', 'Count'],
        ['All Students in Scope', sorted.length],
        ['V1 SAM Students (with transition)', v1SamOnly.length],
        ['V1 MAM Students (with transition)', v1MamOnly.length],
        ['SAM → MAM (Improved)', samToMam.length],
        ['MAM → SAM (Deteriorated)', mamToSam.length],
        ['Unchanged (SAM→SAM / MAM→MAM / NORMAL→NORMAL)', unchanged.length],
        ['Follow-up · V1 child absent in V2, AWC Visited (SAM & MAM Screened)', followUp.length],
        ['New in V2', newV2.length],
      ],
    ),
    (
      name: 'All Transitions',
      rows: [header, for (final r in sorted) rowOf(r)],
    ),
    (
      name: 'SAM to MAM',
      rows: [header, for (final r in samToMam) rowOf(r)],
    ),
    (
      name: 'MAM to SAM',
      rows: [header, for (final r in mamToSam) rowOf(r)],
    ),
    (
      name: 'Unchanged',
      rows: [header, for (final r in unchanged) rowOf(r)],
    ),
    (
      name: 'Follow-up (Not in V2)',
      rows: [header, for (final r in followUp) rowOf(r)],
    ),
    (
      name: 'New in V2',
      rows: [header, for (final r in newV2) rowOf(r)],
    ),
    (
      name: 'V1 SAM Transitions',
      rows: [header, for (final r in v1SamOnly) rowOf(r)],
    ),
    (
      name: 'V1 MAM Transitions',
      rows: [header, for (final r in v1MamOnly) rowOf(r)],
    ),
  ];

  return _encodeWorkbook(sheets);
}

Uint8List _encodeWorkbook(
  List<({String name, List<List<Object?>> rows})> sheets,
) {
  final archive = Archive();
  void addXml(String path, String xml) {
    final bytes = utf8.encode(xml);
    archive.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  addXml(
    '[Content_Types].xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '${[
          for (var i = 1; i <= sheets.length; i++)
            '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
        ].join()}'
        '</Types>',
  );

  addXml(
    '_rels/.rels',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
  );

  addXml(
    'xl/workbook.xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets>'
        '${[
          for (var i = 0; i < sheets.length; i++)
            '<sheet name="${_xmlEsc(sheets[i].name)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>',
        ].join()}'
        '</sheets></workbook>',
  );

  addXml(
    'xl/_rels/workbook.xml.rels',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[
          for (var i = 1; i <= sheets.length; i++)
            '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>',
        ].join()}'
        '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>',
  );

  // Styles: 0 = regular, 1 = NutriTrack green bold header (#104D3A, white text)
  addXml(
    'xl/styles.xml',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fonts count="2">'
        '<font><sz val="10"/><name val="Calibri"/></font>'
        '<font><b/><sz val="10"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
        '</fonts>'
        '<fills count="3">'
        '<fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FF104D3A"/><bgColor indexed="64"/></patternFill></fill>'
        '</fills>'
        '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="2">'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
        '</cellXfs></styleSheet>',
  );

  for (var i = 0; i < sheets.length; i++) {
    addXml('xl/worksheets/sheet${i + 1}.xml', _buildSheetXml(sheets[i].rows));
  }

  final encoded = ZipEncoder().encode(archive);
  return Uint8List.fromList(encoded);
}

String _buildSheetXml(List<List<Object?>> rows) {
  final colCount = rows.isEmpty ? 1 : rows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
  final sb = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
    ..write('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">')
    ..write('<sheetViews><sheetView workbookViewId="0">')
    ..write('<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>')
    ..write('</sheetView></sheetViews>')
    ..write('<cols>');
  for (var c = 0; c < colCount; c++) {
    var maxLen = 10;
    for (final r in rows.take(200)) {
      if (c < r.length && r[c] != null) {
        final len = r[c].toString().length;
        if (len > maxLen) maxLen = len;
      }
    }
    final width = (maxLen + 3).clamp(10, 46);
    sb.write('<col min="${c + 1}" max="${c + 1}" width="$width" customWidth="1"/>');
  }
  sb.write('</cols><sheetData>');

  for (var rIdx = 0; rIdx < rows.length; rIdx++) {
    final row = rows[rIdx];
    final styleAttr = rIdx == 0 ? ' s="1"' : '';
    sb.write('<row r="${rIdx + 1}">');
    for (var cIdx = 0; cIdx < row.length; cIdx++) {
      final ref = '${_colLetter(cIdx)}${rIdx + 1}';
      final val = row[cIdx];
      if (val == null || val == '') {
        continue;
      } else if (val is num) {
        sb.write('<c r="$ref"$styleAttr><v>$val</v></c>');
      } else {
        sb.write(
          '<c r="$ref" t="inlineStr"$styleAttr><is><t xml:space="preserve">${_xmlEsc(val.toString())}</t></is></c>',
        );
      }
    }
    sb.write('</row>');
  }
  sb.write('</sheetData></worksheet>');
  return sb.toString();
}

String _colLetter(int index) {
  var n = index;
  final buf = StringBuffer();
  while (n >= 0) {
    buf.writeCharCode(65 + (n % 26));
    n = (n ~/ 26) - 1;
  }
  return buf.toString().split('').reversed.join();
}

String _xmlEsc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

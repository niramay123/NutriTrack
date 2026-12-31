import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:xml/xml.dart';

import '../../core/utils/date_age_utils.dart';
import '../../core/utils/normaliser.dart';
import '../../shared/domain/nutritrack_enums.dart';

/// Semantic column keys used across independent per-sheet header mappings.
enum WorkbookField {
  srNo,
  block,
  beet,
  phc,
  subcenter,
  awc,
  childName,
  dob,
  visitDate,
  gender,
  ageRaw,
  immunized,
  oedema,
  heightCm,
  weight,
  sdScore,
  muacCm,
  headCircumferenceCm,
  samFlag,
  mamFlag,
  defectsCode,
  deficienciesCode,
  diseasesCode,
  delaysCode,
  otherObservations,
  treatment,
  referred,
  feedback,
  remarks,
  whereRefer,
}

class ParsedWorkbook {
  const ParsedWorkbook({
    required this.fileName,
    required this.fileSizeBytes,
    required this.fileSha256,
    required this.sheets,
  });

  final String fileName;
  final int fileSizeBytes;
  final String fileSha256;
  final List<ParsedWorksheet> sheets;

  int get totalDataRows =>
      sheets.fold<int>(0, (sum, s) => sum + s.dataRows.length);
  int get totalNamedRows => sheets.fold<int>(
        0,
        (sum, s) => sum + s.dataRows.where((r) => r.hasChildName).length,
      );
  int get totalInvalidRows => sheets.fold<int>(
        0,
        (sum, s) => sum + s.dataRows.where((r) => r.isInvalid).length,
      );
  int get totalWarnings =>
      sheets.fold<int>(0, (sum, s) => sum + s.warnings.length);
}

class ParsedWorksheet {
  const ParsedWorksheet({
    required this.name,
    required this.headerRowNumber,
    required this.columnHeadersByLetter,
    required this.autoColumnMapping,
    required this.monthBanners,
    required this.blankTemplateRowCount,
    required this.dataRows,
    required this.weightHeaderSaysGrams,
    required this.weightLooksLikeKilograms,
    required this.warnings,
  });

  final String name;
  final int headerRowNumber;
  final Map<String, String> columnHeadersByLetter;
  final Map<WorkbookField, String> autoColumnMapping;
  final List<({int rowNumber, String label})> monthBanners;
  final int blankTemplateRowCount;
  final List<ParsedWorkbookRow> dataRows;
  final bool weightHeaderSaysGrams;
  final bool weightLooksLikeKilograms;
  final List<String> warnings;
}

class ParsedWorkbookRow {
  const ParsedWorkbookRow({
    required this.sheetName,
    required this.rowNumber,
    required this.rowFingerprint,
    required this.monthBannerRaw,
    required this.screeningYear,
    required this.visitType,
    required this.screeningDate,
    required this.screeningDatePrecision,
    required this.screeningMonthLabel,
    required this.rawCellsByCol,
    required this.rawCellTypesByCol,
    required this.childNameRaw,
    required this.blockRaw,
    required this.beetRaw,
    required this.phcRaw,
    required this.subcenterRaw,
    required this.awcRaw,
    required this.dob,
    required this.dobRaw,
    required this.genderCode,
    required this.ageRaw,
    required this.immunizationCode,
    required this.oedemaCode,
    required this.heightCm,
    required this.weightRawNumeric,
    required this.muacCm,
    required this.headCircumferenceCm,
    required this.sdScoreRaw,
    required this.classification,
    required this.defectsCode,
    required this.deficienciesCode,
    required this.diseasesCode,
    required this.delaysCode,
    required this.otherObservations,
    required this.treatmentRaw,
    required this.referredRaw,
    required this.feedbackRaw,
    required this.remarksRaw,
    required this.whereReferRaw,
    required this.issues,
  });

  final String sheetName;
  final int rowNumber;
  final String rowFingerprint;
  final String? monthBannerRaw;
  final String screeningYear;
  final ScreeningCycleType visitType;
  final DateTime screeningDate;
  final String screeningDatePrecision; // 'DAY' | 'MONTH' (ADR-012)
  final String? screeningMonthLabel; // e.g. 'Oct 2026'
  final Map<String, String> rawCellsByCol;
  final Map<String, String> rawCellTypesByCol;
  final String? childNameRaw;
  final String? blockRaw;
  final String? beetRaw;
  final String? phcRaw;
  final String? subcenterRaw;
  final String? awcRaw;
  final DateTime? dob;
  final String? dobRaw;
  final String genderCode;
  final String? ageRaw;
  final String immunizationCode;
  final String oedemaCode;
  final double? heightCm;
  final double? weightRawNumeric;
  final double? muacCm;
  final double? headCircumferenceCm;
  final String? sdScoreRaw;
  final NutritionalClassification classification;
  final String? defectsCode;
  final String? deficienciesCode;
  final String? diseasesCode;
  final String? delaysCode;
  final String? otherObservations;
  final String? treatmentRaw;
  final String? referredRaw;
  final String? feedbackRaw;
  final String? remarksRaw;
  final String? whereReferRaw;
  final List<String> issues;

  bool get hasChildName =>
      childNameRaw != null && childNameRaw!.trim().isNotEmpty;
  bool get isInvalid => !hasChildName;
}

/// Pure-Dart OpenXML `.xlsx` reader tailored to Anganwadi line-list workbooks
/// with independent per-sheet header detection, date-type preservation, outlier
/// warnings, and ADR-012 Visit 1 / Visit 2 / month-only date precision.
class XlsxWorkbookReader {
  const XlsxWorkbookReader();

  ParsedWorkbook parseBytes({
    required Uint8List bytes,
    required String fileName,
    String defaultScreeningYear = '2026-27',
    bool monthOnlyForVisit2FollowUps = false,
  }) {
    final fileSha256 = sha256.convert(bytes).toString();
    final archive = ZipDecoder().decodeBytes(bytes);
    final entries = <String, ArchiveFile>{
      for (final f in archive) f.name: f,
    };

    String readUtf8(String path) {
      final f = entries[path];
      if (f == null) throw FormatException('Missing zip entry: $path');
      return utf8.decode(f.content as List<int>);
    }

    final sharedStrings = entries.containsKey('xl/sharedStrings.xml')
        ? _readSharedStrings(readUtf8('xl/sharedStrings.xml'))
        : const <String>[];
    final dateStyleIds = entries.containsKey('xl/styles.xml')
        ? _readDateStyleIds(readUtf8('xl/styles.xml'))
        : const <int>{};

    final wbDoc = XmlDocument.parse(readUtf8('xl/workbook.xml'));
    final relsDoc = XmlDocument.parse(readUtf8('xl/_rels/workbook.xml.rels'));
    final relTargets = <String, String>{};
    for (final rel in relsDoc.findAllElements('Relationship')) {
      final id = rel.getAttribute('Id');
      final target = rel.getAttribute('Target');
      if (id != null && target != null) {
        final cleaned = target.startsWith('/') ? target.substring(1) : target;
        relTargets[id] =
            cleaned.startsWith('xl/') ? cleaned : 'xl/$cleaned';
      }
    }

    final sheets = <ParsedWorksheet>[];
    for (final sheetEl in wbDoc.findAllElements('sheet')) {
      final name = sheetEl.getAttribute('name') ?? 'Sheet';
      final rid = sheetEl.getAttribute('r:id') ??
          sheetEl.attributes
              .firstWhere(
                (a) => a.name.local == 'id',
                orElse: () => XmlAttribute(XmlName('id'), ''),
              )
              .value;
      final targetPath = relTargets[rid];
      if (targetPath == null || !entries.containsKey(targetPath)) continue;

      sheets.add(
        _parseSheet(
          sheetName: name,
          sheetXml: readUtf8(targetPath),
          sharedStrings: sharedStrings,
          dateStyleIds: dateStyleIds,
          defaultScreeningYear: defaultScreeningYear,
          monthOnlyForVisit2FollowUps: monthOnlyForVisit2FollowUps,
        ),
      );
    }

    return ParsedWorkbook(
      fileName: fileName,
      fileSizeBytes: bytes.length,
      fileSha256: fileSha256,
      sheets: sheets,
    );
  }

  List<String> _readSharedStrings(String xml) {
    final doc = XmlDocument.parse(xml);
    final out = <String>[];
    for (final si in doc.findAllElements('si')) {
      final buf = StringBuffer();
      for (final t in si.findAllElements('t')) {
        buf.write(t.innerText);
      }
      out.add(buf.toString());
    }
    return out;
  }

  Set<int> _readDateStyleIds(String xml) {
    final doc = XmlDocument.parse(xml);
    final customDateIds = <int>{
      14, 15, 16, 17, 18, 19, 20, 21, 22, 27, 30, 36, 45, 46, 47,
    };
    for (final nf in doc.findAllElements('numFmt')) {
      final id = int.tryParse(nf.getAttribute('numFmtId') ?? '');
      final code = (nf.getAttribute('formatCode') ?? '')
          .replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]'), '')
          .toLowerCase();
      if (id != null &&
          (code.contains('y') || code.contains('d') || code.contains('m')) &&
          code.trim() != 'general') {
        customDateIds.add(id);
      }
    }
    final dateXfs = <int>{};
    final cellXfsEl = doc.findAllElements('cellXfs').firstOrNull;
    if (cellXfsEl != null) {
      var idx = 0;
      for (final xf in cellXfsEl.findElements('xf')) {
        final fmtId = int.tryParse(xf.getAttribute('numFmtId') ?? '0') ?? 0;
        if (customDateIds.contains(fmtId)) dateXfs.add(idx);
        idx++;
      }
    }
    return dateXfs;
  }

  ParsedWorksheet _parseSheet({
    required String sheetName,
    required String sheetXml,
    required List<String> sharedStrings,
    required Set<int> dateStyleIds,
    required String defaultScreeningYear,
    required bool monthOnlyForVisit2FollowUps,
  }) {
    final doc = XmlDocument.parse(sheetXml);
    final mergedBannerRows = <int>{};
    for (final mc in doc.findAllElements('mergeCell')) {
      final ref = mc.getAttribute('ref') ?? '';
      final m = RegExp(r'^A(\d+):').firstMatch(ref);
      if (m != null) mergedBannerRows.add(int.parse(m.group(1)!));
    }

    final rawRows = <int, Map<String, String>>{};
    final rawTypes = <int, Map<String, String>>{};
    final serialDates = <int, Map<String, DateTime>>{};

    for (final rowEl in doc.findAllElements('row')) {
      final rnum = int.tryParse(rowEl.getAttribute('r') ?? '');
      if (rnum == null) continue;
      final vals = <String, String>{};
      final types = <String, String>{};
      final dates = <String, DateTime>{};

      for (final c in rowEl.findElements('c')) {
        final ref = c.getAttribute('r') ?? '';
        final m = RegExp(r'^([A-Z]+)\d+$').firstMatch(ref);
        if (m == null) continue;
        final col = m.group(1)!;
        final t = c.getAttribute('t') ?? 'n';
        final sIdx = int.tryParse(c.getAttribute('s') ?? '-1') ?? -1;
        final vEl = c.getElement('v');
        final isEl = c.getElement('is');

        String? text;
        var kind = t;
        if (t == 's' && vEl != null) {
          final idx = int.tryParse(vEl.innerText);
          if (idx != null && idx >= 0 && idx < sharedStrings.length) {
            text = sharedStrings[idx];
          }
          kind = 'string';
        } else if (t == 'inlineStr' && isEl != null) {
          text = isEl.findAllElements('t').map((e) => e.innerText).join();
          kind = 'string';
        } else if (t == 'b' && vEl != null) {
          text = vEl.innerText == '1' ? 'TRUE' : 'FALSE';
          kind = 'bool';
        } else if (t == 'str' && vEl != null) {
          text = vEl.innerText;
          kind = 'string';
        } else if (vEl != null && vEl.innerText.trim().isNotEmpty) {
          if (dateStyleIds.contains(sIdx)) {
            final dt = _excelSerialToDate(vEl.innerText);
            if (dt != null) {
              dates[col] = dt;
              text = formatDisplayDate(dt);
              kind = 'excel_date';
            } else {
              text = vEl.innerText;
              kind = 'number';
            }
          } else {
            text = vEl.innerText;
            kind = 'number';
          }
        }
        if (text != null && text.trim().isNotEmpty) {
          vals[col] = text;
          types[col] = kind;
        }
      }
      if (vals.isNotEmpty) {
        rawRows[rnum] = vals;
        rawTypes[rnum] = types;
        if (dates.isNotEmpty) serialDates[rnum] = dates;
      }
    }

    final sortedRowNums = rawRows.keys.toList()..sort();
    var headerRowNum = 4;
    for (final rnum in sortedRowNums.take(10)) {
      final joined = rawRows[rnum]!.values.join(' ').toLowerCase();
      if (joined.contains('name of child') || joined.contains('sr. no')) {
        headerRowNum = rnum;
        break;
      }
    }

    final headers = rawRows[headerRowNum] ?? const <String, String>{};
    final mapping = _detectColumnMapping(headers);
    final warnings = <String>[];

    final weightCol = mapping[WorkbookField.weight];
    final weightHeaderSaysGrams = weightCol != null &&
        (headers[weightCol]?.toLowerCase().contains('gm') ?? false);

    String? currentMonthBanner;
    ({int year, int month})? currentMonthParsed;
    final monthBanners = <({int rowNumber, String label})>[];
    var blankTemplates = 0;
    final dataRows = <ParsedWorkbookRow>[];
    final weightSamples = <double>[];

    for (final rnum in sortedRowNums) {
      if (rnum <= headerRowNum) continue;
      final row = rawRows[rnum]!;
      final rTypes = rawTypes[rnum] ?? const <String, String>{};
      final rDates = serialDates[rnum] ?? const <String, DateTime>{};

      final aVal = (row['A'] ?? '').trim();
      final otherColsCount = row.keys.where((k) => k != 'A').length;

      final isBanner =
          (otherColsCount == 0 && aVal.isNotEmpty && int.tryParse(aVal) == null) ||
              (mergedBannerRows.contains(rnum) && aVal.isNotEmpty);
      if (isBanner) {
        currentMonthBanner = aVal;
        currentMonthParsed = _parseMonthBanner(aVal);
        monthBanners.add((rowNumber: rnum, label: aVal));
        continue;
      }

      if (otherColsCount == 0 && int.tryParse(aVal) != null) {
        blankTemplates++;
        continue;
      }

      String? getVal(WorkbookField f) {
        final col = mapping[f];
        return col == null ? null : row[col]?.trim();
      }

      final issues = <String>[];
      final childName = getVal(WorkbookField.childName);
      if (childName == null || childName.isEmpty) {
        issues.add('MISSING_CHILD_NAME');
      }

      // DOB
      final dobCol = mapping[WorkbookField.dob];
      final dobRaw = dobCol == null ? null : row[dobCol];
      DateTime? dob = dobCol == null ? null : rDates[dobCol];
      if (dob == null && dobRaw != null && dobRaw.trim().isNotEmpty) {
        dob = tryParseUserDate(dobRaw);
        if (dob == null) issues.add('MALFORMED_DOB:$dobRaw');
      }
      if (childName != null && dob == null && (dobRaw == null || dobRaw.trim().isEmpty)) {
        issues.add('MISSING_DOB');
      }

      // Visit date & ADR-012 cycle classification (Apr–Sep = VISIT_1, Oct–Mar = VISIT_2)
      final visitCol = mapping[WorkbookField.visitDate];
      final visitRaw = visitCol == null ? null : row[visitCol];
      DateTime? visitDateDay = visitCol == null ? null : rDates[visitCol];
      if (visitDateDay != null) {
        visitDateDay = alignExcelDateToBanner(
          visitDateDay,
          bannerMonth: currentMonthParsed?.month,
        );
      } else if (visitRaw != null && visitRaw.trim().isNotEmpty) {
        visitDateDay = tryParseVisitDateWithBanner(
          visitRaw,
          bannerMonth: currentMonthParsed?.month,
        );
        if (visitDateDay == null) {
          issues.add('MALFORMED_VISIT_DATE:$visitRaw');
        } else if (RegExp(r'^\d{1,2}[/\-]\d{2}0(20\d{2})$')
            .hasMatch(visitRaw.trim())) {
          issues.add('FIXED_TYPO_VISIT_DATE:$visitRaw');
        }
      }

      final monthRef = currentMonthParsed ??
          (visitDateDay != null
              ? (year: visitDateDay.year, month: visitDateDay.month)
              : (year: 2026, month: 4));

      final visitType = (monthRef.month >= 4 && monthRef.month <= 9)
          ? ScreeningCycleType.visit1
          : ScreeningCycleType.visit2;

      final useMonthOnly = (visitDateDay == null) ||
          (monthOnlyForVisit2FollowUps && visitType == ScreeningCycleType.visit2);
      final anchorMonthDate = DateTime.utc(monthRef.year, monthRef.month, 1);
      final resolvedDate = useMonthOnly ? anchorMonthDate : visitDateDay;
      final datePrecision = useMonthOnly ? 'MONTH' : 'DAY';
      final monthLabel =
          useMonthOnly ? formatMonthYear(anchorMonthDate) : null;

      final genderRaw = getVal(WorkbookField.gender);
      final genderCode = normaliseGenderCode(genderRaw);
      if (childName != null && genderCode == 'UNKNOWN') {
        issues.add('MISSING_OR_UNKNOWN_GENDER');
      }

      final immCol = mapping[WorkbookField.immunized];
      if (immCol != null && rTypes[immCol] == 'excel_date') {
        issues.add('STRAY_DATE_IN_IMMUNIZATION');
      }
      final immCode = normaliseTriStateCode(getVal(WorkbookField.immunized));
      final oedemaCode = normaliseTriStateCode(getVal(WorkbookField.oedema));

      final heightCm = _tryParseDouble(getVal(WorkbookField.heightCm));
      final weightNum = _tryParseDouble(getVal(WorkbookField.weight));
      final muacCm = _tryParseDouble(getVal(WorkbookField.muacCm));
      final hcCm = _tryParseDouble(getVal(WorkbookField.headCircumferenceCm));

      if (weightNum != null) weightSamples.add(weightNum);
      if (heightCm != null && (heightCm < 40 || heightCm > 140)) {
        issues.add('HEIGHT_OUTLIER:$heightCm');
      }
      if (weightNum != null && (weightNum < 2 || weightNum > 40)) {
        issues.add('WEIGHT_OUTLIER:$weightNum');
      }
      if (muacCm != null && (muacCm < 6 || muacCm > 25)) {
        issues.add('MUAC_OUTLIER:$muacCm');
      }

      final sdScoreRaw = getVal(WorkbookField.sdScore);
      if (sdScoreRaw != null && sdScoreRaw.isNotEmpty) {
        final normSd = sdScoreRaw.toLowerCase().replaceAll(' ', '');
        if (normSd == 'n' || normSd == '<-13') {
          issues.add('ANOMALOUS_SD_SCORE:$sdScoreRaw');
        }
      }

      final samFlag = normaliseTriStateCode(getVal(WorkbookField.samFlag));
      final mamFlag = normaliseTriStateCode(getVal(WorkbookField.mamFlag));
      final NutritionalClassification classification;
      if (samFlag == 'YES' && mamFlag == 'YES') {
        classification = NutritionalClassification.notAssessed;
        issues.add('CONFLICTING_SAM_MAM_FLAGS');
      } else if (samFlag == 'YES') {
        classification = NutritionalClassification.sam;
      } else if (mamFlag == 'YES') {
        classification = NutritionalClassification.mam;
      } else if (sheetName.toUpperCase().contains('SAM') && samFlag != 'NO') {
        classification = NutritionalClassification.sam;
      } else if (sheetName.toUpperCase().contains('MAM') && mamFlag != 'NO') {
        classification = NutritionalClassification.mam;
      } else {
        classification = NutritionalClassification.notAssessed;
      }

      if (classification == NutritionalClassification.sam &&
          sdScoreRaw != null &&
          sdScoreRaw.trim() == '<-2') {
        issues.add('SAM_WITH_SD_LT_MINUS2');
      }

      final referredRaw = getVal(WorkbookField.referred);
      final whereReferRaw = getVal(WorkbookField.whereRefer);
      if ((whereReferRaw?.isNotEmpty ?? false) &&
          (referredRaw == null || referredRaw.isEmpty)) {
        issues.add('REFERRAL_FLAG_BLANK_WITH_WHERE_REFER');
      }

      final fpInput = [
        sheetName.toUpperCase(),
        normaliseNameForComparison(childName ?? ''),
        dob?.toIso8601String().split('T').first ?? (dobRaw ?? ''),
        datePrecision == 'MONTH'
            ? (monthLabel ?? '')
            : resolvedDate.toIso8601String().split('T').first,
        normaliseLocationForComparison(getVal(WorkbookField.awc) ?? ''),
        heightCm?.toString() ?? '',
        weightNum?.toString() ?? '',
        muacCm?.toString() ?? '',
        classification.code,
      ].join('|');
      final rowFp = sha256.convert(utf8.encode(fpInput)).toString();

      dataRows.add(
        ParsedWorkbookRow(
          sheetName: sheetName,
          rowNumber: rnum,
          rowFingerprint: rowFp,
          monthBannerRaw: currentMonthBanner,
          screeningYear: defaultScreeningYear,
          visitType: visitType,
          screeningDate: resolvedDate,
          screeningDatePrecision: datePrecision,
          screeningMonthLabel: monthLabel,
          rawCellsByCol: Map.unmodifiable(row),
          rawCellTypesByCol: Map.unmodifiable(rTypes),
          childNameRaw: childName,
          blockRaw: getVal(WorkbookField.block),
          beetRaw: getVal(WorkbookField.beet),
          phcRaw: getVal(WorkbookField.phc),
          subcenterRaw: getVal(WorkbookField.subcenter),
          awcRaw: getVal(WorkbookField.awc),
          dob: dob,
          dobRaw: dobRaw,
          genderCode: genderCode,
          ageRaw: getVal(WorkbookField.ageRaw),
          immunizationCode: immCode,
          oedemaCode: oedemaCode,
          heightCm: heightCm,
          weightRawNumeric: weightNum,
          muacCm: muacCm,
          headCircumferenceCm: hcCm,
          sdScoreRaw: sdScoreRaw,
          classification: classification,
          defectsCode: getVal(WorkbookField.defectsCode),
          deficienciesCode: getVal(WorkbookField.deficienciesCode),
          diseasesCode: getVal(WorkbookField.diseasesCode),
          delaysCode: getVal(WorkbookField.delaysCode),
          otherObservations: getVal(WorkbookField.otherObservations),
          treatmentRaw: getVal(WorkbookField.treatment),
          referredRaw: referredRaw,
          feedbackRaw: getVal(WorkbookField.feedback),
          remarksRaw: getVal(WorkbookField.remarks),
          whereReferRaw: whereReferRaw,
          issues: issues,
        ),
      );
    }

    final weightSorted = [...weightSamples]..sort();
    final medianWeight = weightSorted.isEmpty
        ? null
        : weightSorted[weightSorted.length ~/ 2];
    final weightLooksLikeKg =
        medianWeight != null && medianWeight > 2 && medianWeight < 40;
    if (weightHeaderSaysGrams && weightLooksLikeKg) {
      warnings.add(
        'Header says "Weight (in gms)" but median value is $medianWeight (looks like kilograms). Confirm unit before importing.',
      );
    }
    final invalidCount = dataRows.where((r) => r.isInvalid).length;
    if (invalidCount > 0) {
      warnings.add(
        '$invalidCount row(s) missing child name — flagged as Invalid instead of silently skipped.',
      );
    }
    final outlierCount = dataRows
        .where((r) => r.issues.any((i) => i.contains('OUTLIER')))
        .length;
    if (outlierCount > 0) {
      warnings.add(
        '$outlierCount row(s) have numeric outlier measurements (Height/Weight/MUAC) flagged for review.',
      );
    }

    return ParsedWorksheet(
      name: sheetName,
      headerRowNumber: headerRowNum,
      columnHeadersByLetter: headers,
      autoColumnMapping: mapping,
      monthBanners: monthBanners,
      blankTemplateRowCount: blankTemplates,
      dataRows: dataRows,
      weightHeaderSaysGrams: weightHeaderSaysGrams,
      weightLooksLikeKilograms: weightLooksLikeKg,
      warnings: warnings,
    );
  }

  Map<WorkbookField, String> _detectColumnMapping(
    Map<String, String> headers,
  ) {
    final map = <WorkbookField, String>{};
    for (final entry in headers.entries) {
      final h = normaliseNameForComparison(entry.value);
      final col = entry.key;
      if (h.startsWith('sr no')) {
        map[WorkbookField.srNo] = col;
      } else if (h.contains('block')) {
        map[WorkbookField.block] = col;
      } else if (h.contains('beet') || h.contains('beat')) {
        map[WorkbookField.beet] = col;
      } else if (h.contains('phc')) {
        map[WorkbookField.phc] = col;
      } else if (h.contains('subcenter') || h.contains('sub center')) {
        map[WorkbookField.subcenter] = col;
      } else if (h.contains('awc')) {
        map[WorkbookField.awc] = col;
      } else if (h.contains('name of child')) {
        map[WorkbookField.childName] = col;
      } else if (h.contains('date of birth')) {
        map[WorkbookField.dob] = col;
      } else if (h.contains('date of visit')) {
        map[WorkbookField.visitDate] = col;
      } else if (h.contains('gender')) {
        map[WorkbookField.gender] = col;
      } else if (h.startsWith('age of child')) {
        map[WorkbookField.ageRaw] = col;
      } else if (h.contains('immun')) {
        map[WorkbookField.immunized] = col;
      } else if (h.contains('odema') || h.contains('oedema')) {
        map[WorkbookField.oedema] = col;
      } else if (h.contains('height')) {
        map[WorkbookField.heightCm] = col;
      } else if (h.contains('weight')) {
        map[WorkbookField.weight] = col;
      } else if (h.contains('sd score')) {
        map[WorkbookField.sdScore] = col;
      } else if (h.contains('muac')) {
        map[WorkbookField.muacCm] = col;
      } else if (h.contains('head circumference')) {
        map[WorkbookField.headCircumferenceCm] = col;
      } else if (h.startsWith('sam')) {
        map[WorkbookField.samFlag] = col;
      } else if (h.startsWith('mam')) {
        map[WorkbookField.mamFlag] = col;
      } else if (h.contains('defects')) {
        map[WorkbookField.defectsCode] = col;
      } else if (h.contains('deficiencies')) {
        map[WorkbookField.deficienciesCode] = col;
      } else if (h.contains('diseases')) {
        map[WorkbookField.diseasesCode] = col;
      } else if (h.contains('developmental')) {
        map[WorkbookField.delaysCode] = col;
      } else if (h.startsWith('other')) {
        map[WorkbookField.otherObservations] = col;
      } else if (h.contains('teatment') || h.contains('treatment')) {
        map[WorkbookField.treatment] = col;
      } else if (h.contains('referred to higher')) {
        map[WorkbookField.referred] = col;
      } else if (h.contains('feedback')) {
        map[WorkbookField.feedback] = col;
      } else if (h.contains('remarks')) {
        map[WorkbookField.remarks] = col;
      } else if (h.contains('where refer')) {
        map[WorkbookField.whereRefer] = col;
      }
    }
    return map;
  }

  DateTime? _excelSerialToDate(String raw) {
    final serial = double.tryParse(raw.trim());
    if (serial == null) return null;
    final days = serial.floor();
    if (days < 1 || days > 80000) return null;
    return DateTime.utc(1899, 12, 30).add(Duration(days: days));
  }

  ({int year, int month})? _parseMonthBanner(String raw) {
    final cleaned = normaliseNameForComparison(raw);
    final yearMatch = RegExp(r'(20\d{2})').firstMatch(cleaned);
    final year = yearMatch == null ? 2026 : int.parse(yearMatch.group(1)!);
    const prefixes = [
      ('apr', 4),
      ('may', 5),
      ('jun', 6),
      ('jul', 7),
      ('aug', 8),
      ('sep', 9),
      ('oct', 10),
      ('nov', 11),
      ('dec', 12),
      ('jan', 1),
      ('feb', 2),
      ('mar', 3),
    ];
    for (final (p, m) in prefixes) {
      if (cleaned.contains(p)) return (year: year, month: m);
    }
    return null;
  }

  double? _tryParseDouble(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    return double.tryParse(raw.trim());
  }
}

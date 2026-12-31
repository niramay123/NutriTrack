import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutritrack_mobile/core/database/app_database.dart';
import 'package:nutritrack_mobile/core/database/bootstrap.dart';
import 'package:nutritrack_mobile/core/database/local_repositories.dart';
import 'package:nutritrack_mobile/core/utils/date_age_utils.dart';
import 'package:nutritrack_mobile/core/utils/duplicate_matcher.dart';
import 'package:nutritrack_mobile/core/utils/normaliser.dart';
import 'package:nutritrack_mobile/features/imports/duplicate_review_service.dart';
import 'package:nutritrack_mobile/features/imports/import_service.dart';
import 'package:nutritrack_mobile/features/imports/xlsx_reader.dart';
import 'package:nutritrack_mobile/shared/domain/nutritrack_enums.dart';
import 'package:path/path.dart' as p;

Future<(AppDatabase, LocalChildrenRepository, LocalScreeningRepository, ExcelImportService, DuplicateReviewService)>
    _setupEnv() async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final db = AppDatabase(NativeDatabase.memory());
  await bootstrapDatabase(db);
  final children = LocalChildrenRepository(db: db, deviceId: 'PH4-DEV1');
  final screenings = LocalScreeningRepository(db: db, deviceId: 'PH4-DEV1');
  final importer = ExcelImportService(
    db: db,
    childrenRepo: children,
    screeningRepo: screenings,
    deviceId: 'PH4-DEV1',
  );
  final reviewer = DuplicateReviewService(
    db: db,
    childrenRepo: children,
    screeningRepo: screenings,
    deviceId: 'PH4-DEV1',
  );
  return (db, children, screenings, importer, reviewer);
}

ParsedWorkbookRow _syntheticRow({
  required String sheet,
  required int rowNumber,
  required String name,
  required String monthBanner,
  required ScreeningCycleType visitType,
  required DateTime screeningDate,
  String datePrecision = 'DAY',
  String? monthLabel,
  String awc = 'Dhanpur 3',
  DateTime? dob,
  String gender = 'M',
  NutritionalClassification classification = NutritionalClassification.sam,
  double? weight = 10.5,
  double? height = 92.0,
  double? muac = 12.6,
  String fpSuffix = '',
}) {
  return ParsedWorkbookRow(
    sheetName: sheet,
    rowNumber: rowNumber,
    rowFingerprint: 'fp-$sheet-$rowNumber-$name-$fpSuffix',
    monthBannerRaw: monthBanner,
    screeningYear: '2026-27',
    visitType: visitType,
    screeningDate: screeningDate,
    screeningDatePrecision: datePrecision,
    screeningMonthLabel: monthLabel,
    rawCellsByCol: {
      'F': awc,
      'G': name,
      if (dob != null) 'H': formatDisplayDate(dob),
      'J': gender,
      if (height != null) 'N': height.toString(),
      if (weight != null) 'O': weight.toString(),
      if (muac != null) 'Q': muac.toString(),
    },
    rawCellTypesByCol: const {},
    childNameRaw: name,
    blockRaw: 'Taloda',
    beetRaw: 'Pratappur',
    phcRaw: 'Pratappur',
    subcenterRaw: 'Dhanpur',
    awcRaw: awc,
    dob: dob,
    dobRaw: dob == null ? null : formatDisplayDate(dob),
    genderCode: normaliseGenderCode(gender),
    ageRaw: null,
    immunizationCode: 'YES',
    oedemaCode: 'NO',
    heightCm: height,
    weightRawNumeric: weight,
    muacCm: muac,
    headCircumferenceCm: null,
    sdScoreRaw: classification == NutritionalClassification.sam ? '<-3' : '<-2',
    classification: classification,
    defectsCode: null,
    deficienciesCode: null,
    diseasesCode: null,
    delaysCode: null,
    otherObservations: null,
    treatmentRaw: null,
    referredRaw: null,
    feedbackRaw: null,
    remarksRaw: null,
    whereReferRaw: 'NRC',
    issues: const [],
  );
}

void main() {
  test('Real SAM_MAM 26-27.xlsx parses both sheets independently with ADR-012 & outlier warnings',
      () {
    final wbFile = File(
      p.join(Directory.current.parent.path, 'docs', 'source-data', 'SAM_MAM 26-27.xlsx'),
    );
    expect(wbFile.existsSync(), isTrue, reason: 'Source workbook must exist');

    final bytes = wbFile.readAsBytesSync();
    final parsed = const XlsxWorkbookReader().parseBytes(
      bytes: bytes,
      fileName: 'SAM_MAM 26-27.xlsx',
      monthOnlyForVisit2FollowUps: true,
    );

    expect(parsed.sheets.length, 2);
    final sam = parsed.sheets.firstWhere((s) => s.name == 'SAM');
    final mam = parsed.sheets.firstWhere((s) => s.name == 'MAM');

    // Independent column mapping (SAM 30 cols vs MAM 29 cols shifted left at R-AC)
    expect(sam.columnHeadersByLetter.length, 30);
    expect(mam.columnHeadersByLetter.length, 29);
    expect(sam.autoColumnMapping[WorkbookField.headCircumferenceCm], 'R');
    expect(mam.autoColumnMapping[WorkbookField.headCircumferenceCm], isNull);
    expect(sam.autoColumnMapping[WorkbookField.samFlag], 'S');
    expect(mam.autoColumnMapping[WorkbookField.samFlag], 'R');

    // Real counts
    expect(sam.dataRows.where((r) => r.hasChildName).length, 117);
    expect(sam.dataRows.where((r) => r.isInvalid).length, 12);
    expect(mam.dataRows.where((r) => r.hasChildName).length, 1008);
    expect(mam.dataRows.where((r) => r.isInvalid).length, 7);

    // Weight unit anomaly & outliers flagged (never silently ignored!)
    expect(sam.weightHeaderSaysGrams, isTrue);
    expect(sam.weightLooksLikeKilograms, isTrue);
    expect(
      mam.dataRows.any((r) => r.issues.any((i) => i.startsWith('HEIGHT_OUTLIER'))),
      isTrue,
    );
    expect(
      mam.dataRows.any((r) => r.issues.any((i) => i.startsWith('WEIGHT_OUTLIER'))),
      isTrue,
    );
    expect(
      mam.dataRows.any((r) => r.issues.any((i) => i.startsWith('MUAC_OUTLIER'))),
      isTrue,
    );
    expect(
      mam.dataRows.any((r) => r.issues.any((i) => i.contains('06-0602026'))),
      isTrue,
    );

    // ADR-012 cycle & month-only follow-up date precision verification
    final v1Rows = sam.dataRows.where((r) => r.hasChildName && r.visitType == ScreeningCycleType.visit1).toList();
    final v2Rows = sam.dataRows.where((r) => r.hasChildName && r.visitType == ScreeningCycleType.visit2).toList();
    expect(v1Rows, isNotEmpty);
    expect(v2Rows, isNotEmpty);
    expect(v2Rows.every((r) => r.screeningDatePrecision == 'MONTH'), isTrue);
    expect(v2Rows.every((r) => r.screeningMonthLabel != null), isTrue);
  });

  test('Import idempotency, ADR-012 Visit 2 same-child follow-up, alias, different & merge',
      () async {
    final (db, children, screenings, importer, reviewer) = await _setupEnv();
    addTearDown(() async => db.close());

    final v1Lucky = _syntheticRow(
      sheet: 'SAM',
      rowNumber: 6,
      name: 'Lucky Patil',
      monthBanner: 'April.2026',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 4, 15),
      dob: DateTime.utc(2022, 5, 10),
    );
    final v2LackyFollowUp = _syntheticRow(
      sheet: 'MAM',
      rowNumber: 1030,
      name: 'Lacky Patil',
      monthBanner: 'Oct.2026',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 10, 1),
      datePrecision: 'MONTH',
      monthLabel: 'Oct 2026',
      awc: 'AWC DHANPUR 3',
      dob: DateTime.utc(2022, 5, 10),
      classification: NutritionalClassification.mam,
    );
    final v2LuckyExactFollowUp = _syntheticRow(
      sheet: 'MAM',
      rowNumber: 1031,
      name: 'Lucky Patil',
      monthBanner: 'Nov.2026',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 11, 1),
      datePrecision: 'MONTH',
      monthLabel: 'Nov 2026',
      awc: 'AWC DHANPUR 3',
      dob: DateTime.utc(2022, 5, 10),
      classification: NutritionalClassification.mam,
    );
    final twinSavita = _syntheticRow(
      sheet: 'SAM',
      rowNumber: 76,
      name: 'Savita Ashok Padvi',
      monthBanner: 'June.2026',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 6, 10),
      awc: 'Navagaon No.2',
      dob: DateTime.utc(2022, 1, 24),
      gender: 'F',
    );
    final twinRavita = _syntheticRow(
      sheet: 'SAM',
      rowNumber: 77,
      name: 'Ravita Ashok Padvi',
      monthBanner: 'June.2026',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 6, 10),
      awc: 'Navagaon 2',
      dob: DateTime.utc(2022, 1, 24),
      gender: 'F',
    );

    final wb = ParsedWorkbook(
      fileName: 'test.xlsx',
      fileSizeBytes: 1234,
      fileSha256: 'sha-test-001',
      sheets: [
        ParsedWorksheet(
          name: 'SAM',
          headerRowNumber: 4,
          columnHeadersByLetter: const {},
          autoColumnMapping: const {},
          monthBanners: const [],
          blankTemplateRowCount: 0,
          dataRows: [v1Lucky, twinSavita, twinRavita],
          weightHeaderSaysGrams: true,
          weightLooksLikeKilograms: true,
          warnings: const [],
        ),
        ParsedWorksheet(
          name: 'MAM',
          headerRowNumber: 4,
          columnHeadersByLetter: const {},
          autoColumnMapping: const {},
          monthBanners: const [],
          blankTemplateRowCount: 0,
          dataRows: [v2LackyFollowUp, v2LuckyExactFollowUp],
          weightHeaderSaysGrams: true,
          weightLooksLikeKilograms: true,
          warnings: const [],
        ),
      ],
    );

    // 1st import (ADR-014): all 3 Visit 1 children (incl. both twins separately)
    // registered; exact Visit 2 Lucky auto-attached; fuzzy Lacky queued!
    final s1 = await importer.commitWorkbook(
      workbook: wb,
      treatWeightValuesAsKg: true,
    );
    expect(s1.duplicateBatchDetected, isFalse);
    expect(s1.newChildren, 3);
    expect(s1.confirmedMatches, 1);
    expect(s1.newScreenings, 4);
    expect(s1.potentialDuplicates, 1);

    // Re-import identical workbook: ZERO duplicates!
    final s2 = await importer.commitWorkbook(
      workbook: wb,
      treatWeightValuesAsKg: true,
    );
    expect(s2.duplicateBatchDetected, isTrue);
    expect(s2.newChildren, 0);
    expect(s2.newScreenings, 0);

    final pending = await reviewer.listPendingDetails();
    expect(pending.length, 1);

    // Confirm Lacky == Lucky -> Visit 2 month-only follow-up attached to SAME permanent ID + alias added!
    final lackyCand = pending.single;
    await reviewer.resolveCandidate(
      candidateId: lackyCand.candidate.id,
      decision: DuplicateDecisionType.sameChild,
    );
    final luckyProfile =
        await children.getProfileDetail(lackyCand.targetChild.id);
    expect(luckyProfile!.screenings.length, 3);
    expect(luckyProfile.screenings.first.screeningDatePrecision, 'MONTH');
    expect(luckyProfile.screenings.first.screeningMonthLabel, 'Nov 2026');
    expect(luckyProfile.screenings[1].screeningDatePrecision, 'MONTH');
    expect(luckyProfile.screenings[1].screeningMonthLabel, 'Oct 2026');
    expect(luckyProfile.screenings.last.visitType, 'VISIT_1');
    expect(luckyProfile.aliases, contains('Lacky Patil'));
    expect((await children.search('Lacky')).single.id, luckyProfile.id);

    final allActive = await (db.select(db.children)
          ..where((c) => c.mergedIntoChildId.isNull()))
        .get();
    expect(allActive.length, 3); // Lucky, Savita, Ravita

    // Controlled transactional merge preserves 100% of screening records & old ID alias!
    final savita = allActive.firstWhere((c) => c.displayName.startsWith('Savita'));
    final ravita = allActive.firstWhere((c) => c.displayName.startsWith('Ravita'));
    expect(savita.permanentChildId, isNot(ravita.permanentChildId));
    final dupChild = await children.registerChild(
      displayName: 'Lucky Patil Dup',
      currentAwcId: savita.currentAwcId,
      registrationDate: DateTime.utc(2026, 12, 1),
    );
    await screenings.addScreening(
      childId: dupChild.id,
      awcId: savita.currentAwcId,
      cycleId: 'cyc-2026-27-add',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.additional,
      screeningDate: DateTime.utc(2026, 12, 1),
      screeningDatePrecision: 'MONTH',
      screeningMonthLabel: 'Dec 2026',
      classification: NutritionalClassification.normal,
    );

    final preview = await reviewer.previewMerge(
      sourceChildId: dupChild.id,
      targetChildId: luckyProfile.id,
    );
    expect(preview.screeningCount, 1);

    await reviewer.mergeChildren(
      sourceChildId: dupChild.id,
      targetChildId: luckyProfile.id,
      reason: 'Confirmed duplicate manual entry',
    );
    final mergedTarget = await children.getProfileDetail(luckyProfile.id);
    expect(mergedTarget!.screenings.length, 4); // ZERO lost screenings (3 + 1)!
    expect(
      (await children.findByPermanentId(dupChild.permanentChildId))?.id,
      luckyProfile.id,
    );
  });

  test('Real SAM_MAM 26-27.xlsx commits all 829 Visit 1 children & 39 exact Visit 2 follow-ups',
      () async {
    final wbFile = File(
      p.join(Directory.current.parent.path, 'docs', 'source-data', 'SAM_MAM 26-27.xlsx'),
    );
    final parsed = const XlsxWorkbookReader().parseBytes(
      bytes: wbFile.readAsBytesSync(),
      fileName: 'SAM_MAM 26-27.xlsx',
      monthOnlyForVisit2FollowUps: true,
    );
    final (db, children, _, importer, reviewer) = await _setupEnv();
    addTearDown(() async => db.close());

    final summary = await importer.commitWorkbook(
      workbook: parsed,
      treatWeightValuesAsKg: true,
    );
    expect(summary.duplicateBatchDetected, isFalse);
    expect(summary.invalidRows, 19);
    // All 829 Visit 1 rows (90 SAM + 739 MAM) + 179 genuinely new Visit 2 rows
    expect(summary.newChildren, 1008);
    expect(summary.confirmedMatches, 39);
    expect(summary.newScreenings, 1047);
    expect(summary.potentialDuplicates, 78);

    // Confirm twins stay separate permanent child IDs
    final savita = await children.search('Savita Ashok Padvi');
    final ravita = await children.search('Ravita Ashok Padvi');
    expect(savita.length, 1);
    expect(ravita.length, 1);
    expect(savita.single.permanentChildId, isNot(ravita.single.permanentChildId));

    final rahul = await children.search('Rahul Navalsing Padvi');
    final raghav = await children.search('Raghav Navalsing Padvi');
    expect(rahul.length, 1);
    expect(raghav.length, 1);
    expect(rahul.single.permanentChildId, isNot(raghav.single.permanentChildId));

    // Confirm pending candidates only hold genuine near-matches (not 1,000+)
    final pending = await reviewer.listPendingDetails();
    expect(pending, isNotEmpty);

    // Confirm every Visit 2 screening carries month-only precision (ADR-012)
    final v2Screenings = await (db.select(db.screeningRecords)
          ..where((s) => s.visitType.equals(ScreeningCycleType.visit2.code)))
        .get();
    expect(v2Screenings.length, 218); // 179 new + 39 matched follow-ups
    expect(
      v2Screenings.every((s) => s.screeningDatePrecision == 'MONTH' && s.screeningMonthLabel != null),
      isTrue,
    );

    // Confirm idempotent re-import skips everything
    final second = await importer.commitWorkbook(
      workbook: parsed,
      treatWeightValuesAsKg: true,
    );
    expect(second.duplicateBatchDetected, isTrue);
    expect(second.newChildren, 0);

    // Batch multi-select confirmation: link Yogeshwari + Rameshvari in one call
    final yog = pending.firstWhere(
      (p) => (p.sourcePayload['cells'] as Map)['G']
          .toString()
          .toLowerCase()
          .contains('yogeshvari'),
    );
    final ram = pending.firstWhere(
      (p) => (p.sourcePayload['cells'] as Map)['G']
          .toString()
          .toLowerCase()
          .contains('rameshvari'),
    );
    final batchRes = await reviewer.resolveBatchAsSame(
      candidateIds: [yog.candidate.id, ram.candidate.id],
    );
    expect(batchRes.linkedCount, 2);
    expect(batchRes.skippedCount, 0);

    final yogProfile = await children.getProfileDetail(yog.targetChild.id);
    expect(yogProfile!.screenings.length, 2); // Visit 1 (May 2026) + Visit 2 (Nov 2026)
    expect(
      yogProfile.screenings.any((s) =>
          s.visitType == 'VISIT_2' &&
          s.screeningDate.year == 2026 &&
          s.screeningDate.month == 11 &&
          s.screeningDatePrecision == 'DAY'),
      isTrue,
    );
    expect(
      yogProfile.aliases.any((a) => a.toUpperCase().contains('YOGESHVARI')),
      isTrue,
    );

    // Attempting to link the same already-linked candidate again skips safely
    final repeatRes = await reviewer.resolveBatchAsSame(
      candidateIds: [yog.candidate.id],
    );
    expect(repeatRes.linkedCount, 0);
    expect(repeatRes.skippedCount, 1);
  });

  test('Remaining Part F10 cases: guardian mismatch, different AWC, extra spaces',
      () {
    const matcher = DuplicateMatcher();

    final diffGuard = matcher.evaluatePair(
      MatchSubject(
        name: 'Amit Sharma',
        dob: DateTime.utc(2022, 4, 1),
        guardianName: 'Ramesh Sharma',
        awcId: 'a1',
      ),
      ExistingMatchTarget(
        childId: 'c1',
        permanentChildId: 'NT-1',
        displayName: 'Amit Sharma',
        subject: MatchSubject(
          name: 'Amit Sharma',
          dob: DateTime.utc(2022, 4, 1),
          guardianName: 'Suresh Verma',
          awcId: 'a1',
        ),
      ),
    );
    expect(diffGuard!.hasContradiction, isTrue);
    expect(diffGuard.reasons, contains('Different guardian name (!)'));

    final diffAwcNoDob = matcher.evaluatePair(
      const MatchSubject(name: 'Riya Shinde', awcNameRaw: 'Alwan'),
      const ExistingMatchTarget(
        childId: 'c2',
        permanentChildId: 'NT-2',
        displayName: 'Riya Shinde',
        subject: MatchSubject(name: 'Riya Shinde', awcNameRaw: 'Dhanpur 1'),
      ),
    );
    expect(diffAwcNoDob!.tier, isNot(DuplicateConfidenceTier.high));
    expect(diffAwcNoDob.reasons, contains('Different Anganwadi Centre'));

    final extraSpaces = matcher.evaluatePair(
      const MatchSubject(name: '  Anukesh   Ganesh-Valvi. '),
      const ExistingMatchTarget(
        childId: 'c3',
        permanentChildId: 'NT-3',
        displayName: 'Anukesh Ganesh Valvi',
        subject: MatchSubject(name: 'Anukesh Ganesh Valvi'),
      ),
    );
    expect(extraSpaces!.reasons, contains('Exact name match'));
  });
}

import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:nutritrack_mobile/core/database/app_database.dart';
import 'package:nutritrack_mobile/core/database/bootstrap.dart';
import 'package:nutritrack_mobile/core/database/local_repositories.dart';
import 'package:nutritrack_mobile/core/utils/date_age_utils.dart';
import 'package:nutritrack_mobile/core/utils/normaliser.dart';
import 'package:nutritrack_mobile/features/imports/duplicate_review_service.dart';
import 'package:nutritrack_mobile/features/imports/import_service.dart';
import 'package:nutritrack_mobile/features/imports/xlsx_reader.dart';
import 'package:nutritrack_mobile/shared/domain/nutritrack_enums.dart';

ParsedWorkbookRow _makeRow({
  required String sheet,
  required int rowNum,
  required String name,
  required String banner,
  required ScreeningCycleType visit,
  required DateTime date,
  required String awc,
  required DateTime dob,
  required String gender,
}) {
  return ParsedWorkbookRow(
    sheetName: sheet,
    rowNumber: rowNum,
    rowFingerprint: 'fp-multi-$sheet-$rowNum-$name',
    monthBannerRaw: banner,
    screeningYear: '2026-27',
    visitType: visit,
    screeningDate: date,
    screeningDatePrecision: visit == ScreeningCycleType.visit2 ? 'MONTH' : 'DAY',
    screeningMonthLabel:
        visit == ScreeningCycleType.visit2 ? formatMonthYear(date) : null,
    rawCellsByCol: {
      'F': awc,
      'G': name,
      'H': formatDisplayDate(dob),
      'J': gender,
      'N': '92',
      'O': '11.4',
      'Q': '12.6',
    },
    rawCellTypesByCol: const {},
    childNameRaw: name,
    blockRaw: 'Taloda',
    beetRaw: 'Pratappur',
    phcRaw: 'Pratappur',
    subcenterRaw: 'Dhanpur',
    awcRaw: awc,
    dob: dob,
    dobRaw: formatDisplayDate(dob),
    genderCode: normaliseGenderCode(gender),
    ageRaw: null,
    immunizationCode: 'YES',
    oedemaCode: 'NO',
    heightCm: 92,
    weightRawNumeric: 11.4,
    muacCm: 12.6,
    headCircumferenceCm: null,
    sdScoreRaw: '<-2',
    classification: sheet == 'SAM'
        ? NutritionalClassification.sam
        : NutritionalClassification.mam,
    defectsCode: null,
    deficienciesCode: null,
    diseasesCode: null,
    delaysCode: null,
    otherObservations: null,
    treatmentRaw: null,
    referredRaw: null,
    feedbackRaw: null,
    remarksRaw: null,
    whereReferRaw: null,
    issues: const [],
  );
}

Future<
    ({
      AppDatabase db,
      LocalChildrenRepository children,
      LocalScreeningRepository screenings,
      ExcelImportService importer,
      DuplicateReviewService review,
    })> _setupMultiCandidateDb() async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  await bootstrapDatabase(db);
  final children = LocalChildrenRepository(db: db, deviceId: 'MC-DEV');
  final screenings = LocalScreeningRepository(db: db, deviceId: 'MC-DEV');
  final importer = ExcelImportService(
    db: db,
    childrenRepo: children,
    screeningRepo: screenings,
    deviceId: 'MC-DEV',
  );
  final review = DuplicateReviewService(
    db: db,
    childrenRepo: children,
    screeningRepo: screenings,
    deviceId: 'MC-DEV',
  );

  // Two existing Visit 1 children with similar names & same DOB/AWC, plus a
  // single Visit 2 row that produces 2 candidate cards for the same importRowId.
  final wb = ParsedWorkbook(
    fileName: 'multi.xlsx',
    fileSizeBytes: 512,
    fileSha256: 'sha-multi-001',
    sheets: [
      ParsedWorksheet(
        name: 'MAM',
        headerRowNumber: 4,
        columnHeadersByLetter: const {},
        autoColumnMapping: const {},
        monthBanners: const [],
        blankTemplateRowCount: 0,
        dataRows: [
          _makeRow(
            sheet: 'MAM',
            rowNum: 10,
            name: 'Savita Ashok Example',
            banner: 'May.2026',
            visit: ScreeningCycleType.visit1,
            date: DateTime.utc(2026, 5, 10),
            awc: 'Navagaon No. 2',
            dob: DateTime.utc(2022, 1, 24),
            gender: 'F',
          ),
          _makeRow(
            sheet: 'MAM',
            rowNum: 11,
            name: 'Ravita Ashok Example',
            banner: 'May.2026',
            visit: ScreeningCycleType.visit1,
            date: DateTime.utc(2026, 5, 10),
            awc: 'Navagaon No. 2',
            dob: DateTime.utc(2022, 1, 24),
            gender: 'F',
          ),
          _makeRow(
            sheet: 'MAM',
            rowNum: 901,
            name: 'Kavita Ashok Example',
            banner: 'Oct.2026',
            visit: ScreeningCycleType.visit2,
            date: DateTime.utc(2026, 10, 1),
            awc: 'Navagaon No. 2',
            dob: DateTime.utc(2022, 1, 24),
            gender: 'F',
          ),
        ],
        weightHeaderSaysGrams: false,
        weightLooksLikeKilograms: true,
        warnings: const [],
      ),
    ],
  );
  await importer.commitWorkbook(workbook: wb, treatWeightValuesAsKg: true);
  return (
    db: db,
    children: children,
    screenings: screenings,
    importer: importer,
    review: review,
  );
}

void main() {
  test('Different on all multi-candidate cards registers exactly one new child',
      () async {
    final env = await _setupMultiCandidateDb();
    final pending = await env.review.listPendingDetails();
    expect(pending.length, 2);

    final first = await env.review.resolveCandidate(
      candidateId: pending[0].candidate.id,
      decision: DuplicateDecisionType.differentChildren,
    );
    expect(first.outcome, DuplicateResolutionOutcome.dismissedWaitingOthers);
    expect(first.remainingSiblingCount, 1);
    expect((await env.db.select(env.db.children).get()).length, 2);

    final second = await env.review.resolveCandidate(
      candidateId: pending[1].candidate.id,
      decision: DuplicateDecisionType.differentChildren,
    );
    expect(second.outcome, DuplicateResolutionOutcome.createdNewChild);
    expect((await env.db.select(env.db.children).get()).length, 3);
    expect(await env.review.listPendingDetails(), isEmpty);
  });

  test('Same child auto-dismisses sibling pending cards for the same row',
      () async {
    final env = await _setupMultiCandidateDb();
    final pending = await env.review.listPendingDetails();
    expect(pending.length, 2);

    final res = await env.review.resolveCandidate(
      candidateId: pending[0].candidate.id,
      decision: DuplicateDecisionType.sameChild,
    );
    expect(res.outcome, DuplicateResolutionOutcome.linkedAsFollowUp);
    expect(res.dismissedSiblingIds, [pending[1].candidate.id]);
    expect(await env.review.listPendingDetails(), isEmpty);
    expect((await env.db.select(env.db.children).get()).length, 2);
  });

  test('Different after legacy already-linked row dismisses cleanly without crash',
      () async {
    final env = await _setupMultiCandidateDb();
    final pending = await env.review.listPendingDetails();
    expect(pending.length, 2);
    final importRowId = pending[0].sourceRow!.id;

    // Simulate a legacy DB where card 1 linked the screening before sibling
    // auto-dismissal existed, leaving card 2 stuck in PENDING.
    final firstChild = pending[0].targetChild;
    final screening = await env.screenings.addScreening(
      childId: firstChild.id,
      awcId: firstChild.currentAwcId,
      cycleId: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 10, 1),
      classification: NutritionalClassification.mam,
      sourceType: ScreeningSourceType.excelImport,
      sourceImportRowId: importRowId,
    );
    await (env.db.update(env.db.importRows)
          ..where((r) => r.id.equals(importRowId)))
        .write(
      ImportRowsCompanion(
        rowStatus: Value(ImportRowStatus.matchedSame.code),
        linkedChildId: Value(firstChild.id),
        linkedScreeningId: Value(screening.id),
      ),
    );

    final res = await env.review.resolveCandidate(
      candidateId: pending[1].candidate.id,
      decision: DuplicateDecisionType.differentChildren,
    );
    expect(res.outcome, DuplicateResolutionOutcome.dismissedAlreadyLinked);
    expect((await env.db.select(env.db.children).get()).length, 2);
  });

  test('Real SAM_MAM 26-27.xlsx resolves all pending cards as Different cleanly',
      () async {
    final wbFile = File(
      p.join(
        Directory.current.parent.path,
        'docs',
        'source-data',
        'SAM_MAM 26-27.xlsx',
      ),
    );
    if (!wbFile.existsSync()) return;

    final parsed = const XlsxWorkbookReader().parseBytes(
      bytes: wbFile.readAsBytesSync(),
      fileName: 'SAM_MAM 26-27.xlsx',
      monthOnlyForVisit2FollowUps: true,
    );
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await bootstrapDatabase(db);
    final children = LocalChildrenRepository(db: db, deviceId: 'REAL-DEV');
    final screenings = LocalScreeningRepository(db: db, deviceId: 'REAL-DEV');
    final importer = ExcelImportService(
      db: db,
      childrenRepo: children,
      screeningRepo: screenings,
      deviceId: 'REAL-DEV',
    );
    final review = DuplicateReviewService(
      db: db,
      childrenRepo: children,
      screeningRepo: screenings,
      deviceId: 'REAL-DEV',
    );

    await importer.commitWorkbook(workbook: parsed, treatWeightValuesAsKg: true);
    final pending = await review.listPendingDetails();
    for (final item in pending) {
      await review.resolveCandidate(
        candidateId: item.candidate.id,
        decision: DuplicateDecisionType.differentChildren,
      );
    }
    expect(await review.listPendingDetails(), isEmpty);
  });
}

import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutritrack_mobile/app/app.dart';
import 'package:nutritrack_mobile/app/router.dart';
import 'package:nutritrack_mobile/core/database/app_database.dart';
import 'package:nutritrack_mobile/core/database/bootstrap.dart';
import 'package:nutritrack_mobile/core/database/local_repositories.dart';
import 'package:nutritrack_mobile/core/utils/date_age_utils.dart';
import 'package:nutritrack_mobile/core/utils/normaliser.dart';
import 'package:nutritrack_mobile/features/imports/import_service.dart';
import 'package:nutritrack_mobile/features/imports/xlsx_reader.dart';
import 'package:nutritrack_mobile/shared/domain/nutritrack_enums.dart';
import 'package:nutritrack_mobile/shared/state/app_providers.dart';

ParsedWorkbookRow _row({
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
    rowFingerprint: 'fp-$sheet-$rowNum-$name',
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
      'N': '90',
      'O': '10.2',
      'Q': '12.5',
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
    heightCm: 90,
    weightRawNumeric: 10.2,
    muacCm: 12.5,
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

void main() {
  testWidgets('Match & follow-up review supports AWC, search, tier & warning filters with scoped multi-select',
      (tester) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await bootstrapDatabase(db);

    final children = LocalChildrenRepository(db: db, deviceId: 'FILT-DEV');
    final screenings = LocalScreeningRepository(db: db, deviceId: 'FILT-DEV');
    final importer = ExcelImportService(
      db: db,
      childrenRepo: children,
      screeningRepo: screenings,
      deviceId: 'FILT-DEV',
    );

    final wb = ParsedWorkbook(
      fileName: 'filter.xlsx',
      fileSizeBytes: 512,
      fileSha256: 'sha-filter-001',
      sheets: [
        ParsedWorksheet(
          name: 'MAM',
          headerRowNumber: 4,
          columnHeadersByLetter: const {},
          autoColumnMapping: const {},
          monthBanners: const [],
          blankTemplateRowCount: 0,
          dataRows: [
            _row(
              sheet: 'MAM',
              rowNum: 10,
              name: 'Yogeshwari Kantilal Valvi',
              banner: 'May.2026',
              visit: ScreeningCycleType.visit1,
              date: DateTime.utc(2026, 5, 10),
              awc: 'Aadbari',
              dob: DateTime.utc(2023, 5, 28),
              gender: 'F',
            ),
            _row(
              sheet: 'MAM',
              rowNum: 11,
              name: 'Rameshwari Avinash Thakre',
              banner: 'June.2026',
              visit: ScreeningCycleType.visit1,
              date: DateTime.utc(2026, 6, 12),
              awc: 'Navagaon No1',
              dob: DateTime.utc(2024, 1, 21),
              gender: 'F',
            ),
            _row(
              sheet: 'MAM',
              rowNum: 911,
              name: 'Rameshvari Avinash Thakre',
              banner: 'Oct.2026',
              visit: ScreeningCycleType.visit2,
              date: DateTime.utc(2026, 10, 1),
              awc: 'AWC NAVAGAON 1',
              dob: DateTime.utc(2024, 1, 21),
              gender: 'F',
            ),
            _row(
              sheet: 'MAM',
              rowNum: 1044,
              name: 'YOGESHVARI KANTILAL VALVI',
              banner: 'Nov.2026',
              visit: ScreeningCycleType.visit2,
              date: DateTime.utc(2026, 11, 1),
              awc: 'AADBARI',
              dob: DateTime.utc(2023, 5, 28),
              gender: 'F',
            ),
            _row(
              sheet: 'MAM',
              rowNum: 1045,
              name: 'Yogeshwari Kantilal Valvi',
              banner: 'Dec.2026',
              visit: ScreeningCycleType.visit2,
              date: DateTime.utc(2026, 12, 1),
              awc: 'Aadbari',
              dob: DateTime.utc(2023, 5, 28),
              gender: 'M', // swapped gender warning -> LOW!
            ),
          ],
          weightHeaderSaysGrams: false,
          weightLooksLikeKilograms: true,
          warnings: const [],
        ),
      ],
    );
    await importer.commitWorkbook(workbook: wb, treatWeightValuesAsKg: true);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = createNutriTrackRouter(initialLocation: '/duplicates');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          deviceIdProvider.overrideWithValue('FILT-DEV'),
          connectivityStatusProvider.overrideWith((_) => Stream.value(false)),
        ],
        child: NutriTrackApp(router: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('3 to review'), findsOneWidget);

    // Same DOB chip is available in quick filters
    await tester.ensureVisible(find.text('Same DOB'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Same DOB'));
    await tester.pumpAndSettle();
    expect(find.text('3 of 3 shown'), findsOneWidget);

    // Filter by No warnings -> hides the swapped-gender LOW card
    await tester.ensureVisible(find.text('No warnings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No warnings'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 3 shown'), findsOneWidget);

    // Open Filter sheet and pick Anganwadi centre = Aadbari
    await tester.tap(find.byTooltip('Filter matches'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String?>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aadbari (2)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    // Only Yogeshwari (Nov 2026, Aadbari, no warnings) remains!
    expect(find.text('1 of 3 shown'), findsOneWidget);
    expect(find.text('YOGESHVARI KANTILAL VALVI'), findsOneWidget);
    expect(find.text('Rameshvari Avinash Thakre'), findsNothing);

    // Select all selects only the 1 filtered visible item
    await tester.tap(find.text('Select all'));
    await tester.pumpAndSettle();
    expect(find.text('Mark 1 as same (follow-up)'), findsOneWidget);
  });
}

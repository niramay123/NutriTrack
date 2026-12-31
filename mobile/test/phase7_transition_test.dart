import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutritrack_mobile/core/database/app_database.dart';
import 'package:nutritrack_mobile/core/database/bootstrap.dart';
import 'package:nutritrack_mobile/core/database/local_repositories.dart';
import 'package:nutritrack_mobile/core/utils/transition_engine.dart';
import 'package:nutritrack_mobile/shared/domain/nutritrack_enums.dart';
import 'package:nutritrack_mobile/shared/models/child_registry_models.dart';

void main() {
  test('StatusTransitionEngine verifies all 9 comparable + missing/non-comparable cases',
      () {
    final cases = [
      (NutritionalClassification.sam, NutritionalClassification.sam, 'SAM_TO_SAM', StatusTransitionCategory.unchanged),
      (NutritionalClassification.sam, NutritionalClassification.mam, 'SAM_TO_MAM', StatusTransitionCategory.improved),
      (NutritionalClassification.sam, NutritionalClassification.normal, 'SAM_TO_NORMAL', StatusTransitionCategory.improved),
      (NutritionalClassification.mam, NutritionalClassification.sam, 'MAM_TO_SAM', StatusTransitionCategory.deteriorated),
      (NutritionalClassification.mam, NutritionalClassification.mam, 'MAM_TO_MAM', StatusTransitionCategory.unchanged),
      (NutritionalClassification.mam, NutritionalClassification.normal, 'MAM_TO_NORMAL', StatusTransitionCategory.improved),
      (NutritionalClassification.normal, NutritionalClassification.sam, 'NORMAL_TO_SAM', StatusTransitionCategory.deteriorated),
      (NutritionalClassification.normal, NutritionalClassification.mam, 'NORMAL_TO_MAM', StatusTransitionCategory.deteriorated),
      (NutritionalClassification.normal, NutritionalClassification.normal, 'NORMAL_TO_NORMAL', StatusTransitionCategory.unchanged),
    ];

    for (final (prev, curr, code, cat) in cases) {
      final res = StatusTransitionEngine.compute(previous: prev, current: curr);
      expect(res.transitionCode, code);
      expect(res.category, cat);
    }

    for (final (prev, curr) in [
      (null, NutritionalClassification.sam),
      (NutritionalClassification.notAssessed, NutritionalClassification.normal),
      (NutritionalClassification.mam, NutritionalClassification.notAssessed),
      (NutritionalClassification.notAssessed, NutritionalClassification.notAssessed),
    ]) {
      final res = StatusTransitionEngine.compute(previous: prev, current: curr);
      expect(res.transitionCode, 'NON_COMPARABLE');
      expect(res.category, StatusTransitionCategory.nonComparable);
    }
  });

  test('SQLite 3x3 transition matrix, profile history, registry filter, and correction recomputation',
      () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() async => db.close());
    await bootstrapDatabase(db);

    final children = LocalChildrenRepository(db: db, deviceId: 'PH7-DEV1');
    final screenings = LocalScreeningRepository(db: db, deviceId: 'PH7-DEV1');
    final awc = await children.ensureAwc(name: 'Dhanpur 3');

    Future<Child> seedPair(
      String name,
      NutritionalClassification v1,
      NutritionalClassification v2,
    ) async {
      final c = await children.registerChild(
        displayName: name,
        currentAwcId: awc.id,
        registrationDate: DateTime.utc(2026, 4, 1),
      );
      await screenings.addScreening(
        childId: c.id,
        awcId: awc.id,
        cycleId: 'cyc-2026-27-v1',
        screeningYear: '2026-27',
        visitType: ScreeningCycleType.visit1,
        screeningDate: DateTime.utc(2026, 5, 1),
        classification: v1,
      );
      await screenings.addScreening(
        childId: c.id,
        awcId: awc.id,
        cycleId: 'cyc-2026-27-v2',
        screeningYear: '2026-27',
        visitType: ScreeningCycleType.visit2,
        screeningDate: DateTime.utc(2026, 11, 1),
        screeningDatePrecision: 'MONTH',
        screeningMonthLabel: 'Nov 2026',
        classification: v2,
      );
      return c;
    }

    final improvedChild = await seedPair(
      'Aarav Improved',
      NutritionalClassification.sam,
      NutritionalClassification.mam,
    );
    final deterioratedChild = await seedPair(
      'Bina Deteriorated',
      NutritionalClassification.normal,
      NutritionalClassification.mam,
    );
    await seedPair(
      'Chetan Unchanged',
      NutritionalClassification.mam,
      NutritionalClassification.mam,
    );
    await seedPair(
      'Diya Missing',
      NutritionalClassification.sam,
      NutritionalClassification.notAssessed,
    );

    final matrix = await screenings.queryTransitionMatrix(
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2.code,
      awcId: awc.id,
    );
    expect(matrix.improved, 1);
    expect(matrix.deteriorated, 1);
    expect(matrix.unchanged, 1);
    expect(matrix.nonComparable, 1);
    expect(matrix.comparableTotal, 3); // NEVER includes nonComparable!
    expect(matrix.countsByCode['SAM_TO_MAM'], 1);
    expect(matrix.countsByCode['NORMAL_TO_MAM'], 1);
    expect(matrix.countsByCode['MAM_TO_MAM'], 1);

    // Registry transition filter works offline
    final onlyImproved = await children.querySummaries(
      const ChildRegistryFilter(
        transitionCategory: StatusTransitionCategory.improved,
      ),
    );
    expect(onlyImproved.single.id, improvedChild.id);

    // Profile history carries transition pill without altering Visit 1
    final detProfile = await children.getProfileDetail(deterioratedChild.id);
    expect(detProfile!.screenings.first.transitionCode, 'NORMAL_TO_MAM');
    expect(
      detProfile.screenings.first.transitionCategory,
      StatusTransitionCategory.deteriorated,
    );
    expect(
      detProfile.screenings.last.classification,
      NutritionalClassification.normal,
    );

    // Controlled correction recomputes transition (SAM -> MAM corrected to SAM -> NORMAL)
    final v2Id = (await screenings.getHistory(improvedChild.id)).first.id;
    await screenings.correctScreening(
      originalScreeningId: v2Id,
      classification: NutritionalClassification.normal,
      reason: 'Supervisor corrected Visit 2 classification',
    );
    final updatedMatrix = await screenings.queryTransitionMatrix(
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2.code,
      awcId: awc.id,
    );
    expect(updatedMatrix.countsByCode['SAM_TO_MAM'], 0);
    expect(updatedMatrix.countsByCode['SAM_TO_NORMAL'], 1);
    expect(updatedMatrix.improved, 1);
  });
}

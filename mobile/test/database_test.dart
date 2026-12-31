import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutritrack_mobile/core/database/app_database.dart';
import 'package:nutritrack_mobile/core/database/local_repositories.dart';
import 'package:nutritrack_mobile/core/utils/normaliser.dart';
import 'package:nutritrack_mobile/shared/domain/nutritrack_enums.dart';
import 'package:nutritrack_mobile/shared/models/child_registry_models.dart';
import 'package:path/path.dart' as p;

AppDatabase _openMemoryDb() => AppDatabase(NativeDatabase.memory());

Future<void> _seedAwcAndCycles(AppDatabase db) async {
  final now = DateTime.utc(2026, 4, 1);
  await db.locationsDao.insertLocation(
    LocationsCompanion.insert(
      id: 'awc-dhanpur-3',
      code: const Value('AWC-DH3'),
      type: LocationType.awc.code,
      name: 'Dhanpur 3',
      normalisedName: normaliseLocationForComparison('Dhanpur 3'),
      createdAt: now,
      updatedAt: now,
    ),
  );
  await db.locationsDao.insertLocation(
    LocationsCompanion.insert(
      id: 'awc-alwan',
      code: const Value('AWC-ALW'),
      type: LocationType.awc.code,
      name: 'Alwan',
      normalisedName: normaliseLocationForComparison('Alwan'),
      createdAt: now,
      updatedAt: now,
    ),
  );
  await db.screeningDao.upsertCycle(
    ScreeningCyclesCompanion.insert(
      id: 'cyc-2627-v1',
      screeningYear: '2026-27',
      cycleType: ScreeningCycleType.visit1.code,
      label: '2026–27 Visit 1',
      startDate: DateTime.utc(2026, 4, 1),
      endDate: DateTime.utc(2026, 9, 30),
    ),
  );
  await db.screeningDao.upsertCycle(
    ScreeningCyclesCompanion.insert(
      id: 'cyc-2627-v2',
      screeningYear: '2026-27',
      cycleType: ScreeningCycleType.visit2.code,
      label: '2026–27 Visit 2',
      startDate: DateTime.utc(2026, 10, 1),
      endDate: DateTime.utc(2027, 3, 31),
      isActive: const Value(true),
    ),
  );
}

void main() {
  late AppDatabase db;
  late LocalChildrenRepository childrenRepo;
  late LocalScreeningRepository screeningRepo;

  setUp(() async {
    db = _openMemoryDb();
    await _seedAwcAndCycles(db);
    childrenRepo = LocalChildrenRepository(db: db, deviceId: 'dev1-test');
    screeningRepo = LocalScreeningRepository(db: db, deviceId: 'dev1-test');
  });

  tearDown(() async => db.close());

  test('Register child assigns permanent ID, alias, location history, audit & sync queue atomically',
      () async {
    final child1 = await childrenRepo.registerChild(
      displayName: 'Lucky Patil',
      currentAwcId: 'awc-dhanpur-3',
      registrationDate: DateTime.utc(2026, 4, 10),
      gender: Gender.male,
    );
    final child2 = await childrenRepo.registerChild(
      displayName: 'Meera Kumari',
      currentAwcId: 'awc-dhanpur-3',
      registrationDate: DateTime.utc(2026, 4, 11),
      gender: Gender.female,
    );

    expect(child1.permanentChildId, 'NT-DEV1-0001');
    expect(child2.permanentChildId, 'NT-DEV1-0002');
    expect(await db.syncAndAuditDao.countPending(), 2);
    expect(
      (await db.syncAndAuditDao.listAuditForEntity('CHILD', child1.id)).length,
      1,
    );
    expect(
      (await db.childrenDao.listLocationHistory(child1.id)).length,
      1,
    );
  });

  test('Multiple screenings are append-only and preserve history unchanged',
      () async {
    final child = await childrenRepo.registerChild(
      displayName: 'Aman Sanjay Padvi',
      currentAwcId: 'awc-dhanpur-3',
      registrationDate: DateTime.utc(2026, 4, 13),
      gender: Gender.male,
    );

    final visit1 = await screeningRepo.addScreening(
      childId: child.id,
      awcId: 'awc-dhanpur-3',
      cycleId: 'cyc-2627-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 4, 13),
      weightKg: 12.0,
      heightCm: 101.0,
      muacCm: 13.0,
      sdScoreRaw: '<-3',
      classification: NutritionalClassification.sam,
    );

    final visit2 = await screeningRepo.addScreening(
      childId: child.id,
      awcId: 'awc-alwan', // child transferred later; snapshot preserved!
      cycleId: 'cyc-2627-v2',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit2,
      screeningDate: DateTime.utc(2026, 11, 2),
      weightKg: 12.8,
      heightCm: 103.5,
      muacCm: 13.6,
      sdScoreRaw: '-2.5',
      classification: NutritionalClassification.mam,
    );

    final history = await screeningRepo.getHistory(child.id);
    expect(history.length, 2);
    expect(history.first.id, visit2.id);
    expect(history.first.awcId, 'awc-alwan');
    expect(history.last.id, visit1.id);
    expect(history.last.awcId, 'awc-dhanpur-3');
    expect(history.last.classification, 'SAM');
    expect(history.last.weightKg, 12.0);
    expect(history.last.isSuperseded, isFalse);

    // Controlled correction supersedes rather than overwriting original row.
    final corrected = await screeningRepo.correctScreening(
      originalScreeningId: visit2.id,
      classification: NutritionalClassification.normal,
      reason: 'Supervisor reviewed entry typo',
    );
    final activeOnly = await screeningRepo.getHistory(child.id);
    final includingOld =
        await screeningRepo.getHistory(child.id, includeSuperseded: true);
    expect(activeOnly.length, 2);
    expect(activeOnly.first.id, corrected.id);
    expect(activeOnly.first.supersedesRecordId, visit2.id);
    expect(includingOld.length, 3);
    expect(
      includingOld.firstWhere((r) => r.id == visit2.id).isSuperseded,
      isTrue,
    );
  });

  test('Offline search works by permanent ID, partial name, and alias',
      () async {
    final child = await childrenRepo.registerChild(
      displayName: 'Lucky Patil',
      currentAwcId: 'awc-dhanpur-3',
      registrationDate: DateTime.utc(2026, 4, 15),
    );
    await childrenRepo.addAlias(
      childId: child.id,
      aliasName: 'Lacky Patil',
      type: AliasType.importVariant,
    );
    await childrenRepo.addAlias(
      childId: child.id,
      aliasName: 'NT-LEGACY-99',
      type: AliasType.oldChildId,
    );

    expect((await childrenRepo.search('NT-DEV1-0001')).single.id, child.id);
    expect((await childrenRepo.search('Patil')).single.id, child.id);
    expect((await childrenRepo.search('Lacky')).single.id, child.id);
    expect((await childrenRepo.findByPermanentId('NT-LEGACY-99'))?.id, child.id);
  });

  test('Location normalisation and location_aliases resolve AWC drift safely',
      () async {
    final now = DateTime.utc(2026, 4, 1);
    await db.locationsDao.upsertLocationAlias(
      LocationAliasesCompanion.insert(
        id: 'alias-alvan',
        locationId: 'awc-alwan',
        aliasName: 'ALVAN',
        normalisedAlias: normaliseLocationForComparison('ALVAN'),
        confirmedAt: now,
      ),
    );

    expect(
      (await db.locationsDao.resolveByRawLabel(
        type: LocationType.awc.code,
        rawLabel: 'AWC DHANPUR 3',
      ))
          ?.id,
      'awc-dhanpur-3',
    );
    expect(
      (await db.locationsDao.resolveByRawLabel(
        type: LocationType.awc.code,
        rawLabel: 'ALVAN',
      ))
          ?.id,
      'awc-alwan',
    );
    expect(
      await db.locationsDao.resolveByRawLabel(
        type: LocationType.awc.code,
        rawLabel: 'Dhanpur 2',
      ),
      isNull,
    );
  });

  test('Import batch SHA-256 & row fingerprint prevent duplicate tracking',
      () async {
    final now = DateTime.utc(2026, 4, 1);
    await db.syncAndAuditDao.insertImportBatch(
      ImportBatchesCompanion.insert(
        id: 'batch-1',
        fileName: 'SAM_MAM 26-27.xlsx',
        fileSha256: 'abc123',
        fileSizeBytes: 272692,
        screeningYear: '2026-27',
        columnMappingsJson: '{}',
        status: ImportBatchStatus.completed.code,
        startedAt: now,
      ),
    );
    await db.syncAndAuditDao.insertImportRow(
      ImportRowsCompanion.insert(
        id: 'row-1',
        batchId: 'batch-1',
        sheetName: 'SAM',
        rowNumber: 6,
        rowFingerprint: 'fp-row-6',
        rawPayloadJson: '{"G":"Mogra Kantilal Pavar"}',
        rowStatus: ImportRowStatus.validNew.code,
        createdAt: now,
      ),
    );

    expect(
      (await db.syncAndAuditDao.findBatchBySha256('abc123'))?.id,
      'batch-1',
    );
    expect(
      (await db.syncAndAuditDao.findImportRowByFingerprint('SAM', 'fp-row-6'))
          ?.rowNumber,
      6,
    );
  });

  test('v1 -> v2 schema migration preserves all existing child & screening data',
      () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final tmpDir = await Directory.systemTemp.createTemp('nutritrack_mig_');
    addTearDown(() async {
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    });
    final dbFile = File(p.join(tmpDir.path, 'v1.sqlite'));

    // Create a genuine v1 SQLite database containing a location, child, cycle & screening.
    final v1Db = _V1TestDatabase(NativeDatabase(dbFile));
    await v1Db.customStatement('''
      CREATE TABLE roles (
        id TEXT PRIMARY KEY,
        code TEXT NOT NULL UNIQUE,
        display_name TEXT NOT NULL
      );
      CREATE TABLE local_users (
        id TEXT PRIMARY KEY,
        staff_id TEXT NOT NULL UNIQUE,
        full_name TEXT NOT NULL,
        role_id TEXT NOT NULL REFERENCES roles(id),
        is_active INTEGER NOT NULL DEFAULT 1,
        last_login_at INTEGER,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      );
      CREATE TABLE locations (
        id TEXT PRIMARY KEY,
        code TEXT,
        type TEXT NOT NULL,
        name TEXT NOT NULL,
        normalised_name TEXT NOT NULL,
        parent_id TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      );
      CREATE TABLE children (
        id TEXT PRIMARY KEY,
        permanent_child_id TEXT NOT NULL UNIQUE,
        display_name TEXT NOT NULL,
        normalised_name TEXT NOT NULL,
        dob INTEGER,
        dob_is_estimated INTEGER NOT NULL DEFAULT 0,
        gender TEXT NOT NULL DEFAULT 'UNKNOWN',
        guardian_name TEXT,
        guardian_normalised_name TEXT,
        guardian_relation TEXT,
        guardian_contact TEXT,
        current_awc_id TEXT NOT NULL,
        registration_date INTEGER NOT NULL,
        registration_source TEXT NOT NULL,
        merged_into_child_id TEXT,
        is_archived INTEGER NOT NULL DEFAULT 0,
        archived_at INTEGER,
        archived_by TEXT,
        archive_reason TEXT,
        version INTEGER NOT NULL DEFAULT 1,
        created_by TEXT,
        created_device_id TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      );
      CREATE TABLE screening_cycles (
        id TEXT PRIMARY KEY,
        screening_year TEXT NOT NULL,
        cycle_type TEXT NOT NULL,
        label TEXT NOT NULL,
        start_date INTEGER NOT NULL,
        end_date INTEGER NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE screening_records (
        id TEXT PRIMARY KEY,
        child_id TEXT NOT NULL,
        awc_id TEXT NOT NULL,
        cycle_id TEXT NOT NULL,
        screening_year TEXT NOT NULL,
        visit_type TEXT NOT NULL,
        screening_date INTEGER NOT NULL,
        reported_age_raw TEXT,
        height_cm REAL,
        weight_kg REAL,
        muac_cm REAL,
        head_circumference_cm REAL,
        sd_score_raw TEXT,
        bilateral_pitting_oedema TEXT NOT NULL DEFAULT 'UNKNOWN',
        classification TEXT NOT NULL,
        classification_confirmed_by TEXT,
        classification_confirmed_at INTEGER,
        immunization_status TEXT NOT NULL DEFAULT 'UNKNOWN',
        defects_at_birth_code TEXT,
        deficiencies_code TEXT,
        diseases_code TEXT,
        developmental_delays_code TEXT,
        other_observations TEXT,
        remarks TEXT,
        source_type TEXT NOT NULL,
        source_import_row_id TEXT,
        supersedes_record_id TEXT,
        correction_reason TEXT,
        is_superseded INTEGER NOT NULL DEFAULT 0,
        client_mutation_id TEXT NOT NULL UNIQUE,
        created_by TEXT,
        created_device_id TEXT NOT NULL,
        created_at INTEGER NOT NULL
      );
      PRAGMA user_version = 1;
    ''');
    await v1Db.customStatement('''
      INSERT INTO locations (id, type, name, normalised_name, is_active, created_at, updated_at)
      VALUES ('loc-1', 'AWC', 'Alwan', 'alwan', 1, 1775001600, 1775001600);
      INSERT INTO children (
        id, permanent_child_id, display_name, normalised_name, current_awc_id,
        registration_date, registration_source, created_device_id, created_at, updated_at
      ) VALUES (
        'c-1', 'NT-V100-0001', 'Aadesh Sakharam Pavar', 'aadesh sakharam pavar',
        'loc-1', 1775001600, 'EXCEL_IMPORT', 'v100', 1775001600, 1775001600
      );
      INSERT INTO screening_cycles (id, screening_year, cycle_type, label, start_date, end_date, is_active)
      VALUES ('cyc-1', '2026-27', 'VISIT_1', '2026–27 Visit 1', 1775001600, 1790726400, 1);
      INSERT INTO screening_records (
        id, child_id, awc_id, cycle_id, screening_year, visit_type, screening_date,
        weight_kg, classification, source_type, client_mutation_id, created_device_id, created_at
      ) VALUES (
        's-1', 'c-1', 'loc-1', 'cyc-1', '2026-27', 'VISIT_1', 1776384000,
        11.5, 'SAM', 'EXCEL_IMPORT', 'mut-v1-1', 'v100', 1776384000
      );
    ''');
    await v1Db.close();

    // Reopen the v1 DB file with the v2 AppDatabase and verify migration & zero loss!
    final migrated = AppDatabase(NativeDatabase(dbFile));
    addTearDown(() async => migrated.close());

    final child = await migrated.childrenDao.findById('c-1');
    expect(child, isNotNull);
    expect(child!.permanentChildId, 'NT-V100-0001');
    final screenings = await migrated.screeningDao.listHistoryForChild('c-1');
    expect(screenings.length, 1);
    expect(screenings.single.weightKg, 11.5);
    expect(screenings.single.classification, 'SAM');

    // New v2 `location_aliases` table works immediately after migration.
    await migrated.locationsDao.upsertLocationAlias(
      LocationAliasesCompanion.insert(
        id: 'la-1',
        locationId: 'loc-1',
        aliasName: 'ALVAN',
        normalisedAlias: 'alvan',
        confirmedAt: DateTime.utc(2026, 12, 31),
      ),
    );
    expect(
      (await migrated.locationsDao.resolveByRawLabel(
        type: 'AWC',
        rawLabel: 'ALVAN',
      ))
          ?.id,
      'loc-1',
    );
  });

  test('Phase 3 controlled edit, archive/restore, filters, and profile detail',
      () async {
    final child = await childrenRepo.registerChild(
      displayName: 'Meera Kumari',
      currentAwcId: 'awc-dhanpur-3',
      registrationDate: DateTime.utc(2026, 4, 10),
      dob: DateTime.utc(2023, 1, 12),
      gender: Gender.female,
    );
    await screeningRepo.addScreening(
      childId: child.id,
      awcId: 'awc-dhanpur-3',
      cycleId: 'cyc-2627-v1',
      screeningYear: '2026-27',
      visitType: ScreeningCycleType.visit1,
      screeningDate: DateTime.utc(2026, 9, 8),
      weightKg: 9.8,
      classification: NutritionalClassification.sam,
    );

    final edited = await childrenRepo.updateBasicInfo(
      childId: child.id,
      expectedVersion: child.version,
      displayName: 'Mira Kumari',
      guardianName: 'Sunita Kumari',
      reason: 'Spelling correction',
    );
    expect(edited.version, 2);
    // Original name stays searchable via alias!
    expect((await childrenRepo.search('Meera')).single.id, child.id);

    await childrenRepo.setArchived(
      childId: child.id,
      archived: true,
      reason: 'Moved out of block',
    );
    expect(
      (await childrenRepo.querySummaries(const ChildRegistryFilter())).length,
      0,
    );
    expect(
      (await childrenRepo.querySummaries(
        const ChildRegistryFilter(includeArchived: true),
      ))
          .single
          .isArchived,
      isTrue,
    );

    final profile = await childrenRepo.getProfileDetail(child.id);
    expect(profile, isNotNull);
    expect(profile!.screenings.length, 1); // history preserved!
    expect(profile.aliases, containsAll(['Meera Kumari', 'Mira Kumari']));
  });
}

/// Minimal raw executor used solely to seed a genuine schema-v1 SQLite file.
class _V1TestDatabase extends GeneratedDatabase {
  _V1TestDatabase(super.e);

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => const [];
}

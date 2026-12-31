import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../shared/domain/nutritrack_enums.dart';
import 'app_database.dart';

/// Seeds strictly structural configuration on first launch (NO demo children!).
/// Returns the stable installation `device_id`.
Future<String> bootstrapDatabase(AppDatabase db) async {
  const uuid = Uuid();
  final now = DateTime.now().toUtc();

  // 1. Stable device ID persisted in app_meta
  final existingDevice = await (db.select(db.appMeta)
        ..where((m) => m.key.equals('device_id')))
      .getSingleOrNull();
  final deviceId = existingDevice?.value ?? uuid.v4();
  if (existingDevice == null) {
    await db.into(db.appMeta).insert(
          AppMetaCompanion.insert(
            key: 'device_id',
            value: deviceId,
            updatedAt: now,
          ),
        );
  }

  // 2. Canonical RBAC roles
  const roles = [
    ('role-admin', UserRoleCode.administrator, 'Administrator'),
    ('role-supervisor', UserRoleCode.supervisor, 'Supervisor'),
    ('role-field', UserRoleCode.fieldWorker, 'Field Worker'),
    ('role-viewer', UserRoleCode.readOnlyViewer, 'Read-only Viewer'),
  ];
  for (final (id, code, name) in roles) {
    await db.into(db.roles).insertOnConflictUpdate(
          RolesCompanion.insert(id: id, code: code.code, displayName: name),
        );
  }

  // 3. Default 2026-27 screening cycles (ADR-012: Apr–Sep Visit 1, Oct–Mar Visit 2)
  await db.screeningDao.upsertCycle(
    ScreeningCyclesCompanion.insert(
      id: 'cyc-2026-27-v1',
      screeningYear: '2026-27',
      cycleType: ScreeningCycleType.visit1.code,
      label: '2026–27 · Visit 1 (Apr–Sep)',
      startDate: DateTime.utc(2026, 4, 1),
      endDate: DateTime.utc(2026, 9, 30),
    ),
  );
  await db.screeningDao.upsertCycle(
    ScreeningCyclesCompanion.insert(
      id: 'cyc-2026-27-v2',
      screeningYear: '2026-27',
      cycleType: ScreeningCycleType.visit2.code,
      label: '2026–27 · Visit 2 (Oct–Mar)',
      startDate: DateTime.utc(2026, 10, 1),
      endDate: DateTime.utc(2027, 3, 31),
      isActive: const Value(true),
    ),
  );
  await db.screeningDao.upsertCycle(
    ScreeningCyclesCompanion.insert(
      id: 'cyc-2026-27-add',
      screeningYear: '2026-27',
      cycleType: ScreeningCycleType.additional.code,
      label: '2026–27 · Additional follow-up',
      startDate: DateTime.utc(2026, 4, 1),
      endDate: DateTime.utc(2027, 3, 31),
    ),
  );

  return deviceId;
}

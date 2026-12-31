import 'dart:convert';

import 'package:drift/drift.dart';

import '../../shared/domain/nutritrack_enums.dart';
import '../utils/normaliser.dart';
import 'app_database.dart';

class AwcMasterEntry {
  const AwcMasterEntry({
    required this.srNo,
    required this.id,
    required this.code,
    required this.name,
  });

  final int srNo;
  final String id;
  final String code;
  final String name;
}

/// Canonical 140 Anganwadi Centre Master List provided by the program owner.
/// Numbered centres (`No. 1` vs `No. 2`) and distinct variants (`Ranipur` vs
/// `Ranipur No. 1`, `Ban` vs `New Ban No. 1`) are strictly kept separate.
const List<String> _kMasterAwcNames = [
  'Sawarpada No. 1',
  'Sawarpada No. 2',
  'Dhanpur No. 1',
  'Dhanpur No. 2',
  'Dhanpur No. 3',
  'Dhanpur No. 4',
  'Alwan',
  'Odibari',
  'Chinipani',
  'Khardi',
  'Khardi Khurd',
  'Khardi Bhud',
  'Sitapavali',
  'Bandhara',
  'Pratappur No. 1',
  'Pratappur No. 2',
  'Pratappur No. 3',
  'Pratappur No. 4',
  'Pratappur No. 5',
  'Selinpur No. 1',
  'Selinpur No. 2',
  'Selinpur No. 3',
  'Vihirimal',
  'Sendvaipada',
  'Takali',
  'Borvan',
  'Ghodmag',
  'Ravlapani',
  'Thevapani',
  'Akrani',
  'Aadbari',
  'Navagaon No. 1',
  'Navagaon No. 2',
  'Godhi Kothada',
  'Padalpur No. 1',
  'Padalpur No. 2',
  'Ranipur',
  'Ranipur No. 1',
  'Ranipur No. 2',
  'Ranipur No. 3',
  'Jamonipada',
  'Gopalpur',
  'Gopalpur Pun No. 1',
  'Gopalpur Pun No. 2',
  'Lakkadkot No. 1',
  'Lakkadkot No. 2',
  'Kevlapani',
  'Devtembha',
  'Boripada',
  'Ranzani No. 1',
  'Ranzani No. 2',
  'Ranzani No. 3',
  'Varpada',
  'Dasvad',
  'Kothar No. 1',
  'Kothar No. 2',
  'Talachapad',
  'Talawadi',
  'Kazhipur',
  'Amlad No. 1',
  'Amlad No. 2',
  'Amlad No. 3',
  'Amlad No. 4',
  'Tadve No. 1',
  'Tadve No. 2',
  'Tadve No. 3',
  'Danora No. 1',
  'Danora No. 2',
  'Chinoda No. 1',
  'Chinoda No. 2',
  'Chinoda No. 3',
  'Chinoda No. 4',
  'Chaugao No. 1',
  'Chaugao No. 2',
  'Morvad No. 1',
  'Morvad No. 2',
  'Morvad No. 3',
  'Umari',
  'Tarhavad No. 1',
  'Tarhavad No. 2',
  'Tarhavad Pun No. 1',
  'Tarhavad Pun No. 2',
  'Kharvad No. 1',
  'Kharvad No. 2',
  'Mod Pun',
  'Mod No. 1',
  'Mod No. 2',
  'Mod No. 3',
  'Mod No. 4',
  'Mod No. 5',
  'Mod No. 6',
  'Mod No. 7',
  'Kalmsare',
  'Mohida No. 1',
  'Mohida No. 2',
  'Mohida No. 3',
  'Gunjali',
  'Kadhel',
  'Pandurke',
  'Salsadi',
  'Chhota Dhanpur No. 1',
  'Chhota Dhanpur No. 2',
  'New Ban No. 1',
  'New Ban No. 2',
  'Ban',
  'Juwani',
  'Lakhapur No. 1',
  'Lakhapur No. 2',
  'Lakhapur No. 3',
  'Malda No. 1',
  'Malda No. 2',
  'Malda No. 3',
  'Dhajapani',
  'Tulaje No. 1',
  'Tulaje No. 2',
  'Tulaje No. 3',
  'Tulaje No. 4',
  'Karade No. 2',
  'Karade No. 3',
  'Karade No. 4',
  'Borad No. 1',
  'Borad No. 2',
  'Borad No. 3',
  'Borad No. 4',
  'Borad No. 5',
  'Borad No. 6',
  'Borad No. 7',
  'Borad No. 8',
  'Borad No. 9',
  'Dalelpur No. 1',
  'Dalelpur No. 2',
  'Rozava No. 1',
  'Rozava No. 2',
  'Gondale',
  'Gaymukhi',
  'Kelipani',
  'Mokasmal',
  'Kakarbaripada',
  'Mothibari',
  'Khedale',
];

final List<AwcMasterEntry> kMasterAwcs140 = List.unmodifiable([
  for (var i = 0; i < _kMasterAwcNames.length; i++)
    AwcMasterEntry(
      srNo: i + 1,
      id: 'awc-${(i + 1).toString().padLeft(3, '0')}',
      code: 'AWC-${(i + 1).toString().padLeft(3, '0')}',
      name: _kMasterAwcNames[i],
    ),
]);

/// Verified spelling variants observed in `SAM_MAM 26-27.xlsx` mapped by
/// `normaliseLocationForComparison(raw)` -> exact canonical master name.
const Map<String, String> kVerifiedAwcAliases = {
  'kazipur': 'Kazhipur',
  'rozva 1': 'Rozava No. 1',
  'rozva 2': 'Rozava No. 2',
  'rozwa 1': 'Rozava No. 1',
  'rozwa 2': 'Rozava No. 2',
  'talve 1': 'Tadve No. 1',
  'talve 2': 'Tadve No. 2',
  'talve 3': 'Tadve No. 3',
  'bori pada': 'Boripada',
  'godhi kathda': 'Godhi Kothada',
  'gopalpur pu 1': 'Gopalpur Pun No. 1',
  'gopalpur pu 2': 'Gopalpur Pun No. 2',
  'khardi khurda': 'Khardi Khurd',
  'khardi bhu': 'Khardi Bhud',
  'malada 1': 'Malda No. 1',
  'navagao 1': 'Navagaon No. 1',
  'navagao 2': 'Navagaon No. 2',
  'pandalpur 1': 'Padalpur No. 1',
  'pandalpur 2': 'Padalpur No. 2',
  'ranzni 1': 'Ranzani No. 1',
  'ranzni 2': 'Ranzani No. 2',
  'ranzni 3': 'Ranzani No. 3',
  'sendvai pada': 'Sendvaipada',
  'sitapavli': 'Sitapavali',
  'takli': 'Takali',
  'tolachapad': 'Talachapad',
  'vad pada': 'Varpada',
};

String _foldLocationSpelling(String norm) {
  return norm
      .replaceAll('sh', 's')
      .replaceAll('ph', 'f')
      .replaceAll('zh', 'j')
      .replaceAll('kh', 'k')
      .replaceAll('th', 't')
      .replaceAll('dh', 'd')
      .replaceAll('bh', 'b')
      .replaceAll('w', 'v')
      .replaceAll('aa', 'a')
      .replaceAll('ee', 'i')
      .replaceAll('oo', 'u');
}

Map<String, AwcMasterEntry>? _exactMasterMap;
Map<String, List<AwcMasterEntry>>? _foldedMasterMap;
Map<String, AwcMasterEntry>? _nameMasterMap;

void _initMaps() {
  if (_exactMasterMap != null) return;
  _exactMasterMap = {};
  _foldedMasterMap = {};
  _nameMasterMap = {};
  for (final e in kMasterAwcs140) {
    final norm = normaliseLocationForComparison(e.name);
    _exactMasterMap![norm] = e;
    _nameMasterMap![e.name] = e;
    final folded = _foldLocationSpelling(norm);
    _foldedMasterMap!.putIfAbsent(folded, () => []).add(e);
  }
}

/// Resolves any raw Excel or user-entered AWC string to one of the 140
/// canonical master centres using:
/// 1. Format-normalised exact match (strips `AWC`, `No.`, punctuation)
/// 2. Verified alias map (e.g. `Talve 1` -> `Tadve No. 1`, `Navagao 1` -> `Navagaon No. 1`)
/// 3. Unique transliteration fold match (`w<->v`, `kh<->k`, `aa<->a`, etc.)
/// Strictly preserves centre numbers and returns `null` if unknown/ambiguous.
AwcMasterEntry? resolveCanonicalAwc(String? rawLabel) {
  if (rawLabel == null || rawLabel.trim().isEmpty) return null;
  _initMaps();
  final norm = normaliseLocationForComparison(rawLabel);
  if (norm.isEmpty) return null;

  final direct = _exactMasterMap![norm];
  if (direct != null) return direct;

  final aliasTarget = kVerifiedAwcAliases[norm];
  if (aliasTarget != null) return _nameMasterMap![aliasTarget];

  final foldedHits = _foldedMasterMap![_foldLocationSpelling(norm)];
  if (foldedHits != null && foldedHits.length == 1) {
    return foldedHits.single;
  }

  return null;
}

/// Returns true when two raw AWC strings refer to the same canonical master
/// centre (e.g. `TAKLI` and `Takali`, `AWC TALVE 1` and `Tadve No 1`,
/// `GAYMUKHI` and `Gaymukhi`), while strictly separating numbered centres.
bool areSameCanonicalAwc(String? rawA, String? rawB) {
  if (rawA == null || rawB == null) return false;
  final cA = resolveCanonicalAwc(rawA);
  final cB = resolveCanonicalAwc(rawB);
  if (cA != null && cB != null) return cA.id == cB.id;
  final nA = normaliseLocationForComparison(rawA);
  final nB = normaliseLocationForComparison(rawB);
  return nA.isNotEmpty && nA == nB;
}

/// Idempotently seeds all 140 canonical Anganwadi Centres and their verified
/// aliases into SQLite. Never deletes or overwrites existing child links.
Future<void> ensureMasterAwcsSeeded(AppDatabase db) async {
  final now = DateTime.now().toUtc();
  final existingRows = await (db.select(db.locations)
        ..where((l) => l.type.equals(LocationType.awc.code)))
      .get();
  final existingById = {for (final l in existingRows) l.id: l};

  await db.batch((batch) {
    for (final entry in kMasterAwcs140) {
      final norm = normaliseLocationForComparison(entry.name);
      final prev = existingById[entry.id];
      if (prev == null) {
        batch.insert(
          db.locations,
          LocationsCompanion.insert(
            id: entry.id,
            code: Value(entry.code),
            type: LocationType.awc.code,
            name: entry.name,
            normalisedName: norm,
            isActive: const Value(true),
            createdAt: now,
            updatedAt: now,
          ),
          mode: InsertMode.insertOrIgnore,
        );
      } else if (!prev.isActive ||
          prev.name != entry.name ||
          prev.normalisedName != norm) {
        batch.update(
          db.locations,
          LocationsCompanion(
            code: Value(entry.code),
            name: Value(entry.name),
            normalisedName: Value(norm),
            isActive: const Value(true),
            updatedAt: Value(now),
          ),
          where: (l) => l.id.equals(entry.id),
        );
      }
    }

    // Seed verified spelling variants into `location_aliases`.
    for (final kv in kVerifiedAwcAliases.entries) {
      _initMaps();
      final target = _nameMasterMap![kv.value];
      if (target == null) continue;
      batch.insert(
        db.locationAliases,
        LocationAliasesCompanion.insert(
          id: 'loc-alias-${kv.key.replaceAll(' ', '-')}',
          locationId: target.id,
          aliasName: kv.key,
          normalisedAlias: kv.key,
          confirmedAt: now,
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
  });
}

/// Safely migrates any previously imported non-master duplicate AWC rows
/// (e.g. `183` rows from an earlier import) onto the exact 140 canonical AWCs
/// by re-pointing foreign keys and soft-deactivating the duplicate location row.
Future<int> reconcileExistingAwcsToMaster140(AppDatabase db) async {
  await ensureMasterAwcsSeeded(db);
  final masterIds = {for (final e in kMasterAwcs140) e.id};
  final allAwcs = await (db.select(db.locations)
        ..where((l) => l.type.equals(LocationType.awc.code)))
      .get();
  final nonMaster = allAwcs
      .where((l) => l.isActive && !masterIds.contains(l.id))
      .toList();

  var merged = 0;
  final now = DateTime.now().toUtc();
  if (nonMaster.isNotEmpty) {
    await db.transaction(() async {
      for (final dup in nonMaster) {
        final canonical = resolveCanonicalAwc(dup.name);
        if (canonical == null) continue;

        await (db.update(db.children)
              ..where((c) => c.currentAwcId.equals(dup.id)))
            .write(ChildrenCompanion(currentAwcId: Value(canonical.id)));

        await (db.update(db.screeningRecords)
              ..where((s) => s.awcId.equals(dup.id)))
            .write(ScreeningRecordsCompanion(awcId: Value(canonical.id)));

        await (db.update(db.followUpOutcomes)
              ..where((f) => f.awcId.equals(dup.id)))
            .write(FollowUpOutcomesCompanion(awcId: Value(canonical.id)));

        await (db.update(db.childLocationHistory)
              ..where((h) => h.toAwcId.equals(dup.id)))
            .write(ChildLocationHistoryCompanion(toAwcId: Value(canonical.id)));

        await (db.update(db.childLocationHistory)
              ..where((h) => h.fromAwcId.equals(dup.id)))
            .write(
          ChildLocationHistoryCompanion(fromAwcId: Value(canonical.id)),
        );

        // Attach canonical parent subcenter if missing.
        if (dup.parentId != null) {
          final masterRow = await db.locationsDao.findById(canonical.id);
          if (masterRow != null && masterRow.parentId == null) {
            await (db.update(db.locations)
                  ..where((l) => l.id.equals(canonical.id)))
                .write(LocationsCompanion(parentId: Value(dup.parentId)));
          }
        }

        // Preserve raw spelling as alias & soft-deactivate duplicate row.
        await db.into(db.locationAliases).insert(
              LocationAliasesCompanion.insert(
                id: 'loc-alias-mig-${dup.id}',
                locationId: canonical.id,
                aliasName: dup.name,
                normalisedAlias: normaliseLocationForComparison(dup.name),
                confirmedAt: now,
              ),
              mode: InsertMode.insertOrIgnore,
            );
        await (db.update(db.locations)..where((l) => l.id.equals(dup.id))).write(
          LocationsCompanion(
            isActive: const Value(false),
            updatedAt: Value(now),
          ),
        );
        merged++;
      }
    });
  }

  // Always refresh stale AWC labels on pending duplicate/follow-up candidates
  // created before the 140-AWC canonical mapping existed (e.g. TAKLI vs Takali,
  // GAYMUKHI vs Gaymukhi).
  await _refreshPendingCandidateAwcLabels(db);
  return merged;
}

Future<void> _refreshPendingCandidateAwcLabels(AppDatabase db) async {
  final pending = await (db.select(db.duplicateMatchCandidates)
        ..where((c) =>
            c.status.equals(DuplicateCandidateStatus.pending.code) |
            c.status.equals(DuplicateCandidateStatus.reviewLater.code)))
      .get();
  if (pending.isEmpty) return;

  final locById = {
    for (final l in await db.select(db.locations).get()) l.id: l,
  };
  for (final cand in pending) {
    if (cand.importRowId == null) continue;
    final srcRow = await (db.select(db.importRows)
          ..where((r) => r.id.equals(cand.importRowId!)))
        .getSingleOrNull();
    final targetChild = await db.childrenDao.findById(cand.candidateChildId);
    if (srcRow == null || targetChild == null) continue;
    final payload = jsonDecode(srcRow.rawPayloadJson) as Map<String, dynamic>;
    final cells = (payload['cells'] as Map<String, dynamic>?) ?? const {};
    final rawAwc = cells['F']?.toString();
    final targetAwcName = locById[targetChild.currentAwcId]?.name;
    if (!areSameCanonicalAwc(rawAwc, targetAwcName)) continue;

    final reasons = (jsonDecode(cand.matchingReasonsJson) as List<dynamic>)
        .map((e) => e.toString())
        .toList();
    final signals = jsonDecode(cand.signalScoresJson) as Map<String, dynamic>;
    var changed = false;
    final updatedReasons = [
      for (final r in reasons)
        if (r == 'Different Anganwadi Centre')
          () {
            changed = true;
            return 'Same Anganwadi Centre';
          }()
        else
          r,
    ];
    if (signals['awc'] != 'SAME_AWC') {
      signals['awc'] = 'SAME_AWC';
      changed = true;
    }
    if (changed) {
      await (db.update(db.duplicateMatchCandidates)
            ..where((c) => c.id.equals(cand.id)))
          .write(
        DuplicateMatchCandidatesCompanion(
          matchingReasonsJson: Value(jsonEncode(updatedReasons)),
          signalScoresJson: Value(jsonEncode(signals)),
        ),
      );
    }
  }
}

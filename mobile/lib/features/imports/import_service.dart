import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/database/app_database.dart';
import '../../core/database/awc_master_list.dart';
import '../../core/database/local_repositories.dart';
import '../../core/utils/duplicate_matcher.dart';
import '../../core/utils/normaliser.dart';
import '../../shared/domain/nutritrack_enums.dart';
import 'xlsx_reader.dart';

class ImportExecutionSummary {
  const ImportExecutionSummary({
    required this.batchId,
    required this.duplicateBatchDetected,
    required this.totalRows,
    required this.newChildren,
    required this.newScreenings,
    required this.existingSkipped,
    required this.potentialDuplicates,
    required this.confirmedMatches,
    required this.invalidRows,
    required this.unresolvedRows,
    required this.errorLines,
  });

  final String batchId;
  final bool duplicateBatchDetected;
  final int totalRows;
  final int newChildren;
  final int newScreenings;
  final int existingSkipped;
  final int potentialDuplicates;
  final int confirmedMatches;
  final int invalidRows;
  final int unresolvedRows;
  final List<String> errorLines;
}

/// Safe, idempotent Excel import engine supporting independent per-sheet
/// mappings, ADR-012 Visit 1 / Visit 2 repeat follow-ups & month-only dates,
/// immutable `import_rows` provenance, and non-auto-merging duplicate review.
class ExcelImportService {
  ExcelImportService({
    required this.db,
    required this.childrenRepo,
    required this.screeningRepo,
    required this.deviceId,
    this.matcher = const DuplicateMatcher(),
    this.uuid = const Uuid(),
  });

  final AppDatabase db;
  final LocalChildrenRepository childrenRepo;
  final LocalScreeningRepository screeningRepo;
  final String deviceId;
  final DuplicateMatcher matcher;
  final Uuid uuid;

  Future<ImportExecutionSummary> commitWorkbook({
    required ParsedWorkbook workbook,
    required bool treatWeightValuesAsKg,
    String? actorUserId,
    String? actorRole,
  }) async {
    // Ensure the canonical 140 Anganwadi Centres + verified aliases exist
    // before resolving worksheet rows (prevents duplicate AWC rows).
    await ensureMasterAwcsSeeded(db);

    final existingBatch =
        await db.syncAndAuditDao.findBatchBySha256(workbook.fileSha256);
    if (existingBatch != null) {
      return ImportExecutionSummary(
        batchId: existingBatch.id,
        duplicateBatchDetected: true,
        totalRows: workbook.totalDataRows,
        newChildren: 0,
        newScreenings: 0,
        existingSkipped: workbook.totalDataRows,
        potentialDuplicates: 0,
        confirmedMatches: 0,
        invalidRows: 0,
        unresolvedRows: 0,
        errorLines: const [
          'This exact file (matching SHA-256 content hash) has already been imported. Zero duplicate records were created.',
        ],
      );
    }

    final batchId = uuid.v4();
    final now = DateTime.now().toUtc();
    final mappingsJson = jsonEncode({
      for (final s in workbook.sheets)
        s.name: {
          for (final e in s.autoColumnMapping.entries) e.key.name: e.value,
        },
    });

    await db.syncAndAuditDao.insertImportBatch(
      ImportBatchesCompanion.insert(
        id: batchId,
        fileName: workbook.fileName,
        fileSha256: workbook.fileSha256,
        fileSizeBytes: workbook.fileSizeBytes,
        screeningYear: '2026-27',
        columnMappingsJson: mappingsJson,
        status: ImportBatchStatus.importing.code,
        totalRows: Value(workbook.totalDataRows),
        importedBy: Value(actorUserId),
        startedAt: now,
      ),
    );

    var newChildren = 0;
    var newScreenings = 0;
    var existingSkipped = 0;
    var potentialDuplicates = 0;
    var confirmedMatches = 0;
    var invalidRows = 0;
    var unresolvedRows = 0;
    final errorLines = <String>[];

    // Process all Visit 1 rows (Apr–Sep) before Visit 2 rows (Oct–Mar),
    // and process SAM before MAM inside each cycle (ADR-012 / ADR-014).
    final orderedRows = <ParsedWorkbookRow>[
      for (final s in workbook.sheets) ...s.dataRows,
    ]..sort((a, b) {
        final vCmp = a.visitType.index.compareTo(b.visitType.index);
        if (vCmp != 0) return vCmp;
        final sCmp = _sheetSortRank(a.sheetName)
            .compareTo(_sheetSortRank(b.sheetName));
        if (sCmp != 0) return sCmp;
        final nCmp = a.sheetName.compareTo(b.sheetName);
        if (nCmp != 0) return nCmp;
        return a.rowNumber.compareTo(b.rowNumber);
      });

    // Keep resolved DIFFERENT_CHILDREN pairs in memory to avoid re-surfacing
    // rejected matches when evidence is unchanged.
    final rejectedPairs = await _loadRejectedEvidenceHashes();

    // Load active children once into memory to avoid O(N^2) SQLite queries
    // when importing large multi-sheet workbooks.
    final existingTargets = <ExistingMatchTarget>[];
    final exactNameDobIndex = <String, List<ExistingMatchTarget>>{};
    await _loadExistingTargetIndex(existingTargets, exactNameDobIndex);

    for (final row in orderedRows) {
      final importRowId = uuid.v4();
      final rawJson = jsonEncode({
        'sheet': row.sheetName,
        'row': row.rowNumber,
        'monthBanner': row.monthBannerRaw,
        'cells': row.rawCellsByCol,
        'types': row.rawCellTypesByCol,
        'treatWeightAsKg': treatWeightValuesAsKg,
      });

      if (row.isInvalid) {
        await db.syncAndAuditDao.insertImportRow(
          ImportRowsCompanion.insert(
            id: importRowId,
            batchId: batchId,
            sheetName: row.sheetName,
            rowNumber: row.rowNumber,
            rowFingerprint: row.rowFingerprint,
            rawPayloadJson: rawJson,
            rowStatus: ImportRowStatus.invalid.code,
            validationErrorsJson: Value(jsonEncode(row.issues)),
            createdAt: now,
          ),
        );
        invalidRows++;
        errorLines.add(
          '${row.sheetName} row ${row.rowNumber}: ${row.issues.join(", ")}',
        );
        continue;
      }

      final priorRow = await db.syncAndAuditDao.findImportRowByFingerprint(
        row.sheetName,
        row.rowFingerprint,
      );
      if (priorRow != null) {
        await db.syncAndAuditDao.insertImportRow(
          ImportRowsCompanion.insert(
            id: importRowId,
            batchId: batchId,
            sheetName: row.sheetName,
            rowNumber: row.rowNumber,
            rowFingerprint: row.rowFingerprint,
            rawPayloadJson: rawJson,
            rowStatus: ImportRowStatus.existingSkipped.code,
            validationErrorsJson: row.issues.isEmpty
                ? const Value.absent()
                : Value(jsonEncode(row.issues)),
            linkedChildId: Value(priorRow.linkedChildId),
            linkedScreeningId: Value(priorRow.linkedScreeningId),
            createdAt: now,
          ),
        );
        existingSkipped++;
        continue;
      }

      // Resolve location hierarchy without auto-merging numbered AWCs.
      final awc = await _ensureHierarchy(row);

      final subject = MatchSubject(
        name: row.childNameRaw!,
        dob: row.dob,
        genderCode: row.genderCode,
        awcId: awc.id,
        awcNameRaw: row.awcRaw,
      );

      final exactMatches = _findExactNameDobMatches(
        name: row.childNameRaw!,
        dob: row.dob,
        genderCode: row.genderCode,
        rowFingerprint: row.rowFingerprint,
        exactNameDobIndex: exactNameDobIndex,
        rejectedPairs: rejectedPairs,
      );

      // ADR-014:
      // - Visit 1 (Apr–Sep): register every child from SAM & MAM; only queue
      //   exact (normalisedName + exact DOB) collisions for human review so
      //   twins & distinct children are never blocked.
      // - Visit 2 (Oct–Mar): auto-attach a follow-up screening when there is a
      //   unique exact (normalisedName + exact DOB) match without gender
      //   contradiction; otherwise run tightened multi-signal review matching.
      if (row.visitType == ScreeningCycleType.visit2 &&
          exactMatches.length == 1) {
        final matched = exactMatches.single;
        await db.syncAndAuditDao.insertImportRow(
          ImportRowsCompanion.insert(
            id: importRowId,
            batchId: batchId,
            sheetName: row.sheetName,
            rowNumber: row.rowNumber,
            rowFingerprint: row.rowFingerprint,
            rawPayloadJson: rawJson,
            rowStatus: ImportRowStatus.matchedSame.code,
            validationErrorsJson: row.issues.isEmpty
                ? const Value.absent()
                : Value(jsonEncode(row.issues)),
            createdAt: now,
          ),
        );
        final screening = await _createScreeningAndReferral(
          row: row,
          childId: matched.childId,
          awcId: awc.id,
          importRowId: importRowId,
          treatWeightValuesAsKg: treatWeightValuesAsKg,
          now: now,
          actorUserId: actorUserId,
          actorRole: actorRole,
        );
        await (db.update(db.importRows)..where((r) => r.id.equals(importRowId)))
            .write(
          ImportRowsCompanion(
            linkedChildId: Value(matched.childId),
            linkedScreeningId: Value(screening.id),
          ),
        );
        confirmedMatches++;
        newScreenings++;
        continue;
      }

      List<DuplicateCandidateResult> activeCandidates;
      if (row.visitType == ScreeningCycleType.visit1) {
        // Only exact (name + DOB) collisions are queued during Visit 1.
        activeCandidates = exactMatches
            .map((t) => matcher.evaluatePair(subject, t))
            .whereType<DuplicateCandidateResult>()
            .toList();
      } else if (exactMatches.length > 1) {
        // Ambiguous exact (name + DOB) match: never guess — queue all.
        activeCandidates = exactMatches
            .map((t) => matcher.evaluatePair(subject, t))
            .whereType<DuplicateCandidateResult>()
            .toList();
      } else {
        activeCandidates = matcher
            .findCandidates(source: subject, existingTargets: existingTargets)
            .where((c) {
          final key = '${c.target.childId}|${row.rowFingerprint}';
          return !rejectedPairs.contains(key);
        }).toList();
      }

      if (activeCandidates.isNotEmpty) {
        // NEVER auto-merge fuzzy/ambiguous matches! Store provenance + pending
        // candidates for explicit human review.
        await db.syncAndAuditDao.insertImportRow(
          ImportRowsCompanion.insert(
            id: importRowId,
            batchId: batchId,
            sheetName: row.sheetName,
            rowNumber: row.rowNumber,
            rowFingerprint: row.rowFingerprint,
            rawPayloadJson: rawJson,
            rowStatus: ImportRowStatus.duplicatePending.code,
            validationErrorsJson: row.issues.isEmpty
                ? const Value.absent()
                : Value(jsonEncode(row.issues)),
            createdAt: now,
          ),
        );
        for (final cand in activeCandidates) {
          await db.into(db.duplicateMatchCandidates).insert(
                DuplicateMatchCandidatesCompanion.insert(
                  id: uuid.v4(),
                  sourceType: 'IMPORT_ROW',
                  importRowId: Value(importRowId),
                  candidateChildId: cand.target.childId,
                  confidenceTier: cand.tier.code,
                  compositeScore: cand.compositeScore,
                  signalScoresJson: jsonEncode(cand.signalBreakdown),
                  matchingReasonsJson: jsonEncode(cand.reasons),
                  status: DuplicateCandidateStatus.pending.code,
                  createdAt: now,
                ),
              );
        }
        potentialDuplicates++;
        unresolvedRows++;
        continue;
      }

      // No collision -> safely create permanent child + screening + provenance!
      await db.syncAndAuditDao.insertImportRow(
        ImportRowsCompanion.insert(
          id: importRowId,
          batchId: batchId,
          sheetName: row.sheetName,
          rowNumber: row.rowNumber,
          rowFingerprint: row.rowFingerprint,
          rawPayloadJson: rawJson,
          rowStatus: ImportRowStatus.validNew.code,
          validationErrorsJson: row.issues.isEmpty
              ? const Value.absent()
              : Value(jsonEncode(row.issues)),
          createdAt: now,
        ),
      );

      final child = await childrenRepo.registerChild(
        displayName: row.childNameRaw!,
        currentAwcId: awc.id,
        registrationDate: row.screeningDate,
        source: RegistrationSource.excelImport,
        dob: row.dob,
        gender: Gender.fromCode(row.genderCode),
        actorUserId: actorUserId,
        actorRole: actorRole,
      );
      final screening = await _createScreeningAndReferral(
        row: row,
        childId: child.id,
        awcId: awc.id,
        importRowId: importRowId,
        treatWeightValuesAsKg: treatWeightValuesAsKg,
        now: now,
        actorUserId: actorUserId,
        actorRole: actorRole,
      );

      final newTarget = ExistingMatchTarget(
        childId: child.id,
        permanentChildId: child.permanentChildId,
        displayName: child.displayName,
        awcLabel: awc.name,
        latestClassification: screening.classification,
        subject: MatchSubject(
          name: child.displayName,
          dob: child.dob,
          genderCode: child.gender,
          awcId: child.currentAwcId,
          awcNameRaw: awc.name,
        ),
      );
      existingTargets.add(newTarget);
      _indexExactTarget(exactNameDobIndex, newTarget);

      await (db.update(db.importRows)..where((r) => r.id.equals(importRowId)))
          .write(
        ImportRowsCompanion(
          linkedChildId: Value(child.id),
          linkedScreeningId: Value(screening.id),
        ),
      );
      newChildren++;
      newScreenings++;
    }

    final finalStatus = unresolvedRows > 0
        ? ImportBatchStatus.reviewRequired
        : (invalidRows > 0
            ? ImportBatchStatus.partial
            : ImportBatchStatus.completed);

    await (db.update(db.importBatches)..where((b) => b.id.equals(batchId)))
        .write(
      ImportBatchesCompanion(
        status: Value(finalStatus.code),
        newRecords: Value(newScreenings),
        existingDetected: Value(existingSkipped),
        potentialDuplicates: Value(potentialDuplicates),
        confirmedMatches: Value(confirmedMatches),
        invalidRows: Value(invalidRows),
        unresolvedRows: Value(unresolvedRows),
        completedAt: Value(DateTime.now().toUtc()),
      ),
    );

    await db.syncAndAuditDao.appendAudit(
      AuditRecordsCompanion.insert(
        id: uuid.v4(),
        actorUserId: Value(actorUserId),
        actorRole: Value(actorRole),
        deviceId: deviceId,
        source: 'EXCEL_IMPORT',
        action: 'IMPORT_BATCH_COMMITTED',
        entityType: 'IMPORT_BATCH',
        entityId: batchId,
        newValuesJson: Value(jsonEncode({
          'newChildren': newChildren,
          'newScreenings': newScreenings,
          'confirmedMatches': confirmedMatches,
          'existingSkipped': existingSkipped,
          'potentialDuplicates': potentialDuplicates,
          'invalidRows': invalidRows,
        })),
        occurredAt: DateTime.now().toUtc(),
      ),
    );

    return ImportExecutionSummary(
      batchId: batchId,
      duplicateBatchDetected: false,
      totalRows: orderedRows.length,
      newChildren: newChildren,
      newScreenings: newScreenings,
      existingSkipped: existingSkipped,
      potentialDuplicates: potentialDuplicates,
      confirmedMatches: confirmedMatches,
      invalidRows: invalidRows,
      unresolvedRows: unresolvedRows,
      errorLines: errorLines,
    );
  }

  int _sheetSortRank(String sheetName) {
    final upper = sheetName.trim().toUpperCase();
    if (upper.contains('SAM')) return 0;
    if (upper.contains('MAM')) return 1;
    return 2;
  }

  String _dobKey(DateTime dob) =>
      '${dob.year.toString().padLeft(4, '0')}-${dob.month.toString().padLeft(2, '0')}-${dob.day.toString().padLeft(2, '0')}';

  void _indexExactTarget(
    Map<String, List<ExistingMatchTarget>> index,
    ExistingMatchTarget target,
  ) {
    final dob = target.subject.dob;
    if (dob == null) return;
    final dk = _dobKey(dob);
    final keys = <String>{
      normaliseNameForComparison(target.subject.name),
      ...target.subject.aliases.map(normaliseNameForComparison),
    }..removeWhere((s) => s.isEmpty);
    for (final normName in keys) {
      final list = index.putIfAbsent('$normName|$dk', () => []);
      if (!list.any((e) => e.childId == target.childId)) {
        list.add(target);
      }
    }
  }

  Future<void> _loadExistingTargetIndex(
    List<ExistingMatchTarget> targets,
    Map<String, List<ExistingMatchTarget>> exactNameDobIndex,
  ) async {
    final rows = await (db.select(db.children)
          ..where((c) => c.mergedIntoChildId.isNull()))
        .get();
    if (rows.isEmpty) return;

    final awcs = {
      for (final l in await db.locationsDao.listByType(LocationType.awc.code))
        l.id: l,
    };
    final allAliases = await db.select(db.childNameAliases).get();
    final aliasesByChild = <String, List<String>>{};
    for (final a in allAliases) {
      aliasesByChild.putIfAbsent(a.childId, () => []).add(a.aliasName);
    }

    for (final c in rows) {
      final latest = await db.screeningDao.getLatestActiveForChild(c.id);
      final awc = awcs[c.currentAwcId];
      final target = ExistingMatchTarget(
        childId: c.id,
        permanentChildId: c.permanentChildId,
        displayName: c.displayName,
        awcLabel: awc?.name,
        latestClassification: latest?.classification,
        subject: MatchSubject(
          name: c.displayName,
          aliases: aliasesByChild[c.id] ?? const [],
          dob: c.dob,
          genderCode: c.gender,
          guardianName: c.guardianName,
          guardianContact: c.guardianContact,
          awcId: c.currentAwcId,
          awcNameRaw: awc?.name,
        ),
      );
      targets.add(target);
      _indexExactTarget(exactNameDobIndex, target);
    }
  }

  List<ExistingMatchTarget> _findExactNameDobMatches({
    required String name,
    required DateTime? dob,
    required String genderCode,
    required String rowFingerprint,
    required Map<String, List<ExistingMatchTarget>> exactNameDobIndex,
    required Set<String> rejectedPairs,
  }) {
    if (dob == null) return const [];
    final normName = normaliseNameForComparison(name);
    if (normName.isEmpty) return const [];
    final bucket = exactNameDobIndex['$normName|${_dobKey(dob)}'];
    if (bucket == null || bucket.isEmpty) return const [];
    final srcG = normaliseGenderCode(genderCode);
    return bucket.where((t) {
      if (rejectedPairs.contains('${t.childId}|$rowFingerprint')) return false;
      final tgtG = normaliseGenderCode(t.subject.genderCode);
      if (srcG != 'UNKNOWN' && tgtG != 'UNKNOWN' && srcG != tgtG) return false;
      return true;
    }).toList();
  }

  Future<ScreeningRecord> _createScreeningAndReferral({
    required ParsedWorkbookRow row,
    required String childId,
    required String awcId,
    required String importRowId,
    required bool treatWeightValuesAsKg,
    required DateTime now,
    String? actorUserId,
    String? actorRole,
  }) async {
    final weightKg = row.weightRawNumeric == null
        ? null
        : (treatWeightValuesAsKg
            ? row.weightRawNumeric!
            : row.weightRawNumeric! / 1000.0);

    final cycleId = await _ensureCycle(row.screeningYear, row.visitType);
    final screening = await screeningRepo.addScreening(
      childId: childId,
      awcId: awcId,
      cycleId: cycleId,
      screeningYear: row.screeningYear,
      visitType: row.visitType,
      screeningDate: row.screeningDate,
      screeningDatePrecision: row.screeningDatePrecision,
      screeningMonthLabel: row.screeningMonthLabel,
      classification: row.classification,
      sourceType: ScreeningSourceType.excelImport,
      reportedAgeRaw: row.ageRaw,
      heightCm: row.heightCm,
      weightKg: weightKg,
      muacCm: row.muacCm,
      headCircumferenceCm: row.headCircumferenceCm,
      sdScoreRaw: row.sdScoreRaw,
      bilateralPittingOedema: TriStateFlag.fromCode(row.oedemaCode),
      immunizationStatus: TriStateFlag.fromCode(row.immunizationCode),
      defectsAtBirthCode: row.defectsCode,
      deficienciesCode: row.deficienciesCode,
      diseasesCode: row.diseasesCode,
      developmentalDelaysCode: row.delaysCode,
      otherObservations: row.otherObservations,
      remarks: row.remarksRaw,
      sourceImportRowId: importRowId,
      actorUserId: actorUserId,
      actorRole: actorRole,
    );

    if ((row.whereReferRaw?.isNotEmpty ?? false) ||
        (row.referredRaw?.isNotEmpty ?? false)) {
      await db.screeningDao.insertReferral(
        ReferralRecordsCompanion.insert(
          id: uuid.v4(),
          screeningRecordId: screening.id,
          isReferred: Value(
            row.referredRaw == null
                ? TriStateFlag.unknown.code
                : normaliseTriStateCode(row.referredRaw),
          ),
          referredLocationRaw: Value(row.whereReferRaw),
          referredFacilityNormalised: Value(
            row.whereReferRaw == null
                ? null
                : normaliseNameForComparison(row.whereReferRaw!),
          ),
          feedbackStatus: Value(row.feedbackRaw),
          createdBy: Value(actorUserId),
          createdAt: now,
        ),
      );
    }

    return screening;
  }

  Future<Location> _ensureHierarchy(ParsedWorkbookRow row) async {
    Future<Location> ensureNode(
      LocationType type,
      String? raw,
      String? parentId,
    ) async {
      final label = (raw?.trim().isNotEmpty ?? false)
          ? raw!.trim()
          : 'Unspecified ${type.code}';
      final found = await db.locationsDao.resolveByRawLabel(
        type: type.code,
        rawLabel: label,
        parentId: parentId,
      );
      if (found != null) return found;
      final now = DateTime.now().toUtc();
      final id = uuid.v4();
      await db.locationsDao.insertLocation(
        LocationsCompanion.insert(
          id: id,
          type: type.code,
          name: label,
          normalisedName: normaliseLocationForComparison(label),
          parentId: Value(parentId),
          createdAt: now,
          updatedAt: now,
        ),
      );
      return (await db.locationsDao.findById(id))!;
    }

    final block = await ensureNode(LocationType.block, row.blockRaw, null);
    final beet = await ensureNode(LocationType.beet, row.beetRaw, block.id);
    final phc = await ensureNode(LocationType.phc, row.phcRaw, beet.id);
    final sub =
        await ensureNode(LocationType.subcenter, row.subcenterRaw, phc.id);

    // First resolve against the canonical 140 AWC master list regardless of
    // slight subcenter spelling drift (fixes 183 -> 140 duplicate AWC bug).
    final canonical = resolveCanonicalAwc(row.awcRaw);
    if (canonical != null) {
      final master = await db.locationsDao.findById(canonical.id);
      if (master != null) {
        if (master.parentId == null) {
          await (db.update(db.locations)
                ..where((l) => l.id.equals(master.id)))
              .write(LocationsCompanion(parentId: Value(sub.id)));
          return (await db.locationsDao.findById(master.id))!;
        }
        return master;
      }
    }

    // Fallback for genuinely unknown AWCs outside the 140 master list.
    final fallbackAwc = await db.locationsDao.resolveByRawLabel(
      type: LocationType.awc.code,
      rawLabel: (row.awcRaw?.trim().isNotEmpty ?? false)
          ? row.awcRaw!.trim()
          : 'Unspecified AWC',
    );
    if (fallbackAwc != null) return fallbackAwc;
    return ensureNode(LocationType.awc, row.awcRaw, sub.id);
  }

  Future<String> _ensureCycle(String year, ScreeningCycleType type) async {
    final existing = await db.screeningDao.findCycle(year, type.code);
    if (existing != null) return existing.id;
    final id = 'cyc-$year-${type.code.toLowerCase()}';
    await db.screeningDao.upsertCycle(
      ScreeningCyclesCompanion.insert(
        id: id,
        screeningYear: year,
        cycleType: type.code,
        label: '$year · ${type.code}',
        startDate: DateTime.utc(2026, type == ScreeningCycleType.visit2 ? 10 : 4, 1),
        endDate: DateTime.utc(2027, type == ScreeningCycleType.visit1 ? 9 : 3, 30),
      ),
    );
    return id;
  }

  Future<Set<String>> _loadRejectedEvidenceHashes() async {
    final rows = await (db.select(db.duplicateReviewDecisions)
          ..where((d) =>
              d.decision.equals(DuplicateDecisionType.differentChildren.code)))
        .get();
    final set = <String>{};
    for (final d in rows) {
      final map = jsonDecode(d.evidenceSnapshotJson) as Map<String, dynamic>;
      final cid = map['candidateChildId'];
      final fp = map['rowFingerprint'];
      if (cid is String && fp is String) set.add('$cid|$fp');
    }
    return set;
  }
}

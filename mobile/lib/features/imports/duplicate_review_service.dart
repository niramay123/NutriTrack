import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/database/app_database.dart';
import '../../core/database/local_repositories.dart';
import '../../core/utils/date_age_utils.dart';
import '../../core/utils/normaliser.dart';
import '../../shared/domain/nutritrack_enums.dart';

class DuplicateCandidateDetail {
  const DuplicateCandidateDetail({
    required this.candidate,
    required this.sourceRow,
    required this.sourcePayload,
    required this.targetChild,
    required this.targetAwcName,
    required this.targetLatestScreening,
    required this.reasons,
  });

  final DuplicateMatchCandidate candidate;
  final ImportRow? sourceRow;
  final Map<String, dynamic> sourcePayload;
  final Child targetChild;
  final String targetAwcName;
  final ScreeningRecord? targetLatestScreening;
  final List<String> reasons;
}

enum DuplicateResolutionOutcome {
  linkedAsFollowUp,
  createdNewChild,
  dismissedWaitingOthers,
  dismissedAlreadyLinked,
  savedForLater,
}

class DuplicateResolutionResult {
  const DuplicateResolutionResult({
    required this.outcome,
    this.dismissedSiblingIds = const [],
    this.remainingSiblingCount = 0,
  });

  final DuplicateResolutionOutcome outcome;
  final List<String> dismissedSiblingIds;
  final int remainingSiblingCount;
}

class ChildMergePreview {
  const ChildMergePreview({
    required this.sourceChild,
    required this.targetChild,
    required this.screeningCount,
    required this.followUpCount,
    required this.aliasCount,
  });

  final Child sourceChild;
  final Child targetChild;
  final int screeningCount;
  final int followUpCount;
  final int aliasCount;
}

/// Handles explicit human duplicate review (`SAME_CHILD`, `DIFFERENT_CHILDREN`,
/// `REVIEW_LATER`) and transactional, reversible-metadata child profile merges.
class DuplicateReviewService {
  DuplicateReviewService({
    required this.db,
    required this.childrenRepo,
    required this.screeningRepo,
    required this.deviceId,
    this.uuid = const Uuid(),
  });

  final AppDatabase db;
  final LocalChildrenRepository childrenRepo;
  final LocalScreeningRepository screeningRepo;
  final String deviceId;
  final Uuid uuid;

  Future<List<DuplicateCandidateDetail>> listPendingDetails() async {
    final rows = await (db.select(db.duplicateMatchCandidates)
          ..where((c) =>
              c.status.equals(DuplicateCandidateStatus.pending.code) |
              c.status.equals(DuplicateCandidateStatus.reviewLater.code))
          ..orderBy([(c) => OrderingTerm.desc(c.compositeScore)]))
        .get();

    final locations = {
      for (final l in await db.select(db.locations).get()) l.id: l,
    };
    final out = <DuplicateCandidateDetail>[];
    for (final c in rows) {
      final target = await db.childrenDao.findById(c.candidateChildId);
      if (target == null) continue;
      ImportRow? srcRow;
      Map<String, dynamic> payload = const {};
      if (c.importRowId != null) {
        srcRow = await (db.select(db.importRows)
              ..where((r) => r.id.equals(c.importRowId!)))
            .getSingleOrNull();
        if (srcRow != null) {
          payload = jsonDecode(srcRow.rawPayloadJson) as Map<String, dynamic>;
        }
      }
      final latest = await db.screeningDao.getLatestActiveForChild(target.id);
      final reasons = (jsonDecode(c.matchingReasonsJson) as List<dynamic>)
          .map((e) => e.toString())
          .toList();
      out.add(
        DuplicateCandidateDetail(
          candidate: c,
          sourceRow: srcRow,
          sourcePayload: payload,
          targetChild: target,
          targetAwcName: locations[target.currentAwcId]?.name ?? 'Unknown AWC',
          targetLatestScreening: latest,
          reasons: reasons,
        ),
      );
    }
    int tierRank(String t) => switch (t) {
          'HIGH' => 0,
          'MEDIUM' => 1,
          _ => 2,
        };
    out.sort((a, b) {
      final cmp = tierRank(a.candidate.confidenceTier)
          .compareTo(tierRank(b.candidate.confidenceTier));
      if (cmp != 0) return cmp;
      return b.candidate.compositeScore.compareTo(a.candidate.compositeScore);
    });
    return out;
  }

  /// Resolves a duplicate candidate with explicit human confirmation.
  /// Never overwrites prior screenings; attaches new Visit 2 follow-up rows
  /// to the SAME `child_id` (using month-only precision per ADR-012 when needed).
  ///
  /// When a single incoming Excel row produced multiple candidate cards:
  /// - Choosing `SAME_CHILD` links the row once and auto-dismisses sibling
  ///   pending/review-later cards so the row can never be linked twice.
  /// - Choosing `DIFFERENT_CHILDREN` registers a new child only after all
  ///   other pending candidates for that row are rejected (and never throws
  ///   a UNIQUE constraint error if the row already has a saved screening).
  Future<DuplicateResolutionResult> resolveCandidate({
    required String candidateId,
    required DuplicateDecisionType decision,
    String? notes,
    String? actorUserId,
    String? actorRole,
  }) async {
    return db.transaction(() async {
      final cand = await (db.select(db.duplicateMatchCandidates)
            ..where((c) => c.id.equals(candidateId)))
          .getSingleOrNull();
      if (cand == null) throw StateError('Candidate not found: $candidateId');
      final now = DateTime.now().toUtc();

      final newStatus = switch (decision) {
        DuplicateDecisionType.sameChild =>
          DuplicateCandidateStatus.resolvedSame,
        DuplicateDecisionType.differentChildren =>
          DuplicateCandidateStatus.resolvedDifferent,
        DuplicateDecisionType.reviewLater =>
          DuplicateCandidateStatus.reviewLater,
      };

      ImportRow? srcRow;
      if (cand.importRowId != null) {
        srcRow = await (db.select(db.importRows)
              ..where((r) => r.id.equals(cand.importRowId!)))
            .getSingleOrNull();
      }
      if (decision == DuplicateDecisionType.sameChild &&
          srcRow != null &&
          srcRow.linkedScreeningId != null) {
        throw StateError(
          'This incoming row is already linked to a screening record.',
        );
      }

      final siblingCandidates = srcRow == null
          ? const <DuplicateMatchCandidate>[]
          : await (db.select(db.duplicateMatchCandidates)
                ..where((c) =>
                    c.importRowId.equals(srcRow!.id) &
                    c.id.isNotValue(candidateId) &
                    (c.status.equals(DuplicateCandidateStatus.pending.code) |
                        c.status
                            .equals(DuplicateCandidateStatus.reviewLater.code))))
              .get();

      await (db.update(db.duplicateMatchCandidates)
            ..where((c) => c.id.equals(candidateId)))
          .write(DuplicateMatchCandidatesCompanion(status: Value(newStatus.code)));

      final decisionNotes = (decision == DuplicateDecisionType.differentChildren &&
              srcRow != null &&
              srcRow.linkedScreeningId != null &&
              (notes == null || notes.trim().isEmpty))
          ? 'Marked different (incoming row already linked to a saved screening).'
          : notes;

      await db.into(db.duplicateReviewDecisions).insertOnConflictUpdate(
            DuplicateReviewDecisionsCompanion.insert(
              id: uuid.v4(),
              candidateId: candidateId,
              decision: decision.code,
              evidenceSnapshotJson: jsonEncode({
                'candidateChildId': cand.candidateChildId,
                'rowFingerprint': srcRow?.rowFingerprint,
              }),
              notes: Value(decisionNotes),
              decidedBy: Value(actorUserId),
              decidedAt: now,
            ),
          );

      var outcome = switch (decision) {
        DuplicateDecisionType.sameChild =>
          DuplicateResolutionOutcome.linkedAsFollowUp,
        DuplicateDecisionType.differentChildren =>
          DuplicateResolutionOutcome.createdNewChild,
        DuplicateDecisionType.reviewLater =>
          DuplicateResolutionOutcome.savedForLater,
      };
      final dismissedSiblingIds = <String>[];
      var remainingSiblingCount = 0;

      if (srcRow != null && decision == DuplicateDecisionType.sameChild) {
        final target = await db.childrenDao.findById(cand.candidateChildId);
        if (target != null) {
          final payload =
              jsonDecode(srcRow.rawPayloadJson) as Map<String, dynamic>;
          final cells = (payload['cells'] as Map<String, dynamic>?) ?? const {};
          final monthBanner = payload['monthBanner'] as String?;
          final rawName = (cells['G'] ?? '').toString().trim();
          if (rawName.isNotEmpty &&
              normaliseNameForComparison(rawName) != target.normalisedName) {
            await childrenRepo.addAlias(
              childId: target.id,
              aliasName: rawName,
              type: AliasType.importVariant,
              sourceImportRowId: srcRow.id,
              actorUserId: actorUserId,
              actorRole: actorRole,
            );
          }

          final screening = await _createScreeningFromImportRow(
            row: srcRow,
            cells: cells,
            monthBanner: monthBanner,
            treatWeightAsKg: (payload['treatWeightAsKg'] as bool?) ?? true,
            childId: target.id,
            awcId: target.currentAwcId,
            actorUserId: actorUserId,
            actorRole: actorRole,
          );

          await (db.update(db.importRows)
                ..where((r) => r.id.equals(srcRow!.id)))
              .write(
            ImportRowsCompanion(
              rowStatus: Value(ImportRowStatus.matchedSame.code),
              linkedChildId: Value(target.id),
              linkedScreeningId: Value(screening.id),
            ),
          );

          // Auto-dismiss any other open candidate cards for this same Excel
          // row so a single incoming screening can never be linked twice.
          for (final sib in siblingCandidates) {
            await (db.update(db.duplicateMatchCandidates)
                  ..where((c) => c.id.equals(sib.id)))
                .write(
              DuplicateMatchCandidatesCompanion(
                status: Value(DuplicateCandidateStatus.resolvedDifferent.code),
              ),
            );
            await db.into(db.duplicateReviewDecisions).insertOnConflictUpdate(
                  DuplicateReviewDecisionsCompanion.insert(
                    id: uuid.v4(),
                    candidateId: sib.id,
                    decision: DuplicateDecisionType.differentChildren.code,
                    evidenceSnapshotJson: jsonEncode({
                      'candidateChildId': sib.candidateChildId,
                      'rowFingerprint': srcRow.rowFingerprint,
                    }),
                    notes: Value(
                      'Auto-dismissed: incoming row linked to ${target.permanentChildId} as same child.',
                    ),
                    decidedBy: Value(actorUserId),
                    decidedAt: now,
                  ),
                );
            await db.syncAndAuditDao.appendAudit(
              AuditRecordsCompanion.insert(
                id: uuid.v4(),
                actorUserId: Value(actorUserId),
                actorRole: Value(actorRole),
                deviceId: deviceId,
                source: 'MOBILE_APP',
                action: 'DUPLICATE_AUTO_DISMISSED',
                entityType: 'DUPLICATE_CANDIDATE',
                entityId: sib.id,
                reason: Value(
                  'Incoming row linked to ${target.permanentChildId} as same child.',
                ),
                occurredAt: now,
              ),
            );
            dismissedSiblingIds.add(sib.id);
          }
        }
      } else if (srcRow != null &&
          decision == DuplicateDecisionType.differentChildren) {
        if (srcRow.linkedScreeningId != null) {
          // Guard against legacy multi-candidate rows already linked by an
          // earlier decision (avoids UNIQUE constraint crash & duplicate child).
          outcome = DuplicateResolutionOutcome.dismissedAlreadyLinked;
        } else if (siblingCandidates.isNotEmpty) {
          // Wait until every candidate match for this Excel row is rejected
          // before registering a brand-new child profile.
          outcome = DuplicateResolutionOutcome.dismissedWaitingOthers;
          remainingSiblingCount = siblingCandidates.length;
        } else {
          final payload =
              jsonDecode(srcRow.rawPayloadJson) as Map<String, dynamic>;
          final cells = (payload['cells'] as Map<String, dynamic>?) ?? const {};
          final monthBanner = payload['monthBanner'] as String?;
          final rawName = (cells['G'] ?? 'Unnamed').toString().trim();
          final awcName = (cells['F'] ?? 'Unspecified AWC').toString().trim();
          final awc = await childrenRepo.ensureAwc(name: awcName);
          final newChild = await childrenRepo.registerChild(
            displayName: rawName,
            currentAwcId: awc.id,
            registrationDate: _parseAnchorDate(monthBanner).date,
            source: RegistrationSource.excelImport,
            dob: tryParseUserDate((cells['H'] ?? '').toString()),
            gender: Gender.fromCode(
              normaliseGenderCode((cells['J'] ?? '').toString()),
            ),
            actorUserId: actorUserId,
            actorRole: actorRole,
          );
          final screening = await _createScreeningFromImportRow(
            row: srcRow,
            cells: cells,
            monthBanner: monthBanner,
            treatWeightAsKg: (payload['treatWeightAsKg'] as bool?) ?? true,
            childId: newChild.id,
            awcId: awc.id,
            actorUserId: actorUserId,
            actorRole: actorRole,
          );
          await (db.update(db.importRows)
                ..where((r) => r.id.equals(srcRow!.id)))
              .write(
            ImportRowsCompanion(
              rowStatus: Value(ImportRowStatus.confirmedDifferent.code),
              linkedChildId: Value(newChild.id),
              linkedScreeningId: Value(screening.id),
            ),
          );
          outcome = DuplicateResolutionOutcome.createdNewChild;
        }
      }

      await db.syncAndAuditDao.appendAudit(
        AuditRecordsCompanion.insert(
          id: uuid.v4(),
          actorUserId: Value(actorUserId),
          actorRole: Value(actorRole),
          deviceId: deviceId,
          source: 'MOBILE_APP',
          action: 'DUPLICATE_DECISION_${decision.code}',
          entityType: 'DUPLICATE_CANDIDATE',
          entityId: candidateId,
          reason: Value(decisionNotes),
          occurredAt: now,
        ),
      );

      return DuplicateResolutionResult(
        outcome: outcome,
        dismissedSiblingIds: dismissedSiblingIds,
        remainingSiblingCount: remainingSiblingCount,
      );
    });
  }

  /// Resolves multiple human-selected candidates as `SAME_CHILD` follow-ups.
  /// Guards against accidentally linking the same incoming `importRowId` twice.
  Future<({int linkedCount, int skippedCount})> resolveBatchAsSame({
    required Iterable<String> candidateIds,
    String? notes,
    String? actorUserId,
    String? actorRole,
  }) async {
    var linked = 0;
    var skipped = 0;
    final seenImportRowIds = <String>{};

    for (final candidateId in candidateIds) {
      final cand = await (db.select(db.duplicateMatchCandidates)
            ..where((c) => c.id.equals(candidateId)))
          .getSingleOrNull();
      if (cand == null) {
        skipped++;
        continue;
      }
      final rowId = cand.importRowId;
      if (rowId != null && !seenImportRowIds.add(rowId)) {
        skipped++;
        continue;
      }
      try {
        await resolveCandidate(
          candidateId: candidateId,
          decision: DuplicateDecisionType.sameChild,
          notes: notes ?? 'Batch confirmed same child as follow-up',
          actorUserId: actorUserId,
          actorRole: actorRole,
        );
        linked++;
      } on StateError {
        skipped++;
      }
    }

    return (linkedCount: linked, skippedCount: skipped);
  }

  Future<ChildMergePreview> previewMerge({
    required String sourceChildId,
    required String targetChildId,
  }) async {
    final source = await db.childrenDao.findById(sourceChildId);
    final target = await db.childrenDao.findById(targetChildId);
    if (source == null || target == null) {
      throw StateError('Both source and target children must exist.');
    }
    final screenings = await (db.select(db.screeningRecords)
          ..where((s) => s.childId.equals(sourceChildId)))
        .get();
    final followUps = await (db.select(db.followUpOutcomes)
          ..where((f) => f.childId.equals(sourceChildId)))
        .get();
    final aliases = await db.childrenDao.listAliasesForChild(sourceChildId);
    return ChildMergePreview(
      sourceChild: source,
      targetChild: target,
      screeningCount: screenings.length,
      followUpCount: followUps.length,
      aliasCount: aliases.length,
    );
  }

  /// Controlled transactional merge — preserves 100% of screening records,
  /// keeps old permanent ID searchable as `OLD_CHILD_ID` alias, records full
  /// `child_merge_history`, and soft-archives the merged source profile.
  Future<ChildMergeHistoryData> mergeChildren({
    required String sourceChildId,
    required String targetChildId,
    required String reason,
    String? actorUserId,
    String? actorRole,
  }) async {
    if (sourceChildId == targetChildId) {
      throw ArgumentError('Cannot merge a child into itself.');
    }
    if (reason.trim().isEmpty) {
      throw ArgumentError('Merge reason is required.');
    }
    return db.transaction(() async {
      final source = await db.childrenDao.findById(sourceChildId);
      final target = await db.childrenDao.findById(targetChildId);
      if (source == null || target == null) {
        throw StateError('Both source and target children must exist.');
      }
      final now = DateTime.now().toUtc();

      final srcScreenings = await (db.select(db.screeningRecords)
            ..where((s) => s.childId.equals(sourceChildId)))
          .get();
      final movedScreeningIds = srcScreenings.map((s) => s.id).toList();
      await (db.update(db.screeningRecords)
            ..where((s) => s.childId.equals(sourceChildId)))
          .write(ScreeningRecordsCompanion(childId: Value(targetChildId)));

      await (db.update(db.statusTransitions)
            ..where((t) => t.childId.equals(sourceChildId)))
          .write(StatusTransitionsCompanion(childId: Value(targetChildId)));

      final srcFollowUps = await (db.select(db.followUpOutcomes)
            ..where((f) => f.childId.equals(sourceChildId)))
          .get();
      final movedFollowUpIds = <String>[];
      for (final fu in srcFollowUps) {
        final conflict = await (db.select(db.followUpOutcomes)
              ..where((t) =>
                  t.childId.equals(targetChildId) &
                  t.cycleId.equals(fu.cycleId)))
            .getSingleOrNull();
        if (conflict == null) {
          await (db.update(db.followUpOutcomes)
                ..where((f) => f.id.equals(fu.id)))
              .write(FollowUpOutcomesCompanion(childId: Value(targetChildId)));
          movedFollowUpIds.add(fu.id);
        }
      }

      final srcAliases = await db.childrenDao.listAliasesForChild(sourceChildId);
      final movedAliasIds = <String>[];
      for (final a in srcAliases) {
        await db.childrenDao.insertAlias(
          ChildNameAliasesCompanion.insert(
            id: uuid.v4(),
            childId: targetChildId,
            aliasName: a.aliasName,
            normalisedAlias: a.normalisedAlias,
            aliasType: a.aliasType,
            sourceImportRowId: Value(a.sourceImportRowId),
            createdBy: Value(actorUserId),
            createdAt: now,
          ),
        );
        movedAliasIds.add(a.id);
      }

      // Preserve old permanent ID as searchable alias!
      await db.childrenDao.insertAlias(
        ChildNameAliasesCompanion.insert(
          id: uuid.v4(),
          childId: targetChildId,
          aliasName: source.permanentChildId,
          normalisedAlias: normaliseNameForComparison(source.permanentChildId),
          aliasType: AliasType.oldChildId.code,
          createdBy: Value(actorUserId),
          createdAt: now,
        ),
      );

      // Soft-archive merged source child (zero rows deleted!).
      await (db.update(db.children)..where((c) => c.id.equals(sourceChildId)))
          .write(
        ChildrenCompanion(
          mergedIntoChildId: Value(targetChildId),
          isArchived: const Value(true),
          archivedAt: Value(now),
          archivedBy: Value(actorUserId),
          archiveReason: Value('Merged into ${target.permanentChildId}: $reason'),
          updatedAt: Value(now),
        ),
      );

      final mergeId = uuid.v4();
      await db.into(db.childMergeHistory).insert(
            ChildMergeHistoryCompanion.insert(
              id: mergeId,
              sourceChildId: sourceChildId,
              targetChildId: targetChildId,
              oldPermanentChildId: source.permanentChildId,
              movedScreeningIdsJson: jsonEncode(movedScreeningIds),
              movedFollowupIdsJson: jsonEncode(movedFollowUpIds),
              movedAliasIdsJson: jsonEncode(movedAliasIds),
              reason: reason.trim(),
              mergedBy: Value(actorUserId),
              mergedAt: now,
            ),
          );

      await db.syncAndAuditDao.appendAudit(
        AuditRecordsCompanion.insert(
          id: uuid.v4(),
          actorUserId: Value(actorUserId),
          actorRole: Value(actorRole),
          deviceId: deviceId,
          source: 'MOBILE_APP',
          action: 'CHILD_MERGED',
          entityType: 'CHILD',
          entityId: targetChildId,
          previousValuesJson: Value(jsonEncode({
            'sourceChildId': sourceChildId,
            'oldPermanentChildId': source.permanentChildId,
          })),
          newValuesJson: Value(jsonEncode({
            'movedScreeningCount': movedScreeningIds.length,
            'movedAliasCount': movedAliasIds.length,
          })),
          reason: Value(reason.trim()),
          occurredAt: now,
        ),
      );

      return (await (db.select(db.childMergeHistory)
            ..where((h) => h.id.equals(mergeId)))
          .getSingle());
    });
  }

  Future<ScreeningRecord> _createScreeningFromImportRow({
    required ImportRow row,
    required Map<String, dynamic> cells,
    required String? monthBanner,
    required bool treatWeightAsKg,
    required String childId,
    required String awcId,
    String? actorUserId,
    String? actorRole,
  }) async {
    final anchor = _parseAnchorDate(monthBanner);
    final rawVisitDate = (cells['I'] ?? '').toString().trim();
    final parsedDayDate = rawVisitDate.isEmpty
        ? null
        : tryParseVisitDateWithBanner(
            rawVisitDate,
            bannerMonth: anchor.date.month,
          );
    final visitType = (anchor.date.month >= 4 && anchor.date.month <= 9)
        ? ScreeningCycleType.visit1
        : ScreeningCycleType.visit2;
    final cycle = await db.screeningDao.findCycle('2026-27', visitType.code);
    final cycleId = cycle?.id ?? 'cyc-2026-27-v2';
    final isMamSheet = row.sheetName.toUpperCase().contains('MAM');
    final wRaw = double.tryParse((cells['O'] ?? '').toString());
    final weightKg =
        wRaw == null ? null : (treatWeightAsKg ? wRaw : wRaw / 1000.0);

    return screeningRepo.addScreening(
      childId: childId,
      awcId: awcId,
      cycleId: cycleId,
      screeningYear: '2026-27',
      visitType: visitType,
      screeningDate: parsedDayDate ?? anchor.date,
      screeningDatePrecision: parsedDayDate != null ? 'DAY' : 'MONTH',
      screeningMonthLabel: parsedDayDate != null ? null : anchor.label,
      classification: isMamSheet
          ? NutritionalClassification.mam
          : NutritionalClassification.sam,
      sourceType: ScreeningSourceType.excelImport,
      heightCm: double.tryParse((cells['N'] ?? '').toString()),
      weightKg: weightKg,
      muacCm: double.tryParse((cells['Q'] ?? '').toString()),
      sdScoreRaw: cells['P']?.toString(),
      sourceImportRowId: row.id,
      actorUserId: actorUserId,
      actorRole: actorRole,
    );
  }

  ({DateTime date, String label}) _parseAnchorDate(String? banner) {
    final cleaned = normaliseNameForComparison(banner ?? '');
    final ym = RegExp(r'(20\d{2})').firstMatch(cleaned);
    final year = ym == null ? 2026 : int.parse(ym.group(1)!);
    var month = 10;
    const months = [
      ('apr', 4), ('may', 5), ('jun', 6), ('jul', 7), ('aug', 8), ('sep', 9),
      ('oct', 10), ('nov', 11), ('dec', 12), ('jan', 1), ('feb', 2), ('mar', 3),
    ];
    for (final (p, m) in months) {
      if (cleaned.contains(p)) {
        month = m;
        break;
      }
    }
    final d = DateTime.utc(year, month, 1);
    return (date: d, label: formatMonthYear(d));
  }
}

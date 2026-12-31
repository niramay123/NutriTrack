import 'dart:convert';

import '../../shared/domain/nutritrack_enums.dart';
import '../database/app_database.dart';

/// Persistent screening draft backed by SQLite `app_meta` so interrupted
/// field visits survive screen pops and app restarts without polluting counts.
class PersistentScreeningDraft {
  const PersistentScreeningDraft({
    required this.childId,
    required this.clientMutationId,
    required this.screeningDateIso,
    this.monthOnly = false,
    this.monthLabel,
    this.screeningYear = '2026-27',
    this.visitType = ScreeningCycleType.visit2,
    this.weightKg = '',
    this.heightCm = '',
    this.muacCm = '',
    this.sdScore = '',
    this.classification = NutritionalClassification.notAssessed,
    this.headCircumferenceCm = '',
    this.oedema = TriStateFlag.unknown,
    this.immunization = TriStateFlag.unknown,
    this.defectsCode = '',
    this.deficienciesCode = '',
    this.diseasesCode = '',
    this.delaysCode = '',
    this.otherObservations = '',
    this.treatmentGiven = TriStateFlag.unknown,
    this.treatmentDescription = '',
    this.isReferred = TriStateFlag.unknown,
    this.referredLocation = '',
    this.feedbackStatus = '',
    this.remarks = '',
  });

  final String childId;
  final String clientMutationId;
  final String screeningDateIso;
  final bool monthOnly;
  final String? monthLabel;
  final String screeningYear;
  final ScreeningCycleType visitType;
  final String weightKg;
  final String heightCm;
  final String muacCm;
  final String sdScore;
  final NutritionalClassification classification;
  final String headCircumferenceCm;
  final TriStateFlag oedema;
  final TriStateFlag immunization;
  final String defectsCode;
  final String deficienciesCode;
  final String diseasesCode;
  final String delaysCode;
  final String otherObservations;
  final TriStateFlag treatmentGiven;
  final String treatmentDescription;
  final TriStateFlag isReferred;
  final String referredLocation;
  final String feedbackStatus;
  final String remarks;

  Map<String, dynamic> toJson() => {
        'childId': childId,
        'clientMutationId': clientMutationId,
        'screeningDateIso': screeningDateIso,
        'monthOnly': monthOnly,
        'monthLabel': monthLabel,
        'screeningYear': screeningYear,
        'visitType': visitType.code,
        'weightKg': weightKg,
        'heightCm': heightCm,
        'muacCm': muacCm,
        'sdScore': sdScore,
        'classification': classification.code,
        'headCircumferenceCm': headCircumferenceCm,
        'oedema': oedema.code,
        'immunization': immunization.code,
        'defectsCode': defectsCode,
        'deficienciesCode': deficienciesCode,
        'diseasesCode': diseasesCode,
        'delaysCode': delaysCode,
        'otherObservations': otherObservations,
        'treatmentGiven': treatmentGiven.code,
        'treatmentDescription': treatmentDescription,
        'isReferred': isReferred.code,
        'referredLocation': referredLocation,
        'feedbackStatus': feedbackStatus,
        'remarks': remarks,
      };

  static PersistentScreeningDraft fromJson(Map<String, dynamic> map) {
    return PersistentScreeningDraft(
      childId: map['childId'] as String,
      clientMutationId: map['clientMutationId'] as String,
      screeningDateIso: map['screeningDateIso'] as String,
      monthOnly: (map['monthOnly'] as bool?) ?? false,
      monthLabel: map['monthLabel'] as String?,
      screeningYear: (map['screeningYear'] as String?) ?? '2026-27',
      visitType: ScreeningCycleType.values.firstWhere(
        (e) => e.code == map['visitType'],
        orElse: () => ScreeningCycleType.visit2,
      ),
      weightKg: (map['weightKg'] as String?) ?? '',
      heightCm: (map['heightCm'] as String?) ?? '',
      muacCm: (map['muacCm'] as String?) ?? '',
      sdScore: (map['sdScore'] as String?) ?? '',
      classification: NutritionalClassification.fromCode(
        (map['classification'] as String?) ?? 'NOT_ASSESSED',
      ),
      headCircumferenceCm: (map['headCircumferenceCm'] as String?) ?? '',
      oedema: TriStateFlag.fromCode((map['oedema'] as String?) ?? 'UNKNOWN'),
      immunization:
          TriStateFlag.fromCode((map['immunization'] as String?) ?? 'UNKNOWN'),
      defectsCode: (map['defectsCode'] as String?) ?? '',
      deficienciesCode: (map['deficienciesCode'] as String?) ?? '',
      diseasesCode: (map['diseasesCode'] as String?) ?? '',
      delaysCode: (map['delaysCode'] as String?) ?? '',
      otherObservations: (map['otherObservations'] as String?) ?? '',
      treatmentGiven:
          TriStateFlag.fromCode((map['treatmentGiven'] as String?) ?? 'UNKNOWN'),
      treatmentDescription: (map['treatmentDescription'] as String?) ?? '',
      isReferred:
          TriStateFlag.fromCode((map['isReferred'] as String?) ?? 'UNKNOWN'),
      referredLocation: (map['referredLocation'] as String?) ?? '',
      feedbackStatus: (map['feedbackStatus'] as String?) ?? '',
      remarks: (map['remarks'] as String?) ?? '',
    );
  }
}

class ScreeningDraftStore {
  ScreeningDraftStore(this.db);

  final AppDatabase db;

  String _key(String childId) => 'draft:screening:$childId';

  Future<void> save(PersistentScreeningDraft draft) async {
    await db.into(db.appMeta).insertOnConflictUpdate(
          AppMetaCompanion.insert(
            key: _key(draft.childId),
            value: jsonEncode(draft.toJson()),
            updatedAt: DateTime.now().toUtc(),
          ),
        );
  }

  Future<PersistentScreeningDraft?> load(String childId) async {
    final row = await (db.select(db.appMeta)
          ..where((m) => m.key.equals(_key(childId))))
        .getSingleOrNull();
    if (row == null) return null;
    try {
      return PersistentScreeningDraft.fromJson(
        jsonDecode(row.value) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clear(String childId) async {
    await (db.delete(db.appMeta)..where((m) => m.key.equals(_key(childId))))
        .go();
  }
}

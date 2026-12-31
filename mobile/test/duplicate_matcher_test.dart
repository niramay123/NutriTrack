import 'package:flutter_test/flutter_test.dart';
import 'package:nutritrack_mobile/core/utils/date_age_utils.dart';
import 'package:nutritrack_mobile/core/utils/duplicate_matcher.dart';
import 'package:nutritrack_mobile/shared/domain/nutritrack_enums.dart';

void main() {
  const matcher = DuplicateMatcher();

  group('DuplicateMatcher real-world safety & spelling tests', () {
    test('Lacky Patil vs Lucky Patil with same DOB & AWC -> HIGH (never auto-merged)',
        () {
      final res = matcher.evaluatePair(
        MatchSubject(
          name: 'Lacky Patil',
          dob: DateTime.utc(2022, 5, 10),
          genderCode: 'M',
          awcId: 'awc-1',
        ),
        ExistingMatchTarget(
          childId: 'c1',
          permanentChildId: 'NT-A-0001',
          displayName: 'Lucky Patil',
          subject: MatchSubject(
            name: 'Lucky Patil',
            dob: DateTime.utc(2022, 5, 10),
            genderCode: 'Male',
            awcId: 'awc-1',
          ),
        ),
      );
      expect(res, isNotNull);
      expect(res!.tier, DuplicateConfidenceTier.high);
      expect(res.hasContradiction, isFalse);
      expect(res.reasons, contains('Same date of birth'));
    });

    test('Same name with different DOB -> contradiction penalty, NOT HIGH', () {
      final res = matcher.evaluatePair(
        MatchSubject(
          name: 'Rahul Pawar',
          dob: DateTime.utc(2022, 1, 10),
          awcId: 'awc-1',
        ),
        ExistingMatchTarget(
          childId: 'c1',
          permanentChildId: 'NT-A-0001',
          displayName: 'Rahul Pavar',
          subject: MatchSubject(
            name: 'Rahul Pavar',
            dob: DateTime.utc(2023, 8, 22),
            awcId: 'awc-1',
          ),
        ),
      );
      expect(res, isNotNull);
      expect(res!.hasContradiction, isTrue);
      expect(res.tier, DuplicateConfidenceTier.low);
      expect(res.reasons, contains('Different date of birth (!)'));
    });

    test('Same name & DOB with different gender -> contradiction penalty, NOT HIGH',
        () {
      final res = matcher.evaluatePair(
        MatchSubject(
          name: 'Kiran Padvi',
          dob: DateTime.utc(2022, 3, 15),
          genderCode: 'M',
          awcId: 'awc-1',
        ),
        ExistingMatchTarget(
          childId: 'c1',
          permanentChildId: 'NT-A-0001',
          displayName: 'Kiran Padvi',
          subject: MatchSubject(
            name: 'Kiran Padvi',
            dob: DateTime.utc(2022, 3, 15),
            genderCode: 'F',
            awcId: 'awc-1',
          ),
        ),
      );
      expect(res, isNotNull);
      expect(res!.hasContradiction, isTrue);
      expect(res.tier, DuplicateConfidenceTier.low);
      expect(res.reasons, contains('Different gender (!)'));
    });

    test('Real workbook spelling variants match cleanly across AWC drift', () {
      final res = matcher.evaluatePair(
        MatchSubject(
          name: 'Aayush Govind More',
          dob: DateTime.utc(2022, 3, 23),
          genderCode: 'M',
          awcNameRaw: 'Sawarpada 2',
        ),
        ExistingMatchTarget(
          childId: 'c1',
          permanentChildId: 'NT-A-0001',
          displayName: 'Ayush Govind More',
          subject: MatchSubject(
            name: 'Ayush Govind More',
            dob: DateTime.utc(2022, 3, 23),
            genderCode: 'M',
            awcNameRaw: 'AWC SAVARPADA NO 2',
          ),
        ),
      );
      expect(res, isNotNull);
      expect(res!.tier, DuplicateConfidenceTier.high);
      expect(res.reasons, contains('Same Anganwadi Centre'));
    });

    test('Real workbook twin pair (Savita vs Ravita) surfaced for review, never auto-merged',
        () {
      final res = matcher.evaluatePair(
        MatchSubject(
          name: 'Savita Ashok Padvi',
          dob: DateTime.utc(2022, 1, 24),
          genderCode: 'F',
          awcNameRaw: 'Navagaon No.2',
        ),
        ExistingMatchTarget(
          childId: 'c-twin',
          permanentChildId: 'NT-A-0076',
          displayName: 'Ravita Ashok Padvi',
          subject: MatchSubject(
            name: 'Ravita Ashok Padvi',
            dob: DateTime.utc(2022, 1, 24),
            genderCode: 'F',
            awcNameRaw: 'Navagaon 2',
          ),
        ),
      );
      expect(res, isNotNull);
      expect(res!.reasons, contains('Same date of birth'));
      expect(res.reasons, contains('Same Anganwadi Centre'));
      // Note: reviewer explicitly decides DIFFERENT_CHILDREN for twins!
    });

    test('Missing DOB treated as UNKNOWN (zero match bonus), not HIGH without corroboration',
        () {
      final res = matcher.evaluatePair(
        const MatchSubject(name: 'Riya Shinde'),
        const ExistingMatchTarget(
          childId: 'c1',
          permanentChildId: 'NT-A-0001',
          displayName: 'Riya Sinde',
          subject: MatchSubject(name: 'Riya Sinde'),
        ),
      );
      expect(res, isNotNull);
      expect(res!.signalBreakdown['dob'], 'UNKNOWN');
      expect(res.tier, isNot(DuplicateConfidenceTier.high));
    });

    test('Reordered name tokens match via tokenSimilarity', () {
      final res = matcher.evaluatePair(
        MatchSubject(
          name: 'Patil Lucky',
          dob: DateTime.utc(2022, 5, 10),
          awcId: 'awc-1',
        ),
        ExistingMatchTarget(
          childId: 'c1',
          permanentChildId: 'NT-A-0001',
          displayName: 'Lucky Patil',
          subject: MatchSubject(
            name: 'Lucky Patil',
            dob: DateTime.utc(2022, 5, 10),
            awcId: 'awc-1',
          ),
        ),
      );
      expect(res, isNotNull);
      expect(res!.tokenSimilarity, 1.0);
      expect(res.reasons, contains('Reordered name tokens'));
    });

    test('2-day DOB drift (Dipika Dilip Vasave) flagged as CLOSE_DRIFT, not mismatch',
        () {
      final res = matcher.evaluatePair(
        MatchSubject(
          name: 'DIPIKA DILIP VASAVE',
          dob: DateTime.utc(2020, 11, 29),
          awcNameRaw: 'SITAPAVALI',
        ),
        ExistingMatchTarget(
          childId: 'c1',
          permanentChildId: 'NT-A-0039',
          displayName: 'Dipika Dilip Vasave',
          subject: MatchSubject(
            name: 'Dipika Dilip Vasave',
            dob: DateTime.utc(2020, 12, 1),
            awcNameRaw: 'Sitapavali',
          ),
        ),
      );
      expect(res, isNotNull);
      expect(res!.hasContradiction, isFalse);
      expect(res.signalBreakdown['dob'], 'CLOSE_DRIFT');
      expect(res.reasons, contains('DOB differs by 1–3 days'));
    });

    test('Unrelated children sharing surnames do NOT trigger Jaro-Winkler false positives',
        () {
      final falsePairs = [
        (
          MatchSubject(
            name: 'Kalpesh Kailas Thakare',
            dob: DateTime.utc(2024, 6, 9),
            genderCode: 'M',
            awcNameRaw: 'Sitapavali',
          ),
          ExistingMatchTarget(
            childId: 'c1',
            permanentChildId: 'NT-A-0001',
            displayName: 'Mogra Kantilal Pavar',
            subject: MatchSubject(
              name: 'Mogra Kantilal Pavar',
              dob: DateTime.utc(2021, 12, 7),
              genderCode: 'F',
              awcNameRaw: 'Alwan',
            ),
          ),
        ),
        (
          MatchSubject(
            name: 'Rajesh kiran Padvi',
            dob: DateTime.utc(2023, 3, 15),
            genderCode: 'M',
            awcNameRaw: 'Navagaon No.2',
          ),
          ExistingMatchTarget(
            childId: 'c2',
            permanentChildId: 'NT-A-0002',
            displayName: 'Ishvari Ramesh Naik',
            subject: MatchSubject(
              name: 'Ishvari Ramesh Naik',
              dob: DateTime.utc(2021, 8, 21),
              genderCode: 'F',
              awcNameRaw: 'Dhanpur 3',
            ),
          ),
        ),
        (
          MatchSubject(
            name: 'Sushant Sativan Padvi',
            dob: DateTime.utc(2022, 8, 30),
            genderCode: 'M',
            awcNameRaw: 'Navagaon No1',
          ),
          ExistingMatchTarget(
            childId: 'c3',
            permanentChildId: 'NT-A-0003',
            displayName: 'Sonakshi Shyamsing Padvi',
            subject: MatchSubject(
              name: 'Sonakshi Shyamsing Padvi',
              dob: DateTime.utc(2021, 9, 4),
              genderCode: 'F',
              awcNameRaw: 'Dhanpur 4',
            ),
          ),
        ),
        (
          MatchSubject(
            name: 'Suresh Ramesh Padvi',
            dob: DateTime.utc(2022, 4, 12),
            genderCode: 'M',
            awcNameRaw: 'Dhanpur 1',
          ),
          ExistingMatchTarget(
            childId: 'c4',
            permanentChildId: 'NT-A-0004',
            displayName: 'Mahesh Dinesh Padvi',
            subject: MatchSubject(
              name: 'Mahesh Dinesh Padvi',
              dob: DateTime.utc(2024, 1, 20),
              genderCode: 'M',
              awcNameRaw: 'Alwan',
            ),
          ),
        ),
      ];

      for (final (src, tgt) in falsePairs) {
        expect(
          matcher.evaluatePair(src, tgt),
          isNull,
          reason: '${src.name} vs ${tgt.displayName} must not be flagged',
        );
      }
      expect(tokenSimilarity('rajesh kiran padvi', 'ishvari ramesh naik'), 0.0);
    });
  });

  group('date_age_utils', () {
    test('calculates age & preserves month-only display label (ADR-012)', () {
      expect(
        formatAgeLabel(
          DateTime.utc(2023, 1, 12),
          asOf: DateTime.utc(2026, 11, 19),
        ),
        '3y 10m',
      );
      expect(
        formatDisplayDate(
          DateTime.utc(2026, 10, 1),
          monthOnlyLabel: 'Oct 2026',
        ),
        'Oct 2026',
      );
      expect(tryParseUserDate('20-10-2021'), DateTime.utc(2021, 10, 20));
      expect(tryParseUserDate('2021-10-20'), DateTime.utc(2021, 10, 20));
      expect(tryParseUserDate('32-01-2021'), isNull);
    });
  });
}

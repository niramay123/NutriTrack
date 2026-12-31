import 'package:flutter_test/flutter_test.dart';
import 'package:nutritrack_mobile/core/utils/child_id_generator.dart';
import 'package:nutritrack_mobile/core/utils/normaliser.dart';

void main() {
  group('normaliseNameForComparison', () {
    test('trims, lowercases, replaces punctuation, collapses repeated spaces', () {
      expect(
        normaliseNameForComparison('  Anukesh  Ganesh-Valvi. '),
        'anukesh ganesh valvi',
      );
      expect(
        normaliseNameForComparison('AADESH\u00A0SAKHARAM\u200BPAVAR'),
        'aadesh sakharam pavar',
      );
    });
  });

  group('normaliseLocationForComparison', () {
    test('aligns format-only AWC variants while preserving centre numbers', () {
      expect(normaliseLocationForComparison('AWC DHANPUR 3'), 'dhanpur 3');
      expect(normaliseLocationForComparison('Dhanpur 3'), 'dhanpur 3');
      expect(normaliseLocationForComparison('AWC AMLAD 4'), 'amlad 4');
      expect(normaliseLocationForComparison('Amlad No.4'), 'amlad 4');
      expect(normaliseLocationForComparison('NAVAGAON NO-2'), 'navagaon 2');
      expect(
        normaliseLocationForComparison('Dhanpur 1'),
        isNot(normaliseLocationForComparison('Dhanpur 2')),
      );
    });
  });

  group('normaliseContact & flags', () {
    test('normalises Indian mobile formats and spreadsheet flags', () {
      expect(normaliseContact('+91 98765-43210'), '9876543210');
      expect(normaliseContact('09876543210'), '9876543210');
      expect(normaliseGenderCode('female'), 'FEMALE');
      expect(normaliseGenderCode('M'), 'MALE');
      expect(normaliseGenderCode(null), 'UNKNOWN');
      expect(normaliseTriStateCode('y'), 'YES');
      expect(normaliseTriStateCode('N'), 'NO');
      expect(normaliseTriStateCode('2026-08-01'), 'UNKNOWN');
    });
  });

  group('ChildIdGenerator', () {
    test('generates device-prefixed offline IDs cleanly past 9999', () {
      expect(
        ChildIdGenerator.format(devicePrefix: 'a1-b2-99', sequence: 1),
        'NT-A1B2-0001',
      );
      expect(
        ChildIdGenerator.format(devicePrefix: 'ab', sequence: 10000),
        'NT-AB00-10000',
      );
      expect(
        () => ChildIdGenerator.format(devicePrefix: 'dev1', sequence: 0),
        throwsArgumentError,
      );
    });
  });
}

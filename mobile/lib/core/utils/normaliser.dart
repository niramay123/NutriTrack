/// Comparison-only normalisation helpers.
///
/// IMPORTANT: Never overwrite original imported spellings or display names
/// with these normalised values. Store raw text separately for provenance.
library;

final RegExp _invisibleChars = RegExp(r'[\uFEFF\u00AD\x00-\x1F\x7F]');
final RegExp _zeroWidthSpaces = RegExp(r'[\u200B-\u200D]+');
final RegExp _whitespaceLike = RegExp(r'[\u00A0\s]+');
final RegExp _separators = RegExp(r"""[.,\-_/\\'"`()\[\]{}:;]+""");
final RegExp _awcPrefix = RegExp(r'\b(?:awc|anganwadi|center|centre)\b');
final RegExp _letterDigitBoundary = RegExp(r'([a-z])(\d)');
final RegExp _digitLetterBoundary = RegExp(r'(\d)([a-z])');
final RegExp _noBeforeDigits = RegExp(r'\b(?:no|number|num|mno)\s*(\d+)\b');
final RegExp _nonDigits = RegExp(r'\D+');

/// Normalises a child/guardian/location name strictly for comparison & indexing.
///
/// Examples:
/// - `"  Anukesh  Ganesh-Valvi. "` -> `"anukesh ganesh valvi"`
/// - `"Rajesh  kiran Padvi"` -> `"rajesh kiran padvi"`
String normaliseNameForComparison(String raw) {
  final stripped = raw
      .replaceAll(_invisibleChars, '')
      .replaceAll(_zeroWidthSpaces, ' ')
      .replaceAll('’', "'")
      .replaceAll('‘', "'")
      .replaceAll('“', '"')
      .replaceAll('”', '"')
      .replaceAll('–', '-')
      .replaceAll('—', '-')
      .toLowerCase();
  final spaced = stripped.replaceAll(_separators, ' ');
  return spaced.replaceAll(_whitespaceLike, ' ').trim();
}

/// Normalises an Anganwadi Centre / location label for format-only dedupe
/// while strictly preserving centre numbers (e.g. `Dhanpur 1` != `Dhanpur 2`).
///
/// Examples:
/// - `"AWC DHANPUR 3"` -> `"dhanpur 3"`
/// - `"Navagaon No1"` -> `"navagaon 1"`
/// - `"Chinoda mNo.4"` -> `"chinoda 4"`
/// - `"Danora No2 \`"` -> `"danora 2"`
String normaliseLocationForComparison(String raw) {
  var value = normaliseNameForComparison(raw);
  value = value.replaceAllMapped(_letterDigitBoundary, (m) => '${m[1]} ${m[2]}');
  value = value.replaceAllMapped(_digitLetterBoundary, (m) => '${m[1]} ${m[2]}');
  value = value.replaceAll(_awcPrefix, ' ');
  value = value.replaceAllMapped(_noBeforeDigits, (m) => m.group(1)!);
  return value.replaceAll(_whitespaceLike, ' ').trim();
}

/// Normalises a phone number to digits (last 10 digits for +91/0-prefixed lines).
String normaliseContact(String raw) {
  final digits = raw.replaceAll(_nonDigits, '');
  if (digits.length > 10 &&
      (digits.startsWith('91') || digits.startsWith('0'))) {
    return digits.substring(digits.length - 10);
  }
  return digits;
}

/// Parses known gender strings from Excel imports without inventing values.
String normaliseGenderCode(String? raw) {
  if (raw == null) return 'UNKNOWN';
  final v = normaliseNameForComparison(raw);
  return switch (v) {
    'm' || 'male' || 'boy' => 'MALE',
    'f' || 'female' || 'girl' => 'FEMALE',
    'other' || 'o' => 'OTHER',
    _ => 'UNKNOWN',
  };
}

/// Parses common `Y`/`N` spreadsheet flags safely.
String normaliseTriStateCode(String? raw) {
  if (raw == null) return 'UNKNOWN';
  final v = normaliseNameForComparison(raw);
  return switch (v) {
    'y' || 'yes' || 'true' || '1' => 'YES',
    'n' || 'no' || 'false' || '0' => 'NO',
    _ => 'UNKNOWN',
  };
}

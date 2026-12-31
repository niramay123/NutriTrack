/// Offline-safe Permanent Child ID generator (ADR-003).
///
/// Format: `NT-<DEV4>-<SEQ4>` (e.g. `NT-A1B2-0001`).
/// Expands cleanly past 9999 without truncation (`NT-A1B2-10000`).
/// Central server may later assign a canonical sequence ID while retaining
/// this original offline ID as an `OLD_CHILD_ID` alias.
abstract final class ChildIdGenerator {
  static String sanitiseDevicePrefix(String deviceId) {
    final alphaNum = deviceId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    if (alphaNum.length >= 4) return alphaNum.substring(0, 4);
    return alphaNum.padRight(4, '0');
  }

  static String format({
    required String devicePrefix,
    required int sequence,
  }) {
    if (sequence < 1) {
      throw ArgumentError.value(sequence, 'sequence', 'Must be >= 1');
    }
    final prefix = sanitiseDevicePrefix(devicePrefix);
    final seqStr = sequence.toString().padLeft(4, '0');
    return 'NT-$prefix-$seqStr';
  }
}

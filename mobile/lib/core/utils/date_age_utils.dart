/// Date formatting and age-calculation helpers.
/// Respects ADR-012: month-only dates never display a fabricated day number.
library;

const List<String> _monthsShort = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String formatDisplayDate(DateTime? date, {String? monthOnlyLabel}) {
  if (monthOnlyLabel != null && monthOnlyLabel.trim().isNotEmpty) {
    return monthOnlyLabel.trim();
  }
  if (date == null) return 'Not recorded';
  return '${date.day} ${_monthsShort[date.month - 1]} ${date.year}';
}

String formatMonthYear(DateTime date) {
  return '${_monthsShort[date.month - 1]} ${date.year}';
}

/// Calculates completed years & months of age on [asOf] relative to [dob].
/// Returns `null` if [dob] is unknown or after [asOf].
({int years, int months})? calculateAge(DateTime? dob, DateTime asOf) {
  if (dob == null) return null;
  if (dob.isAfter(asOf)) return null;
  var years = asOf.year - dob.year;
  var months = asOf.month - dob.month;
  if (asOf.day < dob.day) {
    months -= 1;
  }
  if (months < 0) {
    years -= 1;
    months += 12;
  }
  return (years: years, months: months);
}

String formatAgeLabel(DateTime? dob, {DateTime? asOf}) {
  final age = calculateAge(dob, asOf ?? DateTime.now());
  if (age == null) return 'Age unknown';
  if (age.years == 0) return '${age.months}m';
  if (age.months == 0) return '${age.years}y';
  return '${age.years}y ${age.months}m';
}

/// Parses unambiguous user-entered DOB strings (`YYYY-MM-DD`, `DD-MM-YYYY`,
/// `DD/MM/YYYY`, or `DD MMM YYYY`). Returns `null` for empty/invalid input.
DateTime? tryParseUserDate(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;

  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(s);
  if (iso != null) {
    return _safeDate(
      int.parse(iso.group(1)!),
      int.parse(iso.group(2)!),
      int.parse(iso.group(3)!),
    );
  }

  final dmy = RegExp(r'^(\d{1,2})[/\-](\d{1,2})[/\-](\d{4})$').firstMatch(s);
  if (dmy != null) {
    return _safeDate(
      int.parse(dmy.group(3)!),
      int.parse(dmy.group(2)!),
      int.parse(dmy.group(1)!),
    );
  }

  final named = RegExp(r'^(\d{1,2})\s+([A-Za-z]{3,})\s+(\d{4})$').firstMatch(s);
  if (named != null) {
    final day = int.parse(named.group(1)!);
    final monthStr = named.group(2)!.substring(0, 3).toLowerCase();
    final idx = _monthsShort.indexWhere((m) => m.toLowerCase() == monthStr);
    final year = int.parse(named.group(3)!);
    if (idx >= 0) return _safeDate(year, idx + 1, day);
  }

  return null;
}

/// Parses a spreadsheet `Date of Visit` string using the section's
/// [bannerMonth] (1–12) to disambiguate `DD/MM` vs `MM/DD` swaps.
///
/// Examples under a `Dec.2026` banner (`bannerMonth: 12`):
/// - `"12/8/2026"` -> `2026-12-08`
/// - `"8/12/26"` -> `2026-12-08`
/// - `"06-0602026"` under `June.2026` -> `2026-06-06`
DateTime? tryParseVisitDateWithBanner(
  String raw, {
  int? bannerMonth,
}) {
  final s = raw.trim();
  if (s.isEmpty) return null;

  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(s);
  if (iso != null) {
    final dt = _safeDate(
      int.parse(iso.group(1)!),
      int.parse(iso.group(2)!),
      int.parse(iso.group(3)!),
    );
    return dt == null
        ? null
        : alignExcelDateToBanner(dt, bannerMonth: bannerMonth);
  }

  // Handle observed typo missing a dash/extra 0: e.g. `06-0602026` -> `06-06-2026`
  final typo = RegExp(r'^(\d{1,2})[/\-](\d{2})0(20\d{2})$').firstMatch(s);
  if (typo != null) {
    final a = int.parse(typo.group(1)!);
    final b = int.parse(typo.group(2)!);
    final yr = int.parse(typo.group(3)!);
    final pick = _pickMonthDay(a, b, bannerMonth);
    return _safeDate(yr, pick.month, pick.day);
  }

  final slash =
      RegExp(r'^(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2}|\d{4})$').firstMatch(s);
  if (slash != null) {
    final a = int.parse(slash.group(1)!);
    final b = int.parse(slash.group(2)!);
    final yRaw = int.parse(slash.group(3)!);
    final year = yRaw < 100 ? (2000 + yRaw) : yRaw;
    final pick = _pickMonthDay(a, b, bannerMonth);
    return _safeDate(year, pick.month, pick.day);
  }

  return tryParseUserDate(s);
}

({int month, int day}) _pickMonthDay(int a, int b, int? bannerMonth) {
  if (bannerMonth != null && a <= 12 && b <= 12) {
    if (a == bannerMonth && b != bannerMonth) return (month: a, day: b);
    if (b == bannerMonth && a != bannerMonth) return (month: b, day: a);
  }
  if (a > 12 && b <= 12) return (month: b, day: a);
  if (b > 12 && a <= 12) return (month: a, day: b);
  return (month: b, day: a); // Default Indian DMY ordering
}

/// If an Excel serial date was imported under the wrong locale (`MM/DD` vs
/// `DD/MM`) so its `.day` matches the section banner month while `.month`
/// differs, swap day and month cleanly (e.g. `Dec.2026` + `2026-08-12` -> `2026-12-08`).
DateTime alignExcelDateToBanner(DateTime date, {int? bannerMonth}) {
  if (bannerMonth != null &&
      date.month != bannerMonth &&
      date.day == bannerMonth &&
      date.day <= 12 &&
      date.month <= 31) {
    final swapped = _safeDate(date.year, date.day, date.month);
    if (swapped != null) return swapped;
  }
  return date;
}

DateTime? _safeDate(int year, int month, int day) {
  if (year < 1990 || year > 2100 || month < 1 || month > 12 || day < 1 || day > 31) {
    return null;
  }
  final d = DateTime.utc(year, month, day);
  if (d.year != year || d.month != month || d.day != day) return null;
  return d;
}

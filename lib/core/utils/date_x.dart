/// Civil-date helpers: produce/parse ISO `yyyy-MM-dd` strings used by the DB
/// layer (`ReadingEntries.date` TEXT). Storing the civil date as text makes
/// "today" timezone- and DST-proof (resolved decision #8).
///
/// Pure Dart, no Flutter/Drift/intl dependency — string formatting is trivial
/// and avoids pulling `intl` into the framework-free core.
library;

/// Formats the civil (year/month/day) part of [date] as ISO `yyyy-MM-dd`,
/// ignoring any time-of-day component.
String civilDate(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Parses an ISO `yyyy-MM-dd` string to a local [DateTime] at midnight.
///
/// Throws [FormatException] if [iso] is not a valid `yyyy-MM-dd` date.
DateTime parseCivilDate(String iso) {
  final parts = iso.split('-');
  if (parts.length != 3) {
    throw FormatException('Expected yyyy-MM-dd', iso);
  }
  final year = int.parse(parts[0]);
  final month = int.parse(parts[1]);
  final day = int.parse(parts[2]);
  return DateTime(year, month, day);
}

/// Ergonomic access to [civilDate] on any [DateTime].
extension DateOnly on DateTime {
  /// This date's civil part as ISO `yyyy-MM-dd`.
  String get civilDate => formatCivilDate(this);
}

/// Top-level alias of [civilDate] used by the [DateOnly] extension getter,
/// which cannot call the same-named top-level function due to shadowing.
String formatCivilDate(DateTime date) => civilDate(date);

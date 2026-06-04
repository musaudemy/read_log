/// Shared canonical `HH:mm` (24-hour, zero-padded) time-of-day helpers.
///
/// One source of truth for the reminder time format, reused by the reminder
/// form (SP-H4) **and** the backup reader's `reminderTime` parse (SP-H5, Eng
/// Q-3). The canonical form is **exactly** two zero-padded digits, a colon, and
/// two zero-padded digits — e.g. `"07:05"`, `"20:30"`, `"00:00"`, `"23:59"`.
/// `"7:5"`, `"7:05"`, `"24:00"`, `"8am"`, `""` and `"20-30"` are all invalid
/// (TC-REM-VAL-001..005).
library;

/// Matches a canonical zero-padded 24-hour `HH:mm`:
///  * hours `00`–`23` (`[01]\d` or `2[0-3]`),
///  * a literal `:`,
///  * minutes `00`–`59` (`[0-5]\d`).
///
/// Anchored start-to-end so partial/trailing junk (e.g. `"20:30x"`) is rejected.
final RegExp _hhmm = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

/// Whether [value] is a valid canonical `HH:mm` (see [_hhmm]).
///
/// `null`-safe: a `null` (or any non-canonical string) is **not** valid. Used by
/// the reminder time field's inline validation and as the predicate behind
/// [parseHhmm].
bool isValidHhmm(String? value) => value != null && _hhmm.hasMatch(value);

/// A parsed wall-clock time-of-day (hour `0–23`, minute `0–59`).
///
/// Deliberately framework-free (not Flutter's `TimeOfDay`) so it can be used in
/// pure-Dart layers — the backup reader and the scheduler's next-fire math.
class HhmmTime {
  const HhmmTime(this.hour, this.minute);

  final int hour;
  final int minute;

  /// The canonical zero-padded `HH:mm` rendering (round-trips with [parseHhmm]).
  String get formatted =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is HhmmTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() => 'HhmmTime($formatted)';
}

/// Parses a canonical `HH:mm` string into an [HhmmTime].
///
/// Throws a [FormatException] on any non-canonical value (the strict-reader
/// contract the backup parser relies on — TC-HBAK-006b / TC-REM-VAL-005). Use
/// [isValidHhmm] for a non-throwing check (e.g. inline form validation).
HhmmTime parseHhmm(String value) {
  if (!isValidHhmm(value)) {
    throw FormatException(
      'Invalid HH:mm time (expected zero-padded 24h)',
      value,
    );
  }
  final parts = value.split(':');
  return HhmmTime(int.parse(parts[0]), int.parse(parts[1]));
}

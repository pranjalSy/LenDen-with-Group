import 'package:intl/intl.dart';

/// Dates in LenDen are calendar days in the phone's local time, stored as
/// 'YYYY-MM-DD' text so they sort and compare as plain strings.
abstract final class LdDates {
  /// Midnight of [d]'s day.
  static DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// The first day of [d]'s month.
  static DateTime month(DateTime d) => DateTime(d.year, d.month);

  /// 'YYYY-MM-DD' for the database.
  static String toDb(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime fromDb(String s) {
    final p = s.split('-');
    return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }

  /// First and last day of [month] as database strings, both inclusive.
  static (String from, String to) monthRange(DateTime month) {
    final first = DateTime(month.year, month.month);
    final last = DateTime(month.year, month.month + 1, 0);
    return (toDb(first), toDb(last));
  }

  static bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// "Today", "Yesterday", or "9 Dec" (with the year when it isn't this year).
  static String dayLabel(DateTime d, DateTime now) {
    if (sameDay(d, now)) return 'Today';
    if (sameDay(d, now.subtract(const Duration(days: 1)))) return 'Yesterday';
    return d.year == now.year ? DateFormat('d MMM').format(d) : DateFormat('d MMM y').format(d);
  }

  /// Weekday letters for a calendar's top row.
  static List<String> weekLetters({required bool mondayFirst}) =>
      mondayFirst ? const <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'] : const <String>['S', 'M', 'T', 'W', 'T', 'F', 'S'];

  /// Empty cells before day 1 of [month] in a calendar grid.
  static int leadBlanks(DateTime month, {required bool mondayFirst}) {
    final wd = DateTime(month.year, month.month).weekday; // 1 = Monday … 7 = Sunday
    return mondayFirst ? wd - 1 : wd % 7;
  }

  /// "15 Dec 2026".
  static String full(DateTime d) => DateFormat('d MMM y').format(d);
}

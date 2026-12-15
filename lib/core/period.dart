import 'package:intl/intl.dart';

import 'dates.dart';

/// What a list shows (PRD "Month-wise activity aur calendar"): whole months
/// (one month, Last 3 months, This year) or a custom range of days.
class Period {
  /// [count] whole months starting at [start]'s month.
  Period.months(DateTime start, [this.count = 1])
      : from = DateTime(start.year, start.month),
        to = DateTime(start.year, start.month + count, 0),
        isMonths = true;

  Period.month(DateTime month) : this.months(month);

  /// Days [a] to [b], in either order, both included.
  Period.days(DateTime a, DateTime b)
      : from = LdDates.day(a.isBefore(b) ? a : b),
        to = LdDates.day(a.isBefore(b) ? b : a),
        isMonths = false,
        count = 0;

  final DateTime from;
  final DateTime to;
  final bool isMonths;

  /// Number of months for a months period; 0 for days.
  final int count;

  int get days => to.difference(from).inDays + 1;

  bool isCurrentMonth(DateTime now) => isMonths && count == 1 && from.year == now.year && from.month == now.month;

  /// The next or previous period of the same size.
  Period shift(int by) => isMonths
      ? Period.months(DateTime(from.year, from.month + by * count), count)
      : Period.days(from.add(Duration(days: by * days)), to.add(Duration(days: by * days)));

  /// Next is off once the next period would start after today.
  bool canNext(DateTime now) => !shift(1).from.isAfter(LdDates.day(now));

  /// The pill: "December 2026", "Oct – Dec 2026", "2026", "5 Dec – 14 Dec".
  String label() {
    if (isMonths) {
      if (count == 1) return DateFormat('MMMM y').format(from);
      if (count == 12 && from.month == 1) return '${from.year}';
      final sameYear = from.year == to.year;
      return '${DateFormat(sameYear ? 'MMM' : 'MMM y').format(from)} – ${DateFormat('MMM y').format(to)}';
    }
    if (days == 1) return DateFormat('d MMM y').format(from);
    final sameYear = from.year == to.year;
    return '${DateFormat(sameYear ? 'd MMM' : 'd MMM y').format(from)} – ${DateFormat('d MMM y').format(to)}';
  }

  /// The summary line's first words: "This month", "November", "This period".
  String summaryLabel(DateTime now) {
    if (isCurrentMonth(now)) return 'This month';
    if (isMonths && count == 1) return DateFormat('MMMM').format(from);
    return 'This period';
  }

  /// For empty states: "in December", "from 5 Dec to 14 Dec".
  String inWords() {
    if (isMonths && count == 1) return 'in ${DateFormat('MMMM').format(from)}';
    if (isMonths && count == 12 && from.month == 1) return 'in ${from.year}';
    if (!isMonths && days == 1) return 'on ${DateFormat('d MMM').format(from)}';
    return 'from ${DateFormat('d MMM').format(from)} to ${DateFormat('d MMM').format(to)}';
  }

  @override
  bool operator ==(Object other) =>
      other is Period && other.from == from && other.to == to && other.isMonths == isMonths;

  @override
  int get hashCode => Object.hash(from, to, isMonths);
}

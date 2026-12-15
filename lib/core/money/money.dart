/// An amount of money in paise (1/100 of the currency unit).
///
/// Money is never a double in LenDen. All maths is on whole paise; only the
/// split engine multiplies or divides, with integer division.
final class Money implements Comparable<Money> {
  const Money(this.paise);

  /// Whole currency units, e.g. `Money.units(200)` is ₹200.
  const Money.units(int units) : paise = units * 100;

  final int paise;

  static const Money zero = Money(0);

  /// The largest single entry: ₹10,00,00,000 (10 crore).
  static const Money maxEntry = Money(10000000000);

  bool get isZero => paise == 0;
  bool get isNegative => paise < 0;
  bool get isPositive => paise > 0;

  /// Whole units part, always non-negative.
  int get unitsPart => paise.abs() ~/ 100;

  /// Paise part, 0..99, always non-negative.
  int get paisePart => paise.abs() % 100;

  Money abs() => isNegative ? Money(-paise) : this;

  Money operator +(Money other) => Money(paise + other.paise);
  Money operator -(Money other) => Money(paise - other.paise);
  Money operator -() => Money(-paise);

  bool operator <(Money other) => paise < other.paise;
  bool operator <=(Money other) => paise <= other.paise;
  bool operator >(Money other) => paise > other.paise;
  bool operator >=(Money other) => paise >= other.paise;

  @override
  int compareTo(Money other) => paise.compareTo(other.paise);

  @override
  bool operator ==(Object other) => other is Money && other.paise == paise;

  @override
  int get hashCode => paise.hashCode;

  @override
  String toString() => 'Money($paise)';

  /// Parses what the user typed into paise, without ever using a double.
  ///
  /// Commas and spaces are ignored; at most two decimals. "200.5" → 20050.
  static MoneyParse parse(String input) {
    final s = input.replaceAll(',', '').replaceAll(' ', '').trim();
    if (s.isEmpty) return const MoneyParse.error(MoneyParseError.empty);
    final m = RegExp(r'^(\d*)(?:\.(\d*))?$').firstMatch(s);
    if (m == null) return const MoneyParse.error(MoneyParseError.invalid);
    final whole = m.group(1)!;
    final frac = m.group(2) ?? '';
    if (whole.isEmpty && frac.isEmpty) {
      return const MoneyParse.error(MoneyParseError.invalid);
    }
    if (frac.length > 2) {
      return const MoneyParse.error(MoneyParseError.tooManyDecimals);
    }
    // Longer than 10 crore can't be valid anyway; avoids int overflow on huge input.
    final trimmed = whole.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (trimmed.length > 12) {
      return const MoneyParse.error(MoneyParseError.tooLarge);
    }
    final units = trimmed.isEmpty ? 0 : int.parse(trimmed);
    final paise = frac.isEmpty ? 0 : int.parse(frac.padRight(2, '0'));
    return MoneyParse.ok(Money(units * 100 + paise));
  }

  /// Parses an entry amount and checks its range: 1 paisa to 10 crore.
  static MoneyParse parseEntry(String input) {
    final r = parse(input);
    final v = r.value;
    if (v == null) return r;
    if (v.paise < 1) return const MoneyParse.error(MoneyParseError.tooSmall);
    if (v > maxEntry) return const MoneyParse.error(MoneyParseError.tooLarge);
    return r;
  }
}

enum MoneyParseError { empty, invalid, tooManyDecimals, tooSmall, tooLarge }

/// The result of [Money.parse]: either a value or an error.
final class MoneyParse {
  const MoneyParse.ok(Money this.value) : error = null;
  const MoneyParse.error(MoneyParseError this.error) : value = null;

  final Money? value;
  final MoneyParseError? error;

  bool get isOk => value != null;
}

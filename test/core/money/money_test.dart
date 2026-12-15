import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/money/money.dart';
import 'package:lenden/core/money/money_format.dart';

void main() {
  group('Money maths', () {
    test('adds, subtracts and negates in paise', () {
      expect(const Money(20050) + const Money(50), const Money(20100));
      expect(const Money(100) - const Money(250), const Money(-150));
      expect(-const Money(300), const Money(-300));
    });

    test('compares and reports sign', () {
      expect(const Money(1) > Money.zero, isTrue);
      expect(const Money(-1).isNegative, isTrue);
      expect(Money.zero.isZero, isTrue);
      expect(const Money(-12345).abs(), const Money(12345));
      expect(const Money(-12345).unitsPart, 123);
      expect(const Money(-12345).paisePart, 45);
    });

    test('units constructor', () {
      expect(const Money.units(200), const Money(20000));
    });
  });

  group('Money.parse', () {
    Money? v(String s) => Money.parse(s).value;
    MoneyParseError? e(String s) => Money.parse(s).error;

    test('reads whole and decimal amounts without doubles', () {
      expect(v('200'), const Money(20000));
      expect(v('200.5'), const Money(20050));
      expect(v('200.05'), const Money(20005));
      expect(v('.5'), const Money(50));
      expect(v('7.'), const Money(700));
      expect(v('0.01'), const Money(1));
    });

    test('ignores commas and spaces', () {
      expect(v('1,00,000'), const Money(10000000));
      expect(v(' 2 500 '), const Money(250000));
    });

    test('rejects bad input', () {
      expect(e(''), MoneyParseError.empty);
      expect(e('   '), MoneyParseError.empty);
      expect(e('abc'), MoneyParseError.invalid);
      expect(e('1.2.3'), MoneyParseError.invalid);
      expect(e('-5'), MoneyParseError.invalid);
      expect(e('.'), MoneyParseError.invalid);
      expect(e('1.234'), MoneyParseError.tooManyDecimals);
      expect(e('9999999999999'), MoneyParseError.tooLarge);
    });
  });

  group('Money.parseEntry range', () {
    test('1 paisa to 10 crore', () {
      expect(Money.parseEntry('0.01').value, const Money(1));
      expect(Money.parseEntry('100000000').value, Money.maxEntry);
      expect(Money.parseEntry('0').error, MoneyParseError.tooSmall);
      expect(Money.parseEntry('100000000.01').error, MoneyParseError.tooLarge);
    });
  });

  group('MoneyFormatter', () {
    final indian = MoneyFormatter();
    final intl = MoneyFormatter(style: NumberStyle.international);

    test('Indian grouping', () {
      expect(indian.format(const Money.units(100000)), '₹1,00,000');
      expect(indian.format(const Money.units(12345678)), '₹1,23,45,678');
      expect(indian.format(const Money.units(999)), '₹999');
    });

    test('International grouping', () {
      expect(intl.format(const Money.units(100000)), '₹100,000');
      expect(intl.format(const Money.units(12345678)), '₹12,345,678');
    });

    test('decimals only when paise are not zero', () {
      expect(indian.format(const Money(20000)), '₹200');
      expect(indian.format(const Money(33334)), '₹333.34');
      expect(indian.format(const Money(33305)), '₹333.05');
      expect(indian.format(const Money(5)), '₹0.05');
    });

    test('never prints a sign', () {
      expect(indian.format(const Money(-35000)), '₹350');
    });

    test('other currencies change only the symbol', () {
      final usd = MoneyFormatter(style: NumberStyle.international, currencyCode: 'USD');
      expect(usd.format(const Money(123456)), r'$1,234.56');
    });

    test('max entry formats exactly', () {
      expect(indian.format(Money.maxEntry), '₹10,00,00,000');
    });
  });
}

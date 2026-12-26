import 'package:flutter_test/flutter_test.dart';
import 'package:matbakhi/format.dart';

void main() {
  test('parses Arabic and Latin digits', () {
    expect(parseNumber('١٢٫٥'), 12.5);
    expect(parseNumber(' 1,250.75 '), 1250.75);
    expect(parseNumber('abc'), isNull);
    expect(parseNumber(''), isNull);
  });

  test('formats money and quantities', () {
    expect(money(1234567.5), '1,234,567.50');
    expect(money(-0.001), '0.00');
    expect(quantity(2.5000001), '2.5');
    expect(quantity(10), '10');
    expect(plain(100), '100');
    expect(plain(0.75), '0.75');
    expect(plain(0), '0');
  });

  test('month boundaries', () {
    expect(isoDate(monthEnd(DateTime(2026, 2, 10))), '2026-02-28');
    expect(isoDate(monthEnd(DateTime(2026, 12, 5))), '2026-12-31');
  });
}

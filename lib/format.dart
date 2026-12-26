String _group(String digits) {
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

String _format(num value, int decimals, bool trim) {
  final rounded = double.parse(value.toStringAsFixed(decimals));
  final text = rounded.abs().toStringAsFixed(decimals);
  final parts = text.split('.');
  var fraction = parts.length > 1 ? parts[1] : '';
  if (trim) fraction = fraction.replaceFirst(RegExp(r'0+$'), '');
  final sign = rounded < 0 ? '\u200E-' : '';
  return '$sign${_group(parts[0])}${fraction.isEmpty ? '' : '.$fraction'}';
}

String money(num value) => _format(value, 2, false);

String quantity(num value) => _format(value, 3, true);

String plain(num value) {
  final text = value.toStringAsFixed(4);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

double? parseNumber(String input) {
  final out = StringBuffer();
  for (final unit in input.trim().runes) {
    if (unit >= 0x0660 && unit <= 0x0669) {
      out.write(unit - 0x0660);
    } else if (unit >= 0x06F0 && unit <= 0x06F9) {
      out.write(unit - 0x06F0);
    } else if (unit == 0x066B) {
      out.write('.');
    } else if (unit == 0x066C || unit == 0x2C) {
      continue;
    } else {
      out.writeCharCode(unit);
    }
  }
  final value = double.tryParse(out.toString());
  return value == null || !value.isFinite ? null : value;
}

const _months = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

String monthName(int month) => _months[month - 1];

String monthLabel(DateTime d) => '${_months[d.month - 1]} ${d.year}';

String dateLabel(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

String percent(num value) => '${_format(value * 100, 0, false)}%';

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

DateTime monthStart(DateTime d) => DateTime(d.year, d.month);

DateTime monthEnd(DateTime d) => DateTime(d.year, d.month + 1, 0);

// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:flutter_test/flutter_test.dart';
import 'package:office_view/src/grid/excel_format.dart';

void main() {
  test('General shows up to eleven significant digits', () {
    expect(general(42), '42');
    expect(general(0.1 + 0.2), '0.3');
    expect(general(1234.5678), '1234.5678');
    expect(general(-2.5), '-2.5');
    expect(general(123456789012), '1.23457E+11');
  });

  test('numbers follow their pattern', () {
    expect(formatValue(1234.5, '#,##0.00'), '1,234.50');
    expect(formatValue(0.256, '0.0%'), '25.6%');
    expect(formatValue(-1234, '#,##0;(#,##0)'), '(1,234)');
    expect(formatValue(-1234, '#,##0'), '-1,234');
    expect(formatValue(0, '0.00;-0.00;"zero"'), 'zero');
    expect(formatValue(12345, '0.00E+00'), '1.23E+04');
    expect(formatValue(1500000, r'#,##0.0,,"M"'), '1.5M');
    expect(formatValue(3.5, r'[$€-407] #,##0.00'), '€ 3.50');
    expect(formatValue(7, '000'), '007');
    expect(formatValue(0.5, '#.00'), '.50');
    expect(formatValue(42, '[Red]0'), '42');
    expect(formatValue(125000, r'#,##0.00\ [$€-407]'), '125,000.00 €');
    expect(formatValue(123456789, r'000\-00\-0000'), '123-45-6789');
    expect(formatValue(1.25, '# ?/16'), '1 4/16');
    expect(formatValue(0.75, '# ?/?'), '3/4');
    expect(formatValue(3.333, '# ??/??'), '3 1/3');
    expect(formatValue(2, '# ?/?'), '2');
  });

  test('a section may colour its value', () {
    expect(formatColor(-5, '0;[Red]-0'), 0xFFFF0000);
    expect(formatColor(5, '0;[Red]-0'), isNull);
    expect(formatColor(5, '[Blue]0'), 0xFF0000FF);
  });

  test('dates and times count from the workbook epoch', () {
    expect(formatValue(45658, 'yyyy-mm-dd'), '2025-01-01');
    expect(formatValue(45658, 'd mmmm yyyy'), '1 January 2025');
    expect(formatValue(45658.75, 'dddd h:mm AM/PM'), 'Wednesday 6:00 PM');
    expect(formatValue(45658.5, 'hh:mm:ss'), '12:00:00');
    expect(formatValue(1.25, '[h]:mm'), '30:00');
    expect(formatValue(59, 'yyyy-mm-dd'), '1900-02-28');
    expect(formatValue(61, 'yyyy-mm-dd'), '1900-03-01');
    expect(formatValue(0, 'yyyy-mm-dd', date1904: true), '1904-01-01');
    expect(formatValue(45658, builtInFormats[14]!), '1/1/2025');
    expect(isDateFormat('#,##0.00'), isFalse);
    expect(isDateFormat('[\$-409]mmm d, yyyy'), isTrue);
  });
}

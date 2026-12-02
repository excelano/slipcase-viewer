// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:office_view/office_view.dart';

Workbook read(String name) => OoxmlPackage.read(File('test/corpus/$name').readAsBytesSync()).readSheets();

void main() {
  test('cells show their values through the workbook number formats', () {
    final sheet = read('formats.xlsx').sheets.single;
    final values = {
      for (final row in sheet.rows)
        if (row.length > 1 && row[0] != null) row[0]!.plainText: row[1]?.plainText,
    };
    expect(values['Grouped'], '1,234,567.89');
    expect(values['Percent, two places'], '12.34%');
    expect(values['ISO date'], '2026-03-09');
    expect(values['AM/PM'], '2:05 PM');
    expect(values['Fraction'], '2 1/2');
    expect(values['Boolean'], 'TRUE');
  });

  test('a negative section in red colours the text', () {
    final sheet = read('formats.xlsx').sheets.single;
    final row = sheet.rows.firstWhere((r) => r.isNotEmpty && r[0]?.plainText == 'Dollars negative');
    final run = row[1]!.paragraphs.single.single as TextRun;
    expect(run.text, r'-$1,234.50');
    expect(run.format.color, 0xFFFF0000);
  });

  test('column widths, fonts and fills come from the sheet and its styles', () {
    final sheet = read('sample-log.xlsx').sheets.first;
    expect(sheet.columnWidths[1], greaterThan(sheet.columnWidths[0] * 1.8));
    final header = sheet.rows.firstWhere((r) => r.isNotEmpty && r[0]?.plainText == 'Site');
    expect(header[0]!.style.text.bold, isTrue);
    expect(read('sample-log.xlsx').sheets.map((s) => s.name), ['Readings', 'Conductivity trend']);
    expect(sheet.rowHeights[0], greaterThan(sheet.rowHeights[1]));
    expect(sheet.rowHeights[1], 20);
  });

  test('a merge spans the visible columns it covers and a hidden column is left out', () {
    final sheet = read('export.xlsx').sheets.first;
    expect(sheet.columnNumbers.take(4), [0, 1, 3, 4]);
    final row = sheet.rows.firstWhere((r) => r.isNotEmpty && r[0]?.plainText.startsWith('A merged cell') == true);
    expect(row[0]!.columnSpan, 2);
    expect(row[1], isNull);
  });

  test('a German workbook keeps its euro formats', () {
    final sheet = read('03-haushalt.xlsx').sheets.single;
    expect(sheet.rows[1][1]!.plainText, '125,000.00 €');
    expect(sheet.rows[1][1]!.kind, CellKind.number);
  });
}

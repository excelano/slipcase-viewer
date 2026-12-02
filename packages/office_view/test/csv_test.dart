// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:flutter_test/flutter_test.dart';
import 'package:office_view/office_view.dart';

String text(Sheet sheet, int row, int column) => sheet.cell(row, column)?.plainText ?? '';

void main() {
  test('quoted fields keep their separators, quotes and line breaks', () {
    final sheet = readCsv('a,b,c\n"x, y","say ""hi""","two\nlines"\r\n1,,3');
    expect(sheet.rows, hasLength(3));
    expect(text(sheet, 1, 0), 'x, y');
    expect(text(sheet, 1, 1), 'say "hi"');
    expect(text(sheet, 1, 2), 'two\nlines');
    expect(sheet.cell(2, 1), isNull);
  });

  test('the separator is the one the first line uses most', () {
    final sheet = readCsv('﻿name;city;amount\n"Smith, J";Köln;12,50\n');
    expect(sheet.columnWidths, hasLength(3));
    expect(text(sheet, 0, 0), 'name');
    expect(text(sheet, 1, 0), 'Smith, J');
    expect(sheet.cell(1, 2)!.kind, CellKind.number);
    expect(readCsv('a\tb\n1\t2').columnWidths, hasLength(2));
  });

  test('numbers are told from text', () {
    final sheet = readCsv('1234.5,1.234.567,15%,-3e4,12a,2026-01-01');
    expect([for (var c = 0; c < 6; c++) sheet.cell(0, c)!.kind], [
      CellKind.number, CellKind.number, CellKind.number, CellKind.number, CellKind.text, CellKind.text,
    ]);
  });
}

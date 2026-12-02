// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:office_view/office_view.dart';

import 'zip_builder.dart';

Uint8List file(String path) => File(path).readAsBytesSync();

Workbook read(String name) => OdfPackage.read(file('test/corpus/$name')).readSheets();

Workbook readEdited(String name, String Function(String content) edit) => OdfPackage.read(
  buildZip([
    for (final m in membersOf(file('test/corpus/$name')))
      m.name == 'content.xml' ? Member.text(m.name, edit(String.fromCharCodes(m.data))) : m,
  ]),
).readSheets();

String text(Sheet sheet, int row, int column) => sheet.cell(row, column)?.plainText ?? '';

void main() {
  test('hidden sheets are left out, and an empty sheet reads as empty', () {
    final book = read('export.ods');
    expect(book.sheets.map((s) => s.name), ['Orders', 'Summary', 'Empty']);
    expect(book.sheets.last.isEmpty, isTrue);
  });

  test('hidden columns and rows drop out but keep their numbers, and a merge over them shrinks', () {
    final orders = read('export.ods').sheets.first;
    expect(orders.columnNumbers.take(4), [0, 1, 3, 4]);
    expect(orders.rowNumbers.take(7), [0, 1, 2, 3, 4, 6, 7]);
    final merged = orders.cell(3, 0)!;
    expect(merged.plainText, 'A merged cell over three columns');
    expect(merged.columnSpan, 2);
  });

  test('cells show the text the file saved for them, formatted as it was', () {
    final sheet = read('formats.ods').sheets.single;
    expect(text(sheet, 1, 1), '1,234,567.89');
    expect(text(sheet, 10, 1), 'Thursday, November 5, 2026');
    expect(sheet.cell(1, 1)!.kind, CellKind.number);
    expect(sheet.cell(1, 0)!.kind, CellKind.text);
  });

  test('a value with no saved text is shown from the value itself', () {
    final book = readEdited('sample.ods', (c) => c.replaceFirst('<text:p>15%</text:p>', ''));
    expect(text(book.sheets[1], 1, 0), '15%');
  });

  test('trailing empty rows are dropped, gaps inside the sheet are kept, and repeated rows repeat', () {
    final gaps = read('gaps.ods').sheets.single;
    expect(gaps.rows, hasLength(500));
    expect(text(gaps, 499, 0), 'Far below');
    expect(read('sample.ods').sheets.first.rows, hasLength(505));
  });

  test('rows past the limit are cut off and the sheet says so', () {
    final book = readEdited(
      'sample.ods',
      (c) => c.replaceFirst('table:number-rows-repeated="500"', 'table:number-rows-repeated="2000000"'),
    );
    final sheet = book.sheets.first;
    expect(sheet.truncated, isTrue);
    expect(sheet.rows.length, lessThanOrEqualTo(100000));
  });

  test('frozen panes and the active sheet come from the view settings', () {
    final book = OdfPackage.read(file('test/fixtures/frozen.ods')).readSheets();
    expect(book.sheets.map((s) => s.name), ['Readings', 'Summary']);
    final sheet = book.sheets[book.active];
    expect(sheet.name, 'Readings');
    expect((sheet.frozenRows, sheet.frozenColumns), (2, 1));
  });

  test('a merge across the frozen column is split there, the text staying in the frozen part', () {
    final sheet = OdfPackage.read(file('test/fixtures/frozen.ods')).readSheets().sheets.first;
    final last = sheet.rows.length - 1;
    final frozen = sheet.cell(last, 0)!;
    expect(frozen.plainText, 'Total over all sections, north and east');
    expect(frozen.columnSpan, 1);
    final rest = sheet.cell(last, 1)!;
    expect(rest.isEmpty, isTrue);
    expect(rest.columnSpan, 3);
    expect(rest.style.background, frozen.style.background);
  });

  test('column letters run past Z', () {
    expect([0, 25, 26, 51, 701, 702].map(columnLabel), ['A', 'Z', 'AA', 'AZ', 'ZZ', 'AAA']);
  });
}

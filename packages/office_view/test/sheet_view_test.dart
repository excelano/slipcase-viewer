// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:office_view/office_view.dart';

void main() {
  final sheets = {
    for (final f in Directory('test/corpus').listSync().whereType<File>().where((f) => f.path.endsWith('.ods')))
      for (final s in OdfPackage.read(f.readAsBytesSync()).readSheets().sheets) '${f.uri.pathSegments.last} ${s.name}': s,
  };

  for (final width in [360.0, 1100.0]) {
    testWidgets('every corpus sheet lays out at $width wide and scrolls both ways', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final MapEntry(key: name, value: sheet) in sheets.entries) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: SheetView(key: ValueKey(name), sheet: sheet),
          ),
        );
        for (var i = 0; i < 6; i++) {
          await tester.drag(find.byType(SheetView), const Offset(-300, -500));
          await tester.pump();
        }
        expect(tester.takeException(), isNull, reason: name);
      }
    });
  }

  testWidgets('cell text looks the same whatever the app around the sheet', (tester) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sheet = OoxmlPackage.read(File('test/corpus/sample-log.xlsx').readAsBytesSync()).readSheets().sheets.first;
    Future<double> titleWidth(Widget host) async {
      await tester.pumpWidget(host);
      return tester
          .renderObjectList<RenderParagraph>(find.byType(RichText))
          .firstWhere((p) => p.text.toPlainText().startsWith('Spring Water'))
          .getMaxIntrinsicWidth(double.infinity);
    }

    final bare = await titleWidth(Directionality(textDirection: TextDirection.ltr, child: SheetView(sheet: sheet)));
    final themed = await titleWidth(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DefaultTextStyle(
          style: const TextStyle(letterSpacing: 0.25, height: 1.43),
          child: SheetView(sheet: sheet),
        ),
      ),
    );
    expect(themed, bare);
  });

  testWidgets('text in a frozen column runs on past the freeze line', (tester) async {
    tester.view.physicalSize = const Size(1100, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sheet = OdfPackage.read(File('test/corpus/readings.ods').readAsBytesSync()).readSheets().sheets.first;
    expect(sheet.frozenColumns, 1);
    await tester.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: SheetView(sheet: sheet)));
    final pieces = tester
        .renderObjectList<RenderParagraph>(find.byType(RichText))
        .where((p) => p.text.toPlainText().startsWith('Harbour wall'))
        .toList();
    expect(pieces.length, greaterThan(1));
    final starts = {for (final p in pieces) (p.localToGlobal(Offset.zero).dx * 100).round()};
    expect(starts, hasLength(1));
    final columnEnd = pieces.first.localToGlobal(Offset.zero).dx - 3.5 + sheet.columnWidths[0];
    final frozen = pieces.reduce((a, b) => a.size.width < b.size.width ? a : b);
    expect(frozen.localToGlobal(Offset(frozen.size.width, 0)).dx, greaterThanOrEqualTo(columnEnd));
  });
}

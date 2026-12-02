// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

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
}

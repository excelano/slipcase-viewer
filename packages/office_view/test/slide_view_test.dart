// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:office_view/office_view.dart';

void main() {
  final slides = {
    for (final f in Directory('test/corpus').listSync().whereType<File>().where((f) => f.path.endsWith('.odp')))
      for (final (i, s) in OdfPackage.read(f.readAsBytesSync()).readSlides().slides.indexed)
        '${f.uri.pathSegments.last} ${i + 1}': s,
  };

  for (final width in [360.0, 1100.0]) {
    testWidgets('every corpus slide lays out at $width wide', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final MapEntry(key: name, value: slide) in slides.entries) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(child: SlideView(key: ValueKey(name), slide: slide)),
          ),
        );
        expect(tester.takeException(), isNull, reason: name);
        expect(tester.getSize(find.byType(SlideView)).width, lessThanOrEqualTo(width), reason: name);
      }
    });
  }
}

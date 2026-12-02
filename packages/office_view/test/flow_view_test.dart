// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:office_view/office_view.dart';

void main() {
  final documents = {
    for (final f in Directory('test/corpus').listSync().whereType<File>().where((f) => f.path.endsWith('.odt')))
      f.uri.pathSegments.last: OdfPackage.read(f.readAsBytesSync()).readText(),
  };

  for (final width in [360.0, 1100.0]) {
    testWidgets('every corpus document lays out at $width wide, all the way down', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final MapEntry(key: name, value: document) in documents.entries) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: FlowView(key: ValueKey(name), document: document),
          ),
        );
        for (var i = 0; i < 40; i++) {
          await tester.drag(find.byType(Scrollable), const Offset(0, -600));
          await tester.pump();
        }
        expect(tester.takeException(), isNull, reason: name);
      }
    });
  }

  testWidgets('a link calls back with its target', (tester) async {
    final document = OdfPackage.read(File('test/corpus/sample.odt').readAsBytesSync()).readText();
    String? opened;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: FlowView(document: document, onLink: (url) => opened = url),
      ),
    );
    final paragraph = find.textContaining('a link with an ampersand', findRichText: true).first;
    final span = (tester.widget<RichText>(paragraph).text as TextSpan);
    TextSpan? link;
    span.visitChildren((s) {
      if (s is TextSpan && s.recognizer != null) {
        link = s;
        return false;
      }
      return true;
    });
    expect(link, isNotNull);
    (link!.recognizer! as TapGestureRecognizer).onTap!();
    expect(opened, 'https://example.org/a?x=1&y=2');
  });
}

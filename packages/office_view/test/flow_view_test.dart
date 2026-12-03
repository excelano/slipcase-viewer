// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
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

  for (final ratio in [1.0, 2.0]) {
    testWidgets('the page is one unbroken sheet at device pixel ratio $ratio', (tester) async {
      tester.view.physicalSize = Size(1100 * ratio, 800 * ratio);
      tester.view.devicePixelRatio = ratio;
      addTearDown(tester.view.reset);
      final document = FlowDocument([
        for (var i = 0; i < 40; i++)
          ParagraphBlock(
            [TextRun('Entry $i', const TextFormat())],
            ParagraphFormat(marginBottom: 0.37 * (i % 3)),
            const TextFormat(size: 11.3),
          ),
      ]);
      final boundary = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            key: boundary,
            child: FlowView(document: document, backdrop: const Color(0xFF202020)),
          ),
        ),
      );
      final paper = tester.getTopLeft(find.byType(RichText).first).dx - 56;
      final seams = await tester.runAsync(() async {
        final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await render.toImage(pixelRatio: ratio);
        final pixels = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        final x = ((paper + 20) * ratio).round();
        final rows = <int>[];
        for (var y = (40 * ratio).round(); y < image.height - 40 * ratio; y++) {
          final red = pixels.getUint8((y * image.width + x) * 4);
          if (red != 0xFF) rows.add(y);
        }
        return rows;
      });
      expect(seams, isEmpty);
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

// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:office_view/office_view.dart';
import 'package:office_view/src/slides/geometry.dart';
import 'package:xml/xml.dart';

Deck read(String name) => OdfPackage.read(File('test/corpus/$name').readAsBytesSync()).readSlides();

String plain(List<Block> blocks) => [
  for (final b in blocks)
    if (b is ParagraphBlock) '${b.marker?.label ?? ''}${b.inlines.whereType<TextRun>().map((r) => r.text).join()}',
].join('\n');

List<String> texts(Slide slide) => [
  for (final s in slide.shapes)
    if (s.text.isNotEmpty) plain(s.text),
];

void near(Offset actual, Offset expected) {
  expect((actual - expected).distance, lessThan(0.5), reason: '$actual is not $expected');
}

void main() {
  test('slides come in order with their text, page size and speaker notes', () {
    final deck = read('deck.odp');
    expect(deck.slides, hasLength(4));
    expect(deck.slides.first.size.width / deck.slides.first.size.height, closeTo(28 / 15.75, 0.01));
    expect(texts(deck.slides[1]), ['First slide', '•A bullet\n•Another bullet']);
    final sample = read('sample.odp');
    expect(plain(sample.slides.first.notes), 'What the speaker says about the opening.');
    expect(texts(sample.slides.first).first, 'A presentation fixture');
  });

  test('the master page gives the footer, date and slide number each slide asks for', () {
    final deck = read('slides.odp');
    expect(texts(deck.slides[0]), containsAll(['Quarterly review', '1', '2026-03-14']));
    expect(texts(deck.slides[1]), containsAll(['Quarterly review', '2']));
    expect(texts(deck.slides[1]), isNot(contains('2026-03-14')));
    expect(texts(deck.slides[0]).join(), isNot(contains('<number>')));
  });

  test('empty placeholders and master prompts stay off the slide', () {
    for (final slide in read('growing-liberty.odp').slides) {
      expect(texts(slide).join(), isNot(contains('Click to')));
    }
  });

  test('a hidden slide is kept and marked, and pictures carry their bytes', () {
    final deck = read('export.odp');
    expect(deck.slides.map((s) => s.hidden), [false, false, false, true]);
    final pictures = deck.slides[1].shapes.where((s) => s.picture != null);
    expect(pictures, isNotEmpty);
    expect(pictures.every((s) => s.picture!.bytes != null), isTrue);
  });

  test('bitmap fills read how they repeat, where they sit and how big a tile is', () {
    final fills = read('fills.odp').slides;
    ImageFill fill(int slide) => fills[slide].shapes.map((s) => s.fill).whereType<ImageFill>().single;
    expect(fill(7).repeat, isFalse);
    expect(fill(9).stretch, isTrue);
    expect(fill(6).width?.share, 0.25);
    expect(fill(2).anchor, const Offset(1, 1));
    expect(fills.last.background, isA<ImageFill>());
  });

  test('gradients read their style, colours and angle', () {
    final gradient = read('gradients.odp').slides.last.shapes
        .map((s) => s.fill)
        .whereType<GradientFill>()
        .single;
    expect(gradient.style, GradientStyle.linear);
    expect(gradient.angle, 90);
    expect(gradient.start, 0xFF808080);
    expect(gradient.end, 0xFF000000);
  });

  test('a transform turns a box about the page origin, left to right', () {
    final placed = Affine.parse('rotate (-3.14159265358979) translate (28cm 15.75cm)')!;
    const cm = 96 / 2.54;
    near(placed.apply(Offset.zero), const Offset(28 * cm, 15.75 * cm));
    near(placed.apply(const Offset(8.834 * cm, 15.086 * cm)), const Offset(19.166 * cm, 0.664 * cm));
  });

  test('a rounded corner bulges outwards', () {
    final element = XmlDocument.parse(
      '<g xmlns:svg="urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0" '
      'xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" '
      'svg:viewBox="0 0 100 100" draw:enhanced-path="M 0 10 Y 10 0 L 90 0 X 100 10 L 100 100 L 0 100 Z"/>',
    ).rootElement;
    final points = Geometry.enhanced(element)!.paths.single.points;
    final corner = points.where((p) => p.dx < 10 && p.dy < 10).toList();
    expect(corner, isNotEmpty);
    for (final p in corner) {
      expect((p - const Offset(10, 10)).distance, closeTo(10, 0.01));
    }
  });

  test('every corpus presentation reads without error', () {
    for (final f in Directory('test/corpus').listSync().whereType<File>().where((f) => f.path.endsWith('.odp'))) {
      expect(OdfPackage.read(f.readAsBytesSync()).readSlides().slides, isNotEmpty, reason: f.path);
    }
  });
}

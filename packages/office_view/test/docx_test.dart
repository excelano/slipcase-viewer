// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:office_view/office_view.dart';

FlowDocument read(String name) => OoxmlPackage.read(File('test/corpus/$name').readAsBytesSync()).readText();

String plain(Block b) => switch (b) {
  ParagraphBlock() => b.inlines.whereType<TextRun>().map((r) => r.text).join(),
  _ => '',
};

ParagraphBlock paragraph(FlowDocument doc, String text) =>
    doc.blocks.whereType<ParagraphBlock>().firstWhere((p) => plain(p).startsWith(text));

void main() {
  test('Word headings, bullets and the theme fonts come through', () {
    final doc = read('field-notes.docx');
    expect(paragraph(doc, 'Conditions').heading, 1);
    expect(paragraph(doc, 'Multiparameter probe').marker?.label, '•');
    expect(doc.base.family, 'Cambria');
    expect(doc.textWidth, closeTo(576, 1));
  });

  test('a Word table takes its header, bands and tight spacing from the table style', () {
    final table = read('field-notes.docx').blocks.whereType<TableBlock>().first;
    expect(table.columns, hasLength(6));
    final header = table.rows.first.cells.first.blocks.first as ParagraphBlock;
    expect((header.inlines.first as TextRun).format.bold, isTrue);
    expect(table.rows[1].cells[1].background, 0xFFD3DFEE);
    expect(table.rows[2].cells[1].background, isNull);
    final cell = table.rows[1].cells[1];
    expect((cell.blocks.first as ParagraphBlock).format.marginBottom, 0);
    expect(cell.verticalPadding, 0);
  });

  test('list numbers nest, restart and continue', () {
    final doc = read('lists.docx');
    expect(paragraph(doc, 'Two a').marker?.label, '2.1.');
    expect(paragraph(doc, 'Three').marker?.label, '3.');
    expect(paragraph(doc, 'Then three').marker?.label, '5.');
  });

  test('deleted text is hidden and inserted text shown', () {
    final text = read('tracked.docx').blocks.map(plain).join('\n');
    expect(text, contains('newly added'));
    expect(text, isNot(contains('and then some')));
    expect(text, isNot(contains('once stood here')));
  });

  test('footnotes, links, pictures and raised text', () {
    final export = read('export.docx');
    expect(export.notes, hasLength(1));
    final runs = export.blocks.whereType<ParagraphBlock>().expand((p) => p.inlines).whereType<TextRun>();
    expect(runs.any((r) => r.link?.startsWith('https://') ?? false), isTrue);
    final bericht = read('01-bericht.docx');
    expect(bericht.notes.single.blocks, isNotEmpty);
    final pictures = bericht.blocks.whereType<ParagraphBlock>().expand((p) => p.inlines).whereType<InlineImage>();
    expect(pictures.single.image.bytes, isNotEmpty);
    final raised = read('text.docx').blocks.whereType<ParagraphBlock>().expand((p) => p.inlines).whereType<TextRun>();
    expect(raised.where((r) => r.text == '2').map((r) => r.format.shift), [Shift.superscript, Shift.subscript]);
  });

  test('every corpus Office file is recognised by kind', () {
    for (final f in Directory('test/corpus').listSync().whereType<File>()) {
      final expected = switch (f.path.split('.').last) {
        'docx' => OoxmlKind.document,
        'xlsx' => OoxmlKind.workbook,
        'pptx' => OoxmlKind.presentation,
        _ => null,
      };
      if (expected != null) expect(OoxmlPackage.read(f.readAsBytesSync()).kind, expected, reason: f.path);
    }
  });

  test('a file that is not Office Open XML is refused', () {
    expect(() => OoxmlPackage.read(File('test/corpus/sample.odt').readAsBytesSync()), throwsA(isA<OoxmlException>()));
  });
}

// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:office_view/office_view.dart';

import 'dump.dart';
import 'zip_builder.dart';

Uint8List corpus(String name) => File('test/corpus/$name').readAsBytesSync();

FlowDocument read(String name) => OdfPackage.read(corpus(name)).readText();

List<String> lines(FlowDocument doc) => dump(doc).trimRight().split('\n');

Uint8List withMembers(String name, List<Member> Function(List<Member>) change) =>
    buildZip(change(membersOf(corpus(name))));

void main() {
  group('package', () {
    test('every corpus document is recognised by kind, and by its first bytes', () {
      for (final f in Directory('test/corpus').listSync().whereType<File>()) {
        final expected = switch (f.path.split('.').last) {
          'odt' => OdfKind.text,
          'ods' => OdfKind.spreadsheet,
          'odp' => OdfKind.presentation,
          _ => null,
        };
        if (expected == null) continue;
        final bytes = f.readAsBytesSync();
        final package = OdfPackage.read(bytes);
        expect(package.kind, expected, reason: f.path);
        expect(OdfPackage.sniff(Uint8List.sublistView(bytes, 0, 128)), package.mediaType, reason: f.path);
      }
    });

    test('a ZIP without an OpenDocument type, and bytes that are not a ZIP, are refused', () {
      final zip = buildZip([Member.text('hello.txt', 'hi')]);
      expect(() => OdfPackage.read(zip), throwsA(isA<NotOdfException>()));
      expect(OdfPackage.sniff(zip), isNull);
      expect(() => OdfPackage.read(Uint8List.fromList(List.filled(200, 7))), throwsA(isA<NotOdfException>()));
    });

    test('an encrypted content.xml marks the document password-protected and leaves meta readable', () {
      final bytes = withMembers(
        'export.odt',
        (members) => [
          for (final m in members)
            m.name == 'META-INF/manifest.xml'
                ? Member.text(
                    m.name,
                    String.fromCharCodes(m.data).replaceFirst(
                      RegExp(r'<manifest:file-entry manifest:full-path="content.xml"[^>]*/>'),
                      '<manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml">'
                          '<manifest:encryption-data manifest:checksum-type="SHA1/1K" manifest:checksum="x"/>'
                          '</manifest:file-entry>',
                    ),
                  )
                : m,
        ],
      );
      final package = OdfPackage.read(bytes);
      expect(package.passwordProtected, isTrue);
      expect(package.meta?.dublinCore.first.value, 'An export fixture');
      expect(package.thumbnail, isNotNull);
    });

    test('a package LibreOffice encrypted as a whole is password-protected, with nothing else readable', () {
      final package = OdfPackage.read(File('test/fixtures/protected.odt').readAsBytesSync());
      expect(package.kind, OdfKind.text);
      expect(package.passwordProtected, isTrue);
      expect(package.meta, isNull);
    });

    test('a damaged content.xml is reported as damage, with the metadata still there', () {
      final bytes = withMembers(
        'export.odt',
        (members) => [
          for (final m in members)
            m.name == 'content.xml' ? Member(m.name, m.data.sublist(0, m.data.length ~/ 2)) : m,
        ],
      );
      final package = OdfPackage.read(bytes);
      expect(package.meta, isNotNull);
      expect(package.readText, throwsA(isA<OdfDamagedException>()));
    });

    test('a member that inflates past the part limit is refused rather than read', () {
      final bytes = withMembers(
        'sample.odt',
        (members) => [
          for (final m in members)
            m.name == 'content.xml' ? Member(m.name, List.filled(4 * 1024 * 1024, 0x20), declaredSize: 100) : m,
        ],
      );
      final package = OdfPackage.read(bytes, limits: const OdfLimits(partBytes: 1024 * 1024));
      expect(package.readText, throwsA(isA<OdfDamagedException>()));
    });
  });

  group('meta.xml', () {
    test('Dublin Core, OpenDocument fields and statistics are read, empty elements dropped', () {
      final meta = OdfPackage.read(corpus('export.odt')).meta!;
      expect(meta.generator, startsWith('LibreOffice/'));
      expect(meta.dublinCore.map((f) => f.name), ['title', 'language']);
      final stats = meta.odf.single;
      expect(stats.type, MetaType.group);
      expect(stats.children.map((f) => f.name), contains('word-count'));
      expect(stats.children.firstWhere((f) => f.name == 'page-count').value, '3');
    });

    test('custom properties keep file order and their declared types', () {
      final meta = OdfMeta.parse('''
<office:document-meta xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"
  xmlns:meta="urn:oasis:names:tc:opendocument:xmlns:meta:1.0" xmlns:dc="http://purl.org/dc/elements/1.1/">
<office:meta>
  <meta:keyword>alpha</meta:keyword><meta:keyword>beta</meta:keyword>
  <meta:editing-duration>PT1H2M</meta:editing-duration>
  <meta:user-defined meta:name="Zeta" meta:value-type="float">2.5</meta:user-defined>
  <meta:user-defined meta:name="Approved" meta:value-type="boolean">true</meta:user-defined>
  <meta:user-defined meta:name="Due" meta:value-type="date">2026-12-01</meta:user-defined>
  <meta:user-defined meta:name="Say &quot;hi&quot;">x</meta:user-defined>
</office:meta></office:document-meta>''');
      expect(meta.custom.map((f) => (f.name, f.type)), [
        ('Zeta', MetaType.float),
        ('Approved', MetaType.boolean),
        ('Due', MetaType.date),
        ('Say "hi"', MetaType.string),
      ]);
      expect(meta.custom.last.path, r'meta:user-defined[@meta:name="Say \"hi\""]');
      expect(meta.odf.first.children.map((f) => f.value), ['alpha', 'beta']);
      expect(meta.odf.last.type, MetaType.duration);
    });

    test('a meta.xml with only empty elements counts as no metadata', () {
      final meta = OdfMeta.parse('''
<office:document-meta xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"
  xmlns:meta="urn:oasis:names:tc:opendocument:xmlns:meta:1.0" xmlns:dc="http://purl.org/dc/elements/1.1/">
<office:meta><dc:title></dc:title><meta:keyword/></office:meta></office:document-meta>''');
      expect(meta.isEmpty, isTrue);
    });
  });

  group('text', () {
    test('headings, inline formats, links, lists and tables come through in order', () {
      final out = lines(read('sample.odt'));
      expect(out.first, '# **Sample document**');
      expect(out[1], contains('**bold**'));
      expect(out[1], contains('<https://example.org/a?x=1&y=2>'));
      expect(out, containsAllInOrder(['• First bullet', '• Second bullet', '◦ Nested bullet', '1. First number', '2. Second number']));
      expect(out, contains('table 3 columns'));
    });

    test('numbering nests, restarts with a new list and carries on where the list says so', () {
      final out = lines(read('lists.odt'));
      expect(
        out,
        containsAllInOrder(['1. One', '2. Two', '2.1. Two a', '2.2. Two b', '3. Three', '1. Again one', '2. Again two', '3. Then three']),
      );
    });

    test('a cell spanning two columns swallows the covered cell beside it', () {
      final table = read('text.odt').blocks.whereType<TableBlock>().single;
      expect(table.rows.last.cells.map((c) => c.span), [2, 1]);
    });

    test('tracked deletions and comments stay out of the reading text', () {
      final tracked = dump(read('tracked.odt'));
      expect(tracked, contains('Before the cut after the cut.'));
      expect(tracked, isNot(contains('very')));
      expect(tracked, isNot(contains('A whole line once stood here')));
      final comments = dump(read('comments.odt'));
      expect(comments, contains('A remark sits here in the first paragraph.'));
      for (final said in ['Check this figure.', 'Too long.', 'Cut it?', 'Ada Reviewer']) {
        expect(comments, isNot(contains(said)));
      }
    });

    test('footnotes become a citation in the text and a note at the end; pictures and text boxes are kept', () {
      final doc = read('export.odt');
      expect(dump(doc), contains('a footnote.[^1]'));
      expect(doc.notes.single.citation, '1');
      final pictures = [
        for (final p in doc.blocks.whereType<ParagraphBlock>())
          for (final i in p.inlines.whereType<InlineImage>()) i.image,
      ];
      expect(pictures, hasLength(2));
      expect(pictures.every((p) => p.bytes != null), isTrue);
      expect(doc.blocks.whereType<BoxBlock>().single.blocks, isNotEmpty);
    });

    test('right-to-left paragraphs carry their direction', () {
      final paragraphs = read('directions.odt').blocks.whereType<ParagraphBlock>().toList();
      expect(paragraphs.first.format.rtl, isFalse);
      expect(paragraphs.where((p) => p.format.rtl), isNotEmpty);
    });

    test('the text width comes from the first page layout', () {
      expect(read('pages.odt').textWidth, closeTo((8.2681 - 2 * 0.7874) * 96, 1));
    });

    test('every corpus text document reads without error', () {
      for (final f in Directory('test/corpus').listSync().whereType<File>().where((f) => f.path.endsWith('.odt'))) {
        expect(OdfPackage.read(f.readAsBytesSync()).readText().blocks, isNotEmpty, reason: f.path);
      }
    });
  });
}

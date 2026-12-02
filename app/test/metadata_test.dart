// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:flutter_test/flutter_test.dart';
import 'package:office_view/office_view.dart';
import 'package:slipcase_viewer/metadata.dart';
import 'package:toml/toml.dart';

FlyleafOutline _outline(String toml) => FlyleafOutline.of(TomlDocument.parse(toml).toMap());

void main() {
  test('the required keys leave the tree and the rest stay in source order', () {
    final o = _outline('''
slipcase_version = "1.1"
zeta = 1
alpha = "a"
[content]
file = "report.pdf"
note = "kept"
''');
    expect(o.general.map((n) => n.label), ['zeta', 'alpha', 'content']);
    expect(o.general.last.children.map((n) => n.label), ['note']);
    expect(o.profiles, isEmpty);
  });

  test('a table is a profile by its profile key, never by its name', () {
    final o = _outline('''
slipcase_version = "1.1"
[content]
file = "a.txt"
[records]
title = "not a profile"
[anything]
profile = "https://slipcaseformat.org/profiles/records"
profile_version = "0.3"
id = "x"
''');
    expect(o.general.map((n) => n.label), ['records']);
    expect(o.profiles.single.title, 'Slipcase Records Profile');
    expect(o.profiles.single.version, '0.3');
  });

  test('an unknown profile is titled by its table name', () {
    final o = _outline('''
slipcase_version = "1.1"
[content]
file = "a.txt"
[handover]
profile = "https://example.com/profiles/handover"
''');
    expect(o.profiles.single.title, 'handover');
  });

  test('key paths quote what TOML would quote and index arrays', () {
    final o = _outline('''
slipcase_version = "1.1"
"key with.dot" = { "inner key" = [10, 20] }
[content]
file = "a.txt"
''');
    final array = o.general.single.children.single;
    expect(array.path, '"key with.dot"."inner key"');
    expect(array.children[1].path, '"key with.dot"."inner key"[1]');
    expect(array.children[1].value, '20');
    expect(array.children[1].type, ValueType.integer);
  });

  test('search matches keys and values beneath a node', () {
    final o = _outline('''
slipcase_version = "1.1"
[content]
file = "a.txt"
[deep]
inner = { needle = "Haystack" }
''');
    final deep = o.general.single;
    expect(deep.matches('haystack'), isTrue);
    expect(deep.matches('NEEDLE'), isTrue);
    expect(deep.matches('absent'), isFalse);
  });

  test('a generator shows as product and version, without its build tail', () {
    expect(
      generatorLabel(r'LibreOffice/26.8.3.1$Linux_X86_64 LibreOffice_project/680$Build-1'),
      'LibreOffice 26.8.3.1',
    );
    expect(generatorLabel('Pandoc/3.1.11.1'), 'Pandoc 3.1.11.1');
    expect(generatorLabel('MyWriter'), 'MyWriter');
  });

  test('ODF fields keep their names, paths and types in the tree', () {
    final meta = OdfMeta.parse('''
<office:document-meta xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"
  xmlns:meta="urn:oasis:names:tc:opendocument:xmlns:meta:1.0" xmlns:dc="http://purl.org/dc/elements/1.1/">
<office:meta><dc:date>2026-11-20T08:00:00</dc:date>
<meta:document-statistic meta:page-count="2"/></office:meta></office:document-meta>''');
    final date = metaNode(meta.dublinCore.single);
    expect((date.label, date.path, date.type), ('date', 'dc:date', ValueType.dateTime));
    final stats = metaNode(meta.odf.single);
    expect(stats.type, ValueType.table);
    expect(stats.children.single.path, 'meta:document-statistic/@meta:page-count');
  });
}

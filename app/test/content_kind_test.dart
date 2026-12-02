// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:slipcase_viewer/content_kind.dart';

Uint8List bytes(String s) => Uint8List.fromList(latin1.encode(s));

void main() {
  test('the extension decides when the media type agrees or says nothing', () {
    expect(contentKind('report.pdf', null, Uint8List(0)), ContentKind.pdf);
    expect(contentKind('photo.JPG', 'image/jpeg', Uint8List(0)), ContentKind.image);
    expect(contentKind('data.tsv', null, Uint8List(0)), ContentKind.csv);
    expect(contentKind('notes.md', 'text/markdown', Uint8List(0)), ContentKind.text);
    expect(contentKind('deck.pptx', null, Uint8List(0)), ContentKind.ooxml);
    expect(contentKind('minutes.odt', null, Uint8List(0)), ContentKind.odf);
  });

  test('a name and a media type that disagree are settled by the first bytes', () {
    expect(contentKind('scan.png', 'application/pdf', bytes('%PDF-1.7\n')), ContentKind.pdf);
    expect(contentKind('report', null, bytes('%PDF-1.7\n')), ContentKind.pdf);
    expect(contentKind('clip', null, bytes('\x00\x00\x00\x18ftypisom')), ContentKind.video);
    expect(contentKind('voice', null, bytes('\x00\x00\x00\x18ftypM4A ')), ContentKind.audio);
    expect(contentKind('readme', null, Uint8List.fromList(utf8.encode('Grüße\n'))), ContentKind.text);
    expect(contentKind('legacy', null, bytes('Grüße\n')), ContentKind.other);
    expect(contentKind('blob', null, bytes('\x00\x01\x02')), ContentKind.other);
  });

  test('a ZIP is OpenDocument by its mimetype member and Office Open XML by its parts', () {
    final odf = BytesBuilder()
      ..add([0x50, 0x4B, 0x03, 0x04, 20, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
      ..add([39, 0, 0, 0, 39, 0, 0, 0, 8, 0, 0, 0])
      ..add(ascii.encode('mimetypeapplication/vnd.oasis.opendocument.text'));
    expect(sniff(odf.toBytes()), ContentKind.odf);
    final ooxml = BytesBuilder()
      ..add([0x50, 0x4B, 0x03, 0x04, 20, 0, 8, 0, 8, 0, 0, 0, 0, 0, 0, 0, 0, 0])
      ..add([0, 0, 0, 0, 0, 0, 0, 0, 19, 0, 0, 0])
      ..add(ascii.encode('[Content_Types].xml'));
    expect(sniff(ooxml.toBytes()), ContentKind.ooxml);
  });
}

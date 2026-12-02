// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:office_view/src/zip.dart';

class Member {
  Member(this.name, List<int> data, {this.deflate = true, int? declaredSize})
    : data = Uint8List.fromList(data),
      declaredSize = declaredSize ?? data.length;

  Member.text(String name, String text, {bool deflate = true}) : this(name, utf8.encode(text), deflate: deflate);

  final String name;
  final Uint8List data;
  final bool deflate;
  final int declaredSize;
}

Uint8List buildZip(List<Member> members) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  void u16(BytesBuilder b, int v) => b.add([v & 0xFF, v >> 8 & 0xFF]);
  void u32(BytesBuilder b, int v) => b.add([v & 0xFF, v >> 8 & 0xFF, v >> 16 & 0xFF, v >> 24 & 0xFF]);
  for (final m in members) {
    final name = utf8.encode(m.name);
    final body = m.deflate ? Uint8List.fromList(ZLibEncoder(raw: true).convert(m.data)) : m.data;
    final crc = _crc(m.data);
    final offset = out.length;
    u32(out, 0x04034b50);
    u16(out, 20);
    u16(out, 0x0800);
    u16(out, m.deflate ? 8 : 0);
    u32(out, 0);
    u32(out, crc);
    u32(out, body.length);
    u32(out, m.declaredSize);
    u16(out, name.length);
    u16(out, 0);
    out.add(name);
    out.add(body);
    u32(central, 0x02014b50);
    u16(central, 20);
    u16(central, 20);
    u16(central, 0x0800);
    u16(central, m.deflate ? 8 : 0);
    u32(central, 0);
    u32(central, crc);
    u32(central, body.length);
    u32(central, m.declaredSize);
    u16(central, name.length);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u32(central, 0);
    u32(central, offset);
    central.add(name);
  }
  final directoryOffset = out.length;
  final directory = central.takeBytes();
  out.add(directory);
  u32(out, 0x06054b50);
  u16(out, 0);
  u16(out, 0);
  u16(out, members.length);
  u16(out, members.length);
  u32(out, directory.length);
  u32(out, directoryOffset);
  u16(out, 0);
  return out.takeBytes();
}

List<Member> membersOf(Uint8List zipBytes) {
  final zip = Zip.read(zipBytes, maxMembers: 10000);
  return [
    for (final e in zip.entries) Member(e.name, zip.read(e, limit: 1 << 30), deflate: e.method == 8),
  ];
}

int _crc(Uint8List bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c ^= b;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
    }
  }
  return c ^ 0xFFFFFFFF;
}

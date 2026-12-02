// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class ZipException implements Exception {
  const ZipException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ZipEntry {
  const ZipEntry._({
    required this.name,
    required this.index,
    required this.method,
    required this.encrypted,
    required this.crc,
    required this.compressedSize,
    required this.size,
    required this.localOffset,
  });

  final String name;
  final int index;
  final int method;
  final bool encrypted;
  final int crc;
  final int compressedSize;
  final int size;
  final int localOffset;
}

class Zip {
  Zip._(this._bytes, this.entries);

  factory Zip.read(Uint8List bytes, {required int maxMembers}) {
    final data = ByteData.sublistView(bytes);
    final eocd = _findEocd(bytes, data);
    var count = data.getUint16(eocd + 10, Endian.little);
    var offset = data.getUint32(eocd + 16, Endian.little);
    if (count == 0xFFFF || offset == 0xFFFFFFFF) {
      final locator = eocd - 20;
      if (locator < 0 || data.getUint32(locator, Endian.little) != 0x07064b50) {
        throw const ZipException('damaged Zip64 directory');
      }
      final record = _u64(data, locator + 8);
      if (record + 56 > bytes.length || data.getUint32(record, Endian.little) != 0x06064b50) {
        throw const ZipException('damaged Zip64 directory');
      }
      count = _u64(data, record + 32);
      offset = _u64(data, record + 48);
    }
    if (count > maxMembers) throw ZipException('more than $maxMembers members');
    final entries = <ZipEntry>[];
    var at = offset;
    for (var i = 0; i < count; i++) {
      if (at + 46 > bytes.length || data.getUint32(at, Endian.little) != 0x02014b50) {
        throw const ZipException('damaged central directory');
      }
      final flags = data.getUint16(at + 8, Endian.little);
      final nameLength = data.getUint16(at + 28, Endian.little);
      final extraLength = data.getUint16(at + 30, Endian.little);
      final commentLength = data.getUint16(at + 32, Endian.little);
      final end = at + 46 + nameLength + extraLength + commentLength;
      if (end > bytes.length) throw const ZipException('damaged central directory');
      var compressedSize = data.getUint32(at + 20, Endian.little);
      var size = data.getUint32(at + 24, Endian.little);
      var localOffset = data.getUint32(at + 42, Endian.little);
      final nameStart = at + 46;
      var x = nameStart + nameLength;
      final extraEnd = x + extraLength;
      while (x + 4 <= extraEnd) {
        final id = data.getUint16(x, Endian.little);
        final length = data.getUint16(x + 2, Endian.little);
        var field = x + 4;
        if (id == 0x0001) {
          if (size == 0xFFFFFFFF && field + 8 <= extraEnd) {
            size = _u64(data, field);
            field += 8;
          }
          if (compressedSize == 0xFFFFFFFF && field + 8 <= extraEnd) {
            compressedSize = _u64(data, field);
            field += 8;
          }
          if (localOffset == 0xFFFFFFFF && field + 8 <= extraEnd) {
            localOffset = _u64(data, field);
          }
        }
        x += 4 + length;
      }
      entries.add(
        ZipEntry._(
          name: utf8.decode(bytes.sublist(nameStart, nameStart + nameLength), allowMalformed: true),
          index: i,
          method: data.getUint16(at + 10, Endian.little),
          encrypted: flags & 1 != 0,
          crc: data.getUint32(at + 16, Endian.little),
          compressedSize: compressedSize,
          size: size,
          localOffset: localOffset,
        ),
      );
      at = end;
    }
    return Zip._(bytes, entries);
  }

  final Uint8List _bytes;
  final List<ZipEntry> entries;

  ZipEntry? operator [](String name) {
    for (final e in entries) {
      if (e.name == name) return e;
    }
    return null;
  }

  Uint8List read(ZipEntry entry, {required int limit}) {
    if (entry.encrypted) throw ZipException('${entry.name} is encrypted');
    if (entry.size > limit) throw ZipException('${entry.name} is larger than $limit bytes');
    final data = ByteData.sublistView(_bytes);
    final local = entry.localOffset;
    if (local + 30 > _bytes.length || data.getUint32(local, Endian.little) != 0x04034b50) {
      throw ZipException('${entry.name} is damaged');
    }
    final start =
        local + 30 + data.getUint16(local + 26, Endian.little) + data.getUint16(local + 28, Endian.little);
    final end = start + entry.compressedSize;
    if (end > _bytes.length) throw ZipException('${entry.name} is truncated');
    final raw = Uint8List.sublistView(_bytes, start, end);
    final Uint8List out = switch (entry.method) {
      0 => raw,
      8 => _inflate(raw, limit, entry.name),
      _ => throw ZipException('${entry.name} uses compression method ${entry.method}'),
    };
    if (out.length != entry.size || _crc32(out) != entry.crc) {
      throw ZipException('${entry.name} is damaged');
    }
    return out;
  }

  static int _findEocd(Uint8List bytes, ByteData data) {
    final floor = bytes.length - 22 - 0xFFFF;
    for (var at = bytes.length - 22; at >= 0 && at >= floor; at--) {
      if (data.getUint32(at, Endian.little) == 0x06054b50) return at;
    }
    throw const ZipException('not a ZIP archive');
  }

  static int _u64(ByteData data, int at) => data.getUint64(at, Endian.little);
}

Uint8List _inflate(Uint8List raw, int limit, String name) {
  final out = _Bounded(limit, name);
  final inflater = ZLibDecoder(raw: true).startChunkedConversion(out);
  try {
    const step = 64 * 1024;
    for (var at = 0; at < raw.length; at += step) {
      inflater.add(Uint8List.sublistView(raw, at, at + step > raw.length ? raw.length : at + step));
    }
    inflater.close();
  } on ZipException {
    rethrow;
  } on Exception {
    throw ZipException('$name is damaged');
  }
  return out.bytes.takeBytes();
}

class _Bounded implements Sink<List<int>> {
  _Bounded(this._limit, this._name);

  final int _limit;
  final String _name;
  final bytes = BytesBuilder(copy: false);

  @override
  void add(List<int> data) {
    if (bytes.length + data.length > _limit) {
      throw ZipException('$_name is larger than $_limit bytes');
    }
    bytes.add(data);
  }

  @override
  void close() {}
}

final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
  }
  return c;
}, growable: false);

int _crc32(Uint8List bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >>> 8);
  }
  return c ^ 0xFFFFFFFF;
}

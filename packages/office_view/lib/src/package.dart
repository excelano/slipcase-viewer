// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'grid/model.dart';
import 'grid/reader.dart';
import 'meta.dart';
import 'slides/model.dart';
import 'slides/reader.dart';
import 'odf_xml.dart';
import 'text/model.dart';
import 'text/reader.dart';
import 'zip.dart';

const odfMediaPrefix = 'application/vnd.oasis.opendocument.';

enum OdfKind { text, spreadsheet, presentation, other }

class OdfLimits {
  const OdfLimits({this.members = 10000, this.partBytes = 256 * 1024 * 1024});

  final int members;
  final int partBytes;
}

class NotOdfException implements Exception {
  const NotOdfException(this.reason);

  final String reason;

  @override
  String toString() => reason;
}

class OdfDamagedException implements Exception {
  const OdfDamagedException(this.reason);

  final String reason;

  @override
  String toString() => reason;
}

class OdfPackage {
  OdfPackage._(this._zip, this._limits, this.mediaType, this.passwordProtected, this.thumbnail, this.meta, this.metaProblem);

  factory OdfPackage.read(Uint8List bytes, {OdfLimits limits = const OdfLimits()}) {
    final Zip zip;
    try {
      zip = Zip.read(bytes, maxMembers: limits.members);
    } on ZipException catch (e) {
      throw NotOdfException(e.message);
    }
    final mediaType = _mediaType(zip, limits);
    if (mediaType == null || !mediaType.startsWith(odfMediaPrefix)) {
      throw const NotOdfException('not an OpenDocument file');
    }
    final encrypted = _encryptedParts(zip, limits);
    Uint8List? thumbnail;
    final thumb = zip['Thumbnails/thumbnail.png'];
    if (thumb != null && !encrypted.contains(thumb.name)) {
      try {
        thumbnail = zip.read(thumb, limit: limits.partBytes);
      } on ZipException {
        thumbnail = null;
      }
    }
    OdfMeta? meta;
    String? metaProblem;
    final metaEntry = zip['meta.xml'];
    if (metaEntry != null && !encrypted.contains('meta.xml')) {
      try {
        final parsed = OdfMeta.parse(
          utf8.decode(zip.read(metaEntry, limit: limits.partBytes), allowMalformed: true),
        );
        meta = parsed.isEmpty ? null : parsed;
      } on ZipException catch (e) {
        metaProblem = e.message;
      } on XmlException catch (e) {
        metaProblem = 'meta.xml: ${e.message}';
      }
    }
    return OdfPackage._(
      zip,
      limits,
      mediaType,
      encrypted.isNotEmpty,
      thumbnail,
      meta,
      metaProblem,
    );
  }

  static String? sniff(Uint8List head) {
    if (head.length < 38) return null;
    final data = ByteData.sublistView(head);
    if (data.getUint32(0, Endian.little) != 0x04034b50) return null;
    if (data.getUint16(8, Endian.little) != 0) return null;
    final nameLength = data.getUint16(26, Endian.little);
    final extraLength = data.getUint16(28, Endian.little);
    final size = data.getUint32(18, Endian.little);
    if (nameLength != 8 || ascii.decode(head.sublist(30, 38), allowInvalid: true) != 'mimetype') {
      return null;
    }
    final start = 30 + nameLength + extraLength;
    if (size > 100 || start + size > head.length) return null;
    final type = ascii.decode(head.sublist(start, start + size), allowInvalid: true).trim();
    return type.startsWith(odfMediaPrefix) ? type : null;
  }

  final Zip _zip;
  final OdfLimits _limits;
  final String mediaType;
  final bool passwordProtected;
  final Uint8List? thumbnail;
  final OdfMeta? meta;
  final String? metaProblem;

  OdfKind get kind => kindOf(mediaType);

  static OdfKind kindOf(String mediaType) => switch (mediaType.substring(odfMediaPrefix.length).split('-').first) {
    'text' => OdfKind.text,
    'spreadsheet' => OdfKind.spreadsheet,
    'presentation' => OdfKind.presentation,
    _ => OdfKind.other,
  };

  Uint8List? part(String name) {
    final entry = _zip[name];
    if (entry == null) return null;
    try {
      return _zip.read(entry, limit: _limits.partBytes);
    } on ZipException catch (e) {
      throw OdfDamagedException(e.message);
    }
  }

  String? textPart(String name) {
    final bytes = part(name);
    return bytes == null ? null : utf8.decode(bytes, allowMalformed: true);
  }

  XmlDocument? xmlPart(String name) {
    final text = textPart(name);
    if (text == null) return null;
    try {
      return XmlDocument.parse(text);
    } on XmlException catch (e) {
      throw OdfDamagedException('$name: ${e.message}');
    }
  }

  FlowDocument readText() {
    if (kind != OdfKind.text) throw StateError('not a text document: $mediaType');
    final content = xmlPart('content.xml');
    if (content == null) throw const OdfDamagedException('content.xml is missing');
    return TextReader(this, content, xmlPart('styles.xml')).read();
  }

  Workbook readSheets() {
    if (kind != OdfKind.spreadsheet) throw StateError('not a spreadsheet: $mediaType');
    final content = textPart('content.xml');
    if (content == null) throw const OdfDamagedException('content.xml is missing');
    return SheetReader(this, content, xmlPart('styles.xml'), xmlPart('settings.xml')).read();
  }

  Deck readSlides() {
    if (kind != OdfKind.presentation) throw StateError('not a presentation: $mediaType');
    final content = xmlPart('content.xml');
    if (content == null) throw const OdfDamagedException('content.xml is missing');
    return SlideReader(this, content, xmlPart('styles.xml')).read();
  }
}

String? _mediaType(Zip zip, OdfLimits limits) {
  final mimetype = zip['mimetype'];
  if (mimetype != null) {
    try {
      return ascii.decode(zip.read(mimetype, limit: 256), allowInvalid: true).trim();
    } on ZipException {
      return null;
    }
  }
  final manifest = _manifest(zip, limits);
  if (manifest == null) return null;
  for (final e in manifest.rootElement.childrenOf(Ns.manifest, 'file-entry')) {
    if (e.attr(Ns.manifest, 'full-path') == '/') return e.attr(Ns.manifest, 'media-type');
  }
  return null;
}

Set<String> _encryptedParts(Zip zip, OdfLimits limits) {
  final manifest = _manifest(zip, limits);
  if (manifest == null) return const {};
  return {
    for (final e in manifest.rootElement.childrenOf(Ns.manifest, 'file-entry'))
      if (e.child(Ns.manifest, 'encryption-data') != null)
        e.attr(Ns.manifest, 'full-path') ?? '',
  };
}

XmlDocument? _manifest(Zip zip, OdfLimits limits) {
  final entry = zip['META-INF/manifest.xml'];
  if (entry == null) return null;
  try {
    return XmlDocument.parse(utf8.decode(zip.read(entry, limit: limits.partBytes)));
  } on Exception {
    return null;
  }
}

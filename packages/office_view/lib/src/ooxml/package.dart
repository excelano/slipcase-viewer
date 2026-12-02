// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../grid/model.dart';
import '../package.dart';
import '../slides/model.dart';
import '../text/model.dart';
import '../zip.dart';
import 'docx.dart';
import 'pptx.dart';
import 'xlsx.dart';

enum OoxmlKind { document, workbook, presentation }

class Relationship {
  const Relationship(this.type, this.target, {required this.external});

  final String type;
  final String target;
  final bool external;

  bool isA(String kind) => type.endsWith('/$kind');
}

class OoxmlException implements Exception {
  const OoxmlException(this.reason);

  final String reason;

  @override
  String toString() => reason;
}

final _strict = RegExp(r'http://purl\.oclc\.org/ooxml/(\w+)/(\w+)');

class OoxmlPackage {
  OoxmlPackage._(this._zip, this._limits, this.kind, this.main, this.thumbnail);

  factory OoxmlPackage.read(Uint8List bytes, {OdfLimits limits = const OdfLimits()}) {
    if (bytes.length >= 8 && bytes[0] == 0xD0 && bytes[1] == 0xCF && bytes[2] == 0x11 && bytes[3] == 0xE0) {
      throw const OoxmlException('this Office file is password protected or in the older binary format');
    }
    final Zip zip;
    try {
      zip = Zip.read(bytes, maxMembers: limits.members);
    } on ZipException catch (e) {
      throw OoxmlException(e.message);
    }
    final package = OoxmlPackage._(zip, limits, OoxmlKind.document, '', null);
    final main = package.relationships('').values.where((r) => r.isA('officeDocument')).firstOrNull;
    if (main == null) throw const OoxmlException('not an Office Open XML file');
    final path = resolvePath('', main.target);
    final kind = switch (path.split('/').first) {
      'word' => OoxmlKind.document,
      'xl' => OoxmlKind.workbook,
      'ppt' => OoxmlKind.presentation,
      _ => throw const OoxmlException('not a Word, Excel or PowerPoint file'),
    };
    final thumb = package.relationships('').values.where((r) => r.isA('thumbnail')).firstOrNull;
    Uint8List? thumbnail;
    if (thumb != null) {
      try {
        thumbnail = package.part(resolvePath('', thumb.target));
      } on OoxmlException {
        thumbnail = null;
      }
    }
    return OoxmlPackage._(zip, limits, kind, path, thumbnail);
  }

  final Zip _zip;
  final OdfLimits _limits;
  final OoxmlKind kind;
  final String main;
  final Uint8List? thumbnail;
  final _relationships = <String, Map<String, Relationship>>{};

  Uint8List? part(String name) {
    final entry = _zip[name];
    if (entry == null) return null;
    try {
      return _zip.read(entry, limit: _limits.partBytes);
    } on ZipException catch (e) {
      throw OoxmlException(e.message);
    }
  }

  String? textPart(String name) {
    final bytes = part(name);
    if (bytes == null) return null;
    final text = utf8.decode(bytes, allowMalformed: true);
    return text.contains('purl.oclc.org/ooxml/') ? text.replaceAllMapped(_strict, _transitional) : text;
  }

  static String _transitional(Match m) => 'http://schemas.openxmlformats.org/${m[1]}/2006/${m[2]}';

  XmlDocument? xmlPart(String name) {
    final text = textPart(name);
    if (text == null) return null;
    try {
      return XmlDocument.parse(text);
    } on XmlException catch (e) {
      throw OoxmlException('$name: ${e.message}');
    }
  }

  Map<String, Relationship> relationships(String partName) => _relationships.putIfAbsent(partName, () {
    final slash = partName.lastIndexOf('/');
    final folder = slash < 0 ? '' : partName.substring(0, slash + 1);
    final file = partName.substring(slash + 1);
    final XmlDocument? rels;
    try {
      rels = xmlPart('${folder}_rels/$file.rels');
    } on OoxmlException {
      return const {};
    }
    if (rels == null) return const {};
    return {
      for (final r in rels.rootElement.childElements)
        if (r.name.local == 'Relationship')
          r.getAttribute('Id') ?? '': Relationship(
            r.getAttribute('Type') ?? '',
            r.getAttribute('Target') ?? '',
            external: r.getAttribute('TargetMode') == 'External',
          ),
    };
  });

  String? target(String partName, String? id, {String? kind}) {
    final r = relationships(partName)[id];
    if (r == null || r.external || (kind != null && !r.isA(kind))) return null;
    return resolvePath(partName, r.target);
  }

  String? link(String partName, String? id) {
    final r = relationships(partName)[id];
    return r != null && r.external ? r.target : null;
  }

  String? related(String partName, String kind) {
    for (final r in relationships(partName).values) {
      if (r.isA(kind) && !r.external) return resolvePath(partName, r.target);
    }
    return null;
  }

  Uint8List? image(String partName, String? id) {
    final path = target(partName, id);
    if (path == null) return null;
    try {
      return part(path);
    } on OoxmlException {
      return null;
    }
  }

  FlowDocument readText() {
    if (kind != OoxmlKind.document) throw StateError('not a Word document');
    return DocxReader(this).read();
  }

  Workbook readSheets() {
    if (kind != OoxmlKind.workbook) throw StateError('not an Excel workbook');
    return XlsxReader(this).read();
  }

  Deck readSlides() {
    if (kind != OoxmlKind.presentation) throw StateError('not a PowerPoint presentation');
    return PptxReader(this).read();
  }
}

String resolvePath(String from, String target) {
  if (target.startsWith('/')) return Uri.decodeFull(target.substring(1));
  final slash = from.lastIndexOf('/');
  final parts = [if (slash > 0) ...from.substring(0, slash).split('/')];
  for (final p in Uri.decodeFull(target).split('/')) {
    if (p == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else if (p.isNotEmpty && p != '.') {
      parts.add(p);
    }
  }
  return parts.join('/');
}

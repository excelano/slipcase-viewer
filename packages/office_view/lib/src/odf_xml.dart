// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:xml/xml.dart';

abstract final class Ns {
  static const office = 'urn:oasis:names:tc:opendocument:xmlns:office:1.0';
  static const style = 'urn:oasis:names:tc:opendocument:xmlns:style:1.0';
  static const text = 'urn:oasis:names:tc:opendocument:xmlns:text:1.0';
  static const table = 'urn:oasis:names:tc:opendocument:xmlns:table:1.0';
  static const draw = 'urn:oasis:names:tc:opendocument:xmlns:drawing:1.0';
  static const fo = 'urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0';
  static const svg = 'urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0';
  static const xlink = 'http://www.w3.org/1999/xlink';
  static const dc = 'http://purl.org/dc/elements/1.1/';
  static const meta = 'urn:oasis:names:tc:opendocument:xmlns:meta:1.0';
  static const presentation = 'urn:oasis:names:tc:opendocument:xmlns:presentation:1.0';
  static const config = 'urn:oasis:names:tc:opendocument:xmlns:config:1.0';
  static const manifest = 'urn:oasis:names:tc:opendocument:xmlns:manifest:1.0';
}

extension OdfElement on XmlElement {
  bool isA(String ns, String local) => name.namespaceUri == ns && name.local == local;

  String? attr(String ns, String local) => getAttribute(local, namespaceUri: ns);

  XmlElement? child(String ns, String local) {
    for (final e in childElements) {
      if (e.isA(ns, local)) return e;
    }
    return null;
  }

  Iterable<XmlElement> childrenOf(String ns, String local) =>
      childElements.where((e) => e.isA(ns, local));

  Map<String, String> get attributeMap => {
    for (final a in attributes) '${_prefixOf(a.name.namespaceUri)}:${a.name.local}': a.value,
  };
}

String _prefixOf(String? uri) => switch (uri) {
  Ns.fo => 'fo',
  Ns.style => 'style',
  Ns.text => 'text',
  Ns.table => 'table',
  Ns.svg => 'svg',
  Ns.draw => 'draw',
  Ns.presentation => 'presentation',
  _ => '?',
};

// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:xml/xml.dart';

import 'odf_xml.dart';

enum MetaType { group, list, string, integer, float, boolean, date, dateTime, duration }

class MetaField {
  const MetaField(this.name, this.path, this.type, {this.value, this.children = const []});

  final String name;
  final String path;
  final MetaType type;
  final String? value;
  final List<MetaField> children;
}

class OdfMeta {
  const OdfMeta({
    required this.source,
    this.generator,
    this.dublinCore = const [],
    this.odf = const [],
    this.custom = const [],
  });

  factory OdfMeta.parse(String source) {
    final root = XmlDocument.parse(source).rootElement;
    final body = root.child(Ns.office, 'meta');
    if (body == null) return OdfMeta(source: source);
    String? generator;
    final dublin = <MetaField>[];
    final odf = <MetaField>[];
    final custom = <MetaField>[];
    final keywords = <String>[];
    var keywordsAt = -1;
    for (final e in body.childElements) {
      final text = e.innerText.trim();
      final ns = e.name.namespaceUri;
      final local = e.name.local;
      if (ns == Ns.dc) {
        if (text.isEmpty) continue;
        final type = local == 'date' ? _dateType(text) : MetaType.string;
        dublin.add(MetaField(local, 'dc:$local', type, value: text));
      } else if (ns == Ns.meta) {
        switch (local) {
          case 'generator':
            if (text.isNotEmpty) generator = text;
          case 'keyword':
            if (text.isEmpty) continue;
            if (keywordsAt < 0) keywordsAt = odf.length;
            keywords.add(text);
          case 'user-defined':
            final name = e.attr(Ns.meta, 'name');
            if (name == null || name.isEmpty) continue;
            final declared = e.attr(Ns.meta, 'value-type');
            custom.add(
              MetaField(
                name,
                'meta:user-defined[@meta:name="${name.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"]',
                _userType(declared, text),
                value: text,
              ),
            );
          case 'document-statistic':
            final stats = [
              for (final a in e.attributes)
                MetaField(
                  a.name.local,
                  'meta:document-statistic/@meta:${a.name.local}',
                  MetaType.integer,
                  value: a.value,
                ),
            ];
            if (stats.isNotEmpty) {
              odf.add(MetaField(local, 'meta:document-statistic', MetaType.group, children: stats));
            }
          case 'template' || 'auto-reload' || 'hyperlink-behaviour':
            final attrs = [
              for (final a in e.attributes)
                if (a.name.namespaceUri != 'http://www.w3.org/2000/xmlns/')
                  MetaField(
                    a.name.local,
                    'meta:$local/@${a.name.qualified}',
                    MetaType.string,
                    value: a.value,
                  ),
            ];
            if (attrs.isNotEmpty) {
              odf.add(MetaField(local, 'meta:$local', MetaType.group, children: attrs));
            }
          default:
            if (text.isEmpty) continue;
            odf.add(MetaField(local, 'meta:$local', _odfType(local, text), value: text));
        }
      }
    }
    if (keywords.isNotEmpty) {
      odf.insert(
        keywordsAt,
        MetaField(
          'keyword',
          'meta:keyword',
          MetaType.list,
          children: [
            for (var i = 0; i < keywords.length; i++)
              MetaField('[$i]', 'meta:keyword[$i]', MetaType.string, value: keywords[i]),
          ],
        ),
      );
    }
    return OdfMeta(
      source: source,
      generator: generator,
      dublinCore: dublin,
      odf: odf,
      custom: custom,
    );
  }

  final String source;
  final String? generator;
  final List<MetaField> dublinCore;
  final List<MetaField> odf;
  final List<MetaField> custom;

  String get indentedSource {
    try {
      return XmlDocument.parse(source).toXmlString(pretty: true, indent: '  ');
    } on XmlException {
      return source;
    }
  }

  bool get isEmpty => generator == null && dublinCore.isEmpty && odf.isEmpty && custom.isEmpty;
}

MetaType _dateType(String value) => value.contains('T') ? MetaType.dateTime : MetaType.date;

MetaType _odfType(String local, String value) => switch (local) {
  'creation-date' || 'print-date' => _dateType(value),
  'editing-cycles' => MetaType.integer,
  'editing-duration' => MetaType.duration,
  _ => MetaType.string,
};

MetaType _userType(String? declared, String value) => switch (declared) {
  'float' || 'percentage' || 'currency' => MetaType.float,
  'boolean' => MetaType.boolean,
  'date' => _dateType(value),
  'time' => MetaType.duration,
  _ => MetaType.string,
};

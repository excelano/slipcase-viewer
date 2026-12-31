// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:office_view/office_view.dart';
import 'package:toml/toml.dart';

enum ValueType { table, array, string, integer, float, boolean, dateTime, date, time, duration }

class MetadataNode {
  MetadataNode({
    required this.label,
    required this.path,
    required this.type,
    this.value,
    this.children = const [],
  });

  final String label;

  final String path;

  final ValueType type;

  final String? value;

  final List<MetadataNode> children;

  bool get isLeaf => type != ValueType.table && type != ValueType.array;

  bool matches(String query) {
    final q = query.toLowerCase();
    return label.toLowerCase().contains(q) ||
        (value?.toLowerCase().contains(q) ?? false) ||
        children.any((c) => c.matches(q));
  }
}

class MetadataSection {
  const MetadataSection(this.nodes, {this.title, this.subtitle});

  final List<MetadataNode> nodes;
  final String? title;
  final String? subtitle;
}

MetadataNode metaNode(MetaField field) => MetadataNode(
  label: field.name,
  path: field.path,
  type: switch (field.type) {
    MetaType.group => ValueType.table,
    MetaType.list => ValueType.array,
    MetaType.string => ValueType.string,
    MetaType.integer => ValueType.integer,
    MetaType.float => ValueType.float,
    MetaType.boolean => ValueType.boolean,
    MetaType.date => ValueType.date,
    MetaType.dateTime => ValueType.dateTime,
    MetaType.duration => ValueType.duration,
  },
  value: field.value,
  children: [for (final c in field.children) metaNode(c)],
);

String generatorLabel(String generator) =>
    generator.split(r'$').first.trim().replaceFirst('/', ' ');

class Profile {
  Profile(this.uri, this.version, this.node);

  final String uri;
  final String? version;
  final MetadataNode node;

  static const _known = {
    'https://slipcaseformat.org/profiles/records': 'Slipcase Records Profile',
    'https://slipcaseformat.org/profiles/dublin': 'Slipcase Dublin Profile',
  };

  String get title => _known[uri] ?? node.label;

  Iterable<MetadataNode> get fields =>
      node.children.where((c) => c.label != 'profile' && c.label != 'profile_version');
}

class FlyleafOutline {
  FlyleafOutline._(this.general, this.profiles);

  factory FlyleafOutline.of(Map<String, dynamic> document) {
    final general = <MetadataNode>[];
    final profiles = <Profile>[];
    document.forEach((key, value) {
      if (key == 'slipcase_version') return;
      if (key == 'content' && value is Map) {
        final rest = Map<String, dynamic>.of(value.cast<String, dynamic>())..remove('file');
        if (rest.isNotEmpty) general.add(node(key, quoteKey(key), rest));
        return;
      }
      final n = node(key, quoteKey(key), value);
      final uri = value is Map ? value['profile'] : null;
      if (uri is String) {
        final version = value['profile_version'];
        profiles.add(Profile(uri, version?.toString(), n));
      } else {
        general.add(n);
      }
    });
    return FlyleafOutline._(general, profiles);
  }

  final List<MetadataNode> general;
  final List<Profile> profiles;

  static MetadataNode node(String label, String path, Object? value) {
    if (value is Map) {
      return MetadataNode(
        label: label,
        path: path,
        type: ValueType.table,
        children: [
          for (final e in value.entries)
            node(e.key.toString(), '$path.${quoteKey(e.key.toString())}', e.value),
        ],
      );
    }
    if (value is List) {
      return MetadataNode(
        label: label,
        path: path,
        type: ValueType.array,
        children: [for (var i = 0; i < value.length; i++) node('[$i]', '$path[$i]', value[i])],
      );
    }
    return MetadataNode(label: label, path: path, type: typeOf(value), value: '$value');
  }

  static ValueType typeOf(Object? value) => switch (value) {
    String() => ValueType.string,
    int() => ValueType.integer,
    double() => ValueType.float,
    bool() => ValueType.boolean,
    TomlOffsetDateTime() || TomlLocalDateTime() => ValueType.dateTime,
    TomlLocalDate() => ValueType.date,
    TomlLocalTime() => ValueType.time,
    _ => ValueType.string,
  };
}

List<MetadataNode> tomlNodes(Map<String, dynamic> document) => [
  for (final e in document.entries) FlyleafOutline.node(e.key, quoteKey(e.key), e.value),
];

final _bareKey = RegExp(r'^[A-Za-z0-9_-]+$');

String quoteKey(String key) {
  if (_bareKey.hasMatch(key)) return key;
  final escaped = key.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
  return '"$escaped"';
}

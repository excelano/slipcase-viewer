// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:xml/xml.dart';

import '../odf_xml.dart';
import 'model.dart';

class StyleDef {
  StyleDef(XmlElement e)
    : family = e.attr(Ns.style, 'family') ?? '',
      parent = e.attr(Ns.style, 'parent-style-name'),
      listStyle = e.attr(Ns.style, 'list-style-name'),
      masterPage = e.attr(Ns.style, 'master-page-name'),
      text = _props(e, 'text-properties'),
      paragraph = _props(e, 'paragraph-properties'),
      cell = _props(e, 'table-cell-properties'),
      column = _props(e, 'table-column-properties'),
      row = _props(e, 'table-row-properties'),
      table = _props(e, 'table-properties'),
      graphic = _props(e, 'graphic-properties'),
      drawingPage = _props(e, 'drawing-page-properties');

  final String family;
  final String? parent;
  final String? listStyle;
  final String? masterPage;
  final Map<String, String> text;
  final Map<String, String> paragraph;
  final Map<String, String> cell;
  final Map<String, String> column;
  final Map<String, String> row;
  final Map<String, String> table;
  final Map<String, String> graphic;
  final Map<String, String> drawingPage;

  static Map<String, String> _props(XmlElement e, String local) =>
      e.child(Ns.style, local)?.attributeMap ?? const {};
}

class FontFace {
  const FontFace(this.family, this.kind);

  final String family;
  final FontKind kind;
}

class ListLevel {
  const ListLevel({
    required this.bullet,
    this.bulletChar = '•',
    this.numFormat = '1',
    this.prefix = '',
    this.suffix = '',
    this.displayLevels = 1,
    this.startValue = 1,
    this.labelStart = 0,
    this.textStart = 0,
    this.text = const {},
    this.textStyle,
  });

  final bool bullet;
  final String bulletChar;
  final String numFormat;
  final String prefix;
  final String suffix;
  final int displayLevels;
  final int startValue;
  final double labelStart;
  final double textStart;
  final Map<String, String> text;
  final String? textStyle;
}

class Styles {
  Styles(XmlDocument content, XmlDocument? styles) {
    for (final doc in [?styles, content]) {
      final decls = doc.rootElement.child(Ns.office, 'font-face-decls');
      for (final f in decls?.childrenOf(Ns.style, 'font-face') ?? const <XmlElement>[]) {
        final name = f.attr(Ns.style, 'name');
        if (name == null) continue;
        final family = _unquote(f.attr(Ns.svg, 'font-family') ?? name);
        _fonts[name] = FontFace(
          family,
          guessKind(family, f.attr(Ns.style, 'font-family-generic'), f.attr(Ns.style, 'font-pitch')),
        );
      }
    }
    final common = styles?.rootElement.child(Ns.office, 'styles');
    if (common != null) _collect(common, _common);
    final auto = content.rootElement.child(Ns.office, 'automatic-styles');
    if (auto != null) _collect(auto, _automatic);
    final master = styles?.rootElement.child(Ns.office, 'master-styles');
    final layouts = <String, XmlElement>{};
    for (final e in styles?.rootElement.child(Ns.office, 'automatic-styles')?.childElements ??
        const <XmlElement>[]) {
      if (e.isA(Ns.style, 'page-layout')) layouts[e.attr(Ns.style, 'name') ?? ''] = e;
    }
    for (final m in master?.childrenOf(Ns.style, 'master-page') ?? const <XmlElement>[]) {
      final layout = layouts[m.attr(Ns.style, 'page-layout-name')];
      final props = layout?.child(Ns.style, 'page-layout-properties');
      if (props == null) continue;
      _pageWidths[m.attr(Ns.style, 'name') ?? ''] = _textWidth(props);
    }
  }

  final _fonts = <String, FontFace>{};
  final _common = <String, StyleDef>{};
  final _automatic = <String, StyleDef>{};
  final _defaults = <String, StyleDef>{};
  final _lists = <String, Map<int, ListLevel>>{};
  final _pageWidths = <String, double?>{};
  Map<int, ListLevel> outline = const {};

  void _collect(XmlElement container, Map<String, StyleDef> into) {
    for (final e in container.childElements) {
      if (e.isA(Ns.style, 'style')) {
        final name = e.attr(Ns.style, 'name');
        if (name != null) into['${e.attr(Ns.style, 'family')}:$name'] = StyleDef(e);
      } else if (e.isA(Ns.style, 'default-style')) {
        final def = StyleDef(e);
        _defaults[def.family] = def;
      } else if (e.isA(Ns.text, 'list-style')) {
        final name = e.attr(Ns.style, 'name');
        if (name != null) _lists[name] = _levels(e);
      } else if (e.isA(Ns.text, 'outline-style')) {
        outline = _levels(e);
      }
    }
  }

  StyleDef? find(String family, String? name) =>
      name == null ? null : _automatic['$family:$name'] ?? _common['$family:$name'];

  List<StyleDef> chain(String family, String? name, {String? defaults}) {
    final out = <StyleDef>[];
    final seen = <String>{};
    var current = find(family, name);
    while (current != null && out.length < 32) {
      out.add(current);
      final parent = current.parent;
      if (parent == null || !seen.add(parent)) break;
      current = _common['$family:$parent'] ?? _automatic['$family:$parent'];
    }
    final fallback = _defaults[defaults ?? family];
    return [?fallback, ...out.reversed];
  }

  String? listStyleOf(String family, String? name) {
    for (final s in chain(family, name).reversed) {
      if (s.listStyle case final l? when l.isNotEmpty) return l;
    }
    return null;
  }

  String? masterPageOf(String? name) {
    final s = find('paragraph', name) ?? find('table', name);
    final m = s?.masterPage;
    return m == null || m.isEmpty ? null : m;
  }

  double? textWidth(String? masterPage) {
    if (masterPage != null && _pageWidths.containsKey(masterPage)) return _pageWidths[masterPage];
    if (_pageWidths.containsKey('Standard')) return _pageWidths['Standard'];
    return _pageWidths.values.firstOrNull;
  }

  Map<int, ListLevel>? listStyle(String? name) => name == null ? null : _lists[name];

  TextFormat paragraphText(String? styleName, TextFormat base) =>
      textFormat('paragraph', styleName, base);

  TextFormat textFormat(String family, String? styleName, TextFormat base) {
    var f = base;
    for (final s in chain(family, styleName)) {
      f = applyText(f, s.text);
    }
    return f;
  }

  ParagraphFormat paragraphFormat(String? styleName, TextFormat text, {ParagraphFormat from = const ParagraphFormat()}) {
    var p = from;
    for (final s in chain('paragraph', styleName)) {
      p = applyParagraph(p, s.paragraph, text.size);
    }
    return p;
  }

  Map<String, String> merged(
    String family,
    String? styleName,
    Map<String, String> Function(StyleDef) pick,
  ) => {for (final s in chain(family, styleName)) ...pick(s)};

  TextFormat applyText(TextFormat f, Map<String, String> p) {
    if (p.isEmpty) return f;
    var out = f;
    final fontName = p['style:font-name'];
    final face = fontName == null ? null : _fonts[fontName];
    if (face != null) {
      out = out.copyWith(family: face.family, kind: face.kind);
    } else if (p['fo:font-family'] case final family?) {
      final name = _unquote(family.split(',').first);
      out = out.copyWith(
        family: name,
        kind: guessKind(name, p['style:font-family-generic'], p['style:font-pitch']),
      );
    }
    if (p['fo:font-size'] case final size?) {
      final s = size.trim();
      if (s.endsWith('%')) {
        final pct = double.tryParse(s.substring(0, s.length - 1));
        if (pct != null) out = out.copyWith(size: f.size * pct / 100);
      } else if (lengthPx(s) case final px? when px > 0) {
        out = out.copyWith(size: px * 0.75);
      }
    }
    if (p['fo:font-weight'] case final w?) {
      out = out.copyWith(bold: w == 'bold' || (int.tryParse(w) ?? 400) >= 600);
    }
    if (p['fo:font-style'] case final s?) out = out.copyWith(italic: s != 'normal');
    if (p['style:text-underline-style'] case final u?) out = out.copyWith(underline: u != 'none');
    if (p['style:text-line-through-style'] case final l?) out = out.copyWith(strike: l != 'none');
    if (p['style:use-window-font-color'] == 'true') {
      out = out.copyWith(color: () => null);
    } else if (p['fo:color'] case final c?) {
      out = out.copyWith(color: () => parseColor(c));
    }
    if (p['fo:background-color'] case final c?) out = out.copyWith(background: () => parseColor(c));
    if (p['style:text-position'] case final pos?) {
      final first = pos.trim().split(RegExp(r'\s+')).first;
      final value = first == 'super'
          ? 1
          : first == 'sub'
          ? -1
          : double.tryParse(first.replaceAll('%', '')) ?? 0;
      out = out.copyWith(
        shift: value > 0
            ? Shift.superscript
            : value < 0
            ? Shift.subscript
            : Shift.none,
      );
    }
    if (p['fo:text-transform'] case final t?) out = out.copyWith(uppercase: t == 'uppercase');
    return out;
  }

  ParagraphFormat applyParagraph(ParagraphFormat f, Map<String, String> p, double sizePt) {
    if (p.isEmpty) return f;
    var out = f;
    if (p['fo:text-align'] case final a?) {
      out = out.copyWith(
        align: switch (a) {
          'end' => HorizontalAlign.end,
          'left' => HorizontalAlign.left,
          'right' => HorizontalAlign.right,
          'center' => HorizontalAlign.center,
          'justify' => HorizontalAlign.justify,
          _ => HorizontalAlign.start,
        },
      );
    }
    double? len(String key) => lengthPx(p[key]);
    out = out.copyWith(
      marginLeft: len('fo:margin-left'),
      marginRight: len('fo:margin-right'),
      marginTop: len('fo:margin-top'),
      marginBottom: len('fo:margin-bottom'),
      indent: len('fo:text-indent'),
    );
    if (p['fo:line-height'] case final h?) {
      final v = h.trim();
      if (v == 'normal') {
        out = out.copyWith(lineHeight: () => null);
      } else if (v.endsWith('%')) {
        final pct = double.tryParse(v.substring(0, v.length - 1));
        if (pct != null) out = out.copyWith(lineHeight: () => pct / 100 * 1.17);
      } else if (lengthPx(v) case final px?) {
        out = out.copyWith(lineHeight: () => px / (sizePt / 0.75));
      }
    }
    if (p['fo:background-color'] case final c?) out = out.copyWith(background: () => parseColor(c));
    if (p['fo:break-before'] case final b?) out = out.copyWith(breakBefore: b == 'page');
    if (p['fo:break-after'] case final b?) out = out.copyWith(breakAfter: b == 'page');
    if (p['style:writing-mode'] case final m?) out = out.copyWith(rtl: m.startsWith('rl'));
    return out;
  }

  Map<int, ListLevel> _levels(XmlElement listStyle) {
    final out = <int, ListLevel>{};
    for (final e in listStyle.childElements) {
      final level = int.tryParse(e.attr(Ns.text, 'level') ?? '') ?? 0;
      if (level < 1) continue;
      final bullet = e.isA(Ns.text, 'list-level-style-bullet');
      final number = e.isA(Ns.text, 'list-level-style-number') || e.isA(Ns.text, 'outline-level-style');
      if (!bullet && !number && !e.isA(Ns.text, 'list-level-style-image')) continue;
      final props = e.child(Ns.style, 'list-level-properties');
      double labelStart = 0;
      double textStart = 0;
      final alignment = props?.child(Ns.style, 'list-level-label-alignment');
      if (props?.attr(Ns.text, 'list-level-position-and-space-mode') == 'label-alignment' &&
          alignment != null) {
        textStart = lengthPx(alignment.attr(Ns.fo, 'margin-left')) ?? 0;
        labelStart = textStart + (lengthPx(alignment.attr(Ns.fo, 'text-indent')) ?? 0);
      } else {
        labelStart = lengthPx(props?.attr(Ns.text, 'space-before')) ?? 0;
        textStart = labelStart + (lengthPx(props?.attr(Ns.text, 'min-label-width')) ?? 0);
      }
      out[level] = ListLevel(
        bullet: bullet || !number,
        bulletChar: bullet ? _bulletChar(e.attr(Ns.text, 'bullet-char')) : '•',
        numFormat: e.attr(Ns.style, 'num-format') ?? (number ? '1' : ''),
        prefix: e.attr(Ns.style, 'num-prefix') ?? '',
        suffix: e.attr(Ns.style, 'num-suffix') ?? '',
        displayLevels: int.tryParse(e.attr(Ns.text, 'display-levels') ?? '') ?? 1,
        startValue: int.tryParse(e.attr(Ns.text, 'start-value') ?? '') ?? 1,
        labelStart: labelStart,
        textStart: textStart,
        text: e.child(Ns.style, 'text-properties')?.attributeMap ?? const {},
        textStyle: e.attr(Ns.text, 'style-name'),
      );
    }
    return out;
  }

  static double? _textWidth(XmlElement props) {
    final width = lengthPx(props.attr(Ns.fo, 'page-width'));
    if (width == null) return null;
    return width -
        (lengthPx(props.attr(Ns.fo, 'margin-left')) ?? 0) -
        (lengthPx(props.attr(Ns.fo, 'margin-right')) ?? 0);
  }
}

String _bulletChar(String? c) {
  if (c == null || c.isEmpty) return '•';
  final rune = c.runes.first;
  if (rune >= 0xE000 && rune <= 0xF8FF) return '•';
  return String.fromCharCode(rune);
}

String _unquote(String s) {
  final t = s.trim();
  if (t.length >= 2 && (t[0] == "'" || t[0] == '"') && t[t.length - 1] == t[0]) {
    return t.substring(1, t.length - 1);
  }
  return t;
}

final _length = RegExp(r'^(-?[0-9]*\.?[0-9]+)\s*(cm|mm|in|inch|pt|pc|px)$');

double? lengthPx(String? value) {
  if (value == null) return null;
  final m = _length.firstMatch(value.trim());
  if (m == null) return null;
  final n = double.parse(m.group(1)!);
  return switch (m.group(2)) {
    'cm' => n * 96 / 2.54,
    'mm' => n * 96 / 25.4,
    'in' || 'inch' => n * 96,
    'pt' => n * 96 / 72,
    'pc' => n * 16,
    _ => n,
  };
}

int? parseColor(String value) {
  final v = value.trim();
  if (!v.startsWith('#') || v.length != 7) return null;
  final rgb = int.tryParse(v.substring(1), radix: 16);
  return rgb == null ? null : 0xFF000000 | rgb;
}

const _serifNames = [
  'times', 'georgia', 'garamond', 'cambria', 'caladea', 'book', 'palatino', 'baskerville',
  'minion', 'charter', 'roman', 'bodoni', 'didot', 'century', 'perpetua', 'constantia',
];
const _monoNames = ['mono', 'courier', 'consol', 'code', 'menlo', 'typewriter', 'fixed'];

FontKind guessKind(String family, String? generic, String? pitch) {
  final lower = family.toLowerCase();
  if (_monoNames.any(lower.contains)) return FontKind.mono;
  if (lower.contains('sans')) return FontKind.sans;
  switch (generic) {
    case 'roman':
      return FontKind.serif;
    case 'swiss':
      return FontKind.sans;
    case 'modern':
      return FontKind.mono;
  }
  if (pitch == 'fixed') return FontKind.mono;
  final name = family.toLowerCase();
  if (_monoNames.any(name.contains)) return FontKind.mono;
  if (name.contains('sans')) return FontKind.sans;
  if (name.contains('serif') || _serifNames.any(name.contains)) return FontKind.serif;
  return FontKind.sans;
}

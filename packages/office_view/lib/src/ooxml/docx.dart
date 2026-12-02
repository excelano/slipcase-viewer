// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;

import 'package:xml/xml.dart';

import '../text/model.dart';
import '../text/numbering.dart';
import '../text/styles.dart' show guessKind, lengthPx;
import 'package.dart';
import 'xml.dart';

typedef _Props = Map<String, String>;

const _maxDepth = 64;
const _normalLine = 1.17;
final _hyperlinkField = RegExp(r'^\s*HYPERLINK\s+"([^"]+)"');
final _headingName = RegExp(r'^heading (\d)$', caseSensitive: false);

const _highlights = {
  'black': 0x000000, 'blue': 0x0000FF, 'cyan': 0x00FFFF, 'green': 0x00FF00, 'magenta': 0xFF00FF,
  'red': 0xFF0000, 'yellow': 0xFFFF00, 'white': 0xFFFFFF, 'darkBlue': 0x000080, 'darkCyan': 0x008080,
  'darkGreen': 0x008000, 'darkMagenta': 0x800080, 'darkRed': 0x800000, 'darkYellow': 0x808000,
  'darkGray': 0x808080, 'lightGray': 0xC0C0C0,
};

const _symbols = {
  0xB7: '•', 0xA7: '▪', 0x6E: '■', 0x71: '❑', 0x75: '◆', 0x76: '❖', 0xD8: '➢', 0xFC: '✓',
  0xA8: '◦', 0x6F: '○', 0x9F: '•', 0xE0: '→', 0xE8: '➔', 0x3E: '›',
};

String symbol(String text) => String.fromCharCodes([
  for (final c in text.runes) c >= 0xF000 && c <= 0xF0FF ? (_symbols[c - 0xF000] ?? '•').runes.first : c,
]);

double twips(String? value) {
  if (value == null) return 0;
  final n = double.tryParse(value);
  return n == null ? (lengthPx(value) ?? 0) : n / twipsPerPixel;
}

typedef _Layer = ({_Props paragraph, _Props run});

class _Line {
  final inlines = <Inline>[];
  final extras = <Block>[];
  bool breakBefore = false;
  bool breakAfter = false;

  bool get isEmpty => inlines.isEmpty;

  void add(String text, TextFormat format, String? link) {
    if (text.isEmpty) return;
    final last = inlines.lastOrNull;
    if (last is TextRun && identical(last.format, format) && last.link == link) {
      inlines[inlines.length - 1] = TextRun(last.text + text, format, link: link);
    } else {
      inlines.add(TextRun(text, format, link: link));
    }
  }
}

class _Field {
  final instruction = StringBuffer();
  bool separated = false;

  String? get link => separated ? _hyperlinkField.firstMatch(instruction.toString())?.group(1) : null;
}

class _Level {
  _Level(XmlElement l)
    : start = int.tryParse(l.ox(Ox.w, 'start')?.wVal ?? '') ?? 1,
      format = l.ox(Ox.w, 'numFmt')?.wVal ?? 'decimal',
      text = l.ox(Ox.w, 'lvlText')?.wVal ?? '',
      restart = int.tryParse(l.ox(Ox.w, 'lvlRestart')?.wVal ?? ''),
      legal = l.ox(Ox.w, 'isLgl') != null,
      paragraph = l.ox(Ox.w, 'pPr'),
      run = l.ox(Ox.w, 'rPr');

  final int start;
  final String format;
  final String text;
  final int? restart;
  final bool legal;
  final XmlElement? paragraph;
  final XmlElement? run;
}

class _Num {
  _Num(this.abstract, this.overrides, this.starts);

  final String abstract;
  final Map<int, _Level> overrides;
  final Map<int, int> starts;
}

class _Numbering {
  _Numbering(XmlDocument? doc, this._styles) {
    if (doc == null) return;
    for (final a in doc.rootElement.oxAll(Ox.w, 'abstractNum')) {
      final id = a.oxAttr(Ox.w, 'abstractNumId') ?? '';
      _abstracts[id] = {
        for (final l in a.oxAll(Ox.w, 'lvl')) int.tryParse(l.oxAttr(Ox.w, 'ilvl') ?? '') ?? 0: _Level(l),
      };
      final link = a.ox(Ox.w, 'numStyleLink')?.wVal;
      if (link != null) _links[id] = link;
    }
    for (final n in doc.rootElement.oxAll(Ox.w, 'num')) {
      final overrides = <int, _Level>{};
      final starts = <int, int>{};
      for (final o in n.oxAll(Ox.w, 'lvlOverride')) {
        final ilvl = int.tryParse(o.oxAttr(Ox.w, 'ilvl') ?? '') ?? 0;
        final start = int.tryParse(o.ox(Ox.w, 'startOverride')?.wVal ?? '');
        if (start != null) starts[ilvl] = start;
        final lvl = o.ox(Ox.w, 'lvl');
        if (lvl != null) overrides[ilvl] = _Level(lvl);
      }
      _nums[n.oxAttr(Ox.w, 'numId') ?? ''] = _Num(n.ox(Ox.w, 'abstractNumId')?.wVal ?? '', overrides, starts);
    }
  }

  final Map<String, XmlElement> _styles;
  final _abstracts = <String, Map<int, _Level>>{};
  final _links = <String, String>{};
  final _nums = <String, _Num>{};
  final _counters = <String, List<int?>>{};
  final _started = <String>{};

  String? _abstractOf(String numId, [int hops = 0]) {
    final abstract = _nums[numId]?.abstract;
    if (abstract == null) return null;
    final link = _links[abstract];
    if (link == null || hops > 4) return abstract;
    final linked = _styles[link]?.path(Ox.w, ['pPr', 'numPr', 'numId'])?.wVal;
    return linked == null || linked == numId ? abstract : _abstractOf(linked, hops + 1);
  }

  _Level? level(String? numId, int ilvl) {
    if (numId == null || numId == '0') return null;
    final num = _nums[numId];
    final abstract = _abstractOf(numId);
    if (num == null || abstract == null) return null;
    return num.overrides[ilvl] ?? _abstracts[abstract]?[ilvl];
  }

  String label(String numId, int ilvl) {
    final abstract = _abstractOf(numId) ?? '';
    final counters = _counters.putIfAbsent(abstract, () => List<int?>.filled(9, null));
    final num = _nums[numId];
    if (num != null && _started.add(numId)) {
      for (final MapEntry(:key, :value) in num.starts.entries) {
        if (key < 9) counters[key] = value - 1;
      }
    }
    final current = level(numId, ilvl);
    if (current == null) return '';
    counters[ilvl] = (counters[ilvl] ?? current.start - 1) + 1;
    for (var deeper = ilvl + 1; deeper < 9; deeper++) {
      final restart = level(numId, deeper)?.restart;
      if (restart == null || restart > ilvl) counters[deeper] = null;
    }
    if (current.format == 'bullet') return symbol(current.text);
    return current.text.replaceAllMapped(RegExp(r'%([1-9])'), (m) {
      final k = int.parse(m[1]!) - 1;
      final at = level(numId, k);
      final n = counters[k] ?? at?.start ?? 1;
      final format = current.legal && k < ilvl ? 'decimal' : (at?.format ?? 'decimal');
      return _number(n, format);
    });
  }

  static String _number(int n, String format) => switch (format) {
    'lowerLetter' => formatNumber(n, 'a'),
    'upperLetter' => formatNumber(n, 'A'),
    'lowerRoman' => formatNumber(n, 'i'),
    'upperRoman' => formatNumber(n, 'I'),
    'decimalZero' => '$n'.padLeft(2, '0'),
    'none' => '',
    _ => '$n',
  };
}

class DocxReader {
  DocxReader(this._package) : _part = _package.main;

  final OoxmlPackage _package;
  String _part;
  final _styles = <String, XmlElement>{};
  String? _defaultParagraph;
  String? _defaultTable;
  final _Props _runDefaults = {};
  final _Props _paragraphDefaults = {};
  String? _major;
  String? _minor;
  final _fontKinds = <String, FontKind>{};
  late final _Numbering _numbering;
  final _footnotes = <String, XmlElement>{};
  final _endnotes = <String, XmlElement>{};
  final _notes = <Note>[];
  int _footnoteCount = 0;
  int _endnoteCount = 0;
  final _fields = <_Field>[];
  final _formats = <Object, TextFormat>{};
  ({List<Block> list, String? style, bool contextual})? _previous;
  int _depth = 0;

  FlowDocument read() {
    final main = _package.main;
    final document = _package.xmlPart(main);
    final body = document?.rootElement.ox(Ox.w, 'body');
    if (body == null) throw const OoxmlException('the document body is missing');
    _readStyles(_xml(main, 'styles'));
    _readTheme(_xml(main, 'theme'));
    _readFonts(_xml(main, 'fontTable'));
    _numbering = _Numbering(_xml(main, 'numbering'), _styles);
    _readNotes(_xml(main, 'footnotes'), 'footnote', _footnotes);
    _readNotes(_xml(main, 'endnotes'), 'endnote', _endnotes);
    final blocks = _blocks(body, (paragraph: const {}, run: const {}));
    while (blocks.lastOrNull is PageBreak) {
      blocks.removeLast();
    }
    final section = body.descendantsOx(Ox.w, 'sectPr').firstOrNull;
    double? width;
    if (section != null) {
      final page = twips(section.ox(Ox.w, 'pgSz')?.oxAttr(Ox.w, 'w'));
      final margins = section.ox(Ox.w, 'pgMar');
      width = page - twips(margins?.oxAttr(Ox.w, 'left')) - twips(margins?.oxAttr(Ox.w, 'right'));
      if (width <= 0) width = null;
    }
    final base = {..._runDefaults};
    for (final s in _chain(_defaultParagraph)) {
      _absorb(base, s.ox(Ox.w, 'rPr'));
    }
    return FlowDocument(blocks, notes: _notes, textWidth: width, base: _format(base));
  }

  XmlDocument? _xml(String from, String kind) {
    final path = _package.related(from, kind);
    if (path == null) return null;
    try {
      return _package.xmlPart(path);
    } on OoxmlException {
      return null;
    }
  }

  void _readStyles(XmlDocument? doc) {
    if (doc == null) return;
    final root = doc.rootElement;
    final defaults = root.ox(Ox.w, 'docDefaults');
    _absorb(_runDefaults, defaults?.path(Ox.w, ['rPrDefault', 'rPr']));
    _absorb(_paragraphDefaults, defaults?.path(Ox.w, ['pPrDefault', 'pPr']));
    for (final s in root.oxAll(Ox.w, 'style')) {
      final id = s.oxAttr(Ox.w, 'styleId');
      if (id == null) continue;
      _styles[id] = s;
      if (onOff(s.oxAttr(Ox.w, 'default')) && s.oxAttr(Ox.w, 'default') != null) {
        switch (s.oxAttr(Ox.w, 'type')) {
          case 'paragraph':
            _defaultParagraph = id;
          case 'table':
            _defaultTable = id;
        }
      }
    }
  }

  void _readTheme(XmlDocument? doc) {
    final fonts = doc?.rootElement.path(Ox.a, ['themeElements', 'fontScheme']);
    _major = fonts?.path(Ox.a, ['majorFont', 'latin'])?.getAttribute('typeface');
    _minor = fonts?.path(Ox.a, ['minorFont', 'latin'])?.getAttribute('typeface');
  }

  void _readFonts(XmlDocument? doc) {
    if (doc == null) return;
    for (final f in doc.rootElement.oxAll(Ox.w, 'font')) {
      final name = f.oxAttr(Ox.w, 'name');
      if (name == null) continue;
      final generic = switch (f.ox(Ox.w, 'family')?.wVal) {
        'roman' => 'roman',
        'swiss' => 'swiss',
        'modern' => 'modern',
        _ => null,
      };
      _fontKinds[name] = guessKind(name, generic, f.ox(Ox.w, 'pitch')?.wVal);
    }
  }

  void _readNotes(XmlDocument? doc, String local, Map<String, XmlElement> into) {
    if (doc == null) return;
    for (final n in doc.rootElement.oxAll(Ox.w, local)) {
      final type = n.oxAttr(Ox.w, 'type');
      if (type == null || type == 'normal') into[n.oxAttr(Ox.w, 'id') ?? ''] = n;
    }
  }

  List<XmlElement> _chain(String? id) {
    final out = <XmlElement>[];
    final seen = <String>{};
    var at = id;
    while (at != null && seen.add(at) && out.length < 16) {
      final style = _styles[at];
      if (style == null) break;
      out.add(style);
      at = style.ox(Ox.w, 'basedOn')?.wVal;
    }
    return out.reversed.toList();
  }

  static void _absorb(_Props into, XmlElement? properties) {
    if (properties == null) return;
    for (final c in properties.childElements) {
      final local = c.name.local;
      switch (local) {
        case 'rPr' || 'sectPr' || 'pPrChange' || 'rPrChange' || 'tabs' || 'rStyle' || 'pStyle':
          continue;
        case 'numPr':
          for (final n in c.childElements) {
            into['numPr.${n.name.local}'] = n.wVal ?? '';
          }
          continue;
        case 'rFonts':
          if (c.oxAttr(Ox.w, 'ascii') != null && c.oxAttr(Ox.w, 'asciiTheme') == null) {
            into.remove('rFonts.asciiTheme');
          }
        case 'ind':
          if (c.oxAttr(Ox.w, 'firstLine') != null) into.remove('ind.hanging');
          if (c.oxAttr(Ox.w, 'hanging') != null) into.remove('ind.firstLine');
      }
      if (c.attributes.isEmpty) {
        into['$local.val'] = '1';
        continue;
      }
      for (final a in c.attributes) {
        final name = switch ((local, a.name.local)) {
          ('ind', 'start') => 'left',
          ('ind', 'end') => 'right',
          (_, final n) => n,
        };
        into['$local.$name'] = a.value;
      }
    }
  }

  static bool _flag(_Props p, String key) => p.containsKey('$key.val') && onOff(p['$key.val']);

  TextFormat _format(_Props p) {
    final family = switch (p['rFonts.asciiTheme']) {
      final String theme when theme.startsWith('major') => _major,
      final String theme when theme.startsWith('minor') => _minor,
      _ => null,
    } ?? p['rFonts.ascii'] ?? p['rFonts.hAnsi'];
    final shade = p['shd.fill'];
    final highlight = _highlights[p['highlight.val']];
    final position = double.tryParse(p['position.val'] ?? '') ?? 0;
    final aligned = switch (p['vertAlign.val']) {
      'superscript' => Shift.superscript,
      'subscript' => Shift.subscript,
      _ => null,
    };
    final shift = aligned ?? (position > 0 ? Shift.superscript : (position < 0 ? Shift.subscript : Shift.none));
    final size = (double.tryParse(p['sz.val'] ?? '') ?? 20) / 2;
    final format = TextFormat(
      family: family,
      kind: family == null ? FontKind.sans : (_fontKinds[family] ?? guessKind(family, null, null)),
      size: aligned == null && shift != Shift.none ? size / 0.7 : size,
      bold: _flag(p, 'b'),
      italic: _flag(p, 'i'),
      underline: p['u.val'] != null && p['u.val'] != 'none',
      strike: _flag(p, 'strike') || _flag(p, 'dstrike'),
      color: hexColor(p['color.val']),
      background: highlight != null ? 0xFF000000 | highlight : hexColor(shade),
      shift: shift,
      uppercase: _flag(p, 'caps') || _flag(p, 'smallCaps'),
    );
    final key = (
      format.family, format.kind, format.size, format.bold, format.italic, format.underline,
      format.strike, format.color, format.background, format.shift, format.uppercase,
    );
    return _formats.putIfAbsent(key, () => format);
  }

  ParagraphFormat _paragraphFormat(_Props p, double size) {
    final line = double.tryParse(p['spacing.line'] ?? '');
    final rule = p['spacing.lineRule'];
    final double? height = line == null
        ? null
        : switch (rule) {
            'exact' => line / 20 / size,
            'atLeast' => math.max(line / 20 / size, _normalLine),
            _ => line / 240 * _normalLine,
          };
    final first = p['ind.firstLine'];
    final hanging = p['ind.hanging'];
    return ParagraphFormat(
      align: switch (p['jc.val']) {
        'center' => HorizontalAlign.center,
        'right' || 'end' => HorizontalAlign.end,
        'both' || 'distribute' || 'thaiDistribute' => HorizontalAlign.justify,
        _ => HorizontalAlign.start,
      },
      marginLeft: twips(p['ind.left']),
      marginRight: twips(p['ind.right']),
      marginTop: twips(p['spacing.before']),
      marginBottom: twips(p['spacing.after']),
      indent: first != null ? twips(first) : -twips(hanging),
      lineHeight: height,
      background: hexColor(p['shd.fill']),
      breakBefore: _flag(p, 'pageBreakBefore'),
      rtl: _flag(p, 'bidi'),
    );
  }

  List<Block> _blocks(XmlElement parent, _Layer layer) {
    final out = <Block>[];
    if (_depth > _maxDepth) return out;
    _depth++;
    _blocksInto(parent, layer, out);
    _depth--;
    return out;
  }

  void _blocksInto(XmlElement parent, _Layer layer, List<Block> out) {
    for (final c in parent.unwrapped) {
      if (c.name.namespaceUri != Ox.w) continue;
      switch (c.name.local) {
        case 'p':
          _paragraph(c, layer, out);
        case 'tbl':
          if (_depth < _maxDepth) out.add(_table(c));
        case 'sdt':
          final content = c.ox(Ox.w, 'sdtContent');
          if (content != null) _blocksInto(content, layer, out);
        case 'customXml' || 'ins' || 'moveTo':
          _blocksInto(c, layer, out);
      }
    }
  }

  void _paragraph(XmlElement p, _Layer layer, List<Block> out) {
    final pPr = p.ox(Ox.w, 'pPr');
    final styleId = pPr?.ox(Ox.w, 'pStyle')?.wVal ?? _defaultParagraph;
    final chain = _chain(styleId);
    final tableOver = styleId == _defaultParagraph;
    final props = {..._paragraphDefaults, if (!tableOver) ...layer.paragraph};
    for (final s in chain) {
      _absorb(props, s.ox(Ox.w, 'pPr'));
    }
    if (tableOver) props.addAll(layer.paragraph);
    final probe = {...props};
    _absorb(probe, pPr);
    final numId = probe['numPr.numId'];
    final ilvl = int.tryParse(probe['numPr.ilvl'] ?? '') ?? 0;
    final level = _numbering.level(numId, ilvl.clamp(0, 8));
    if (level != null) {
      _absorb(props, level.paragraph);
      props.remove('numPr.numId');
    }
    _absorb(props, pPr);
    final run = {..._runDefaults, if (!tableOver) ...layer.run};
    for (final s in chain) {
      _absorb(run, s.ox(Ox.w, 'rPr'));
    }
    if (tableOver) run.addAll(layer.run);
    final mark = {...run};
    _absorb(mark, pPr?.ox(Ox.w, 'rPr'));
    final base = _format(run);
    var format = _paragraphFormat(props, base.size);
    ListMarker? marker;
    if (level != null) {
      final markerRun = {...mark};
      _absorb(markerRun, level.run);
      final left = format.marginLeft;
      final hanging = math.max(0.0, -format.indent);
      marker = ListMarker(
        _numbering.label(numId!, ilvl.clamp(0, 8)),
        _format(markerRun),
        start: math.max(0, left - hanging),
        width: hanging,
      );
      format = format.copyWith(indent: 0);
    }
    var heading = int.tryParse(props['outlineLvl.val'] ?? '');
    heading = heading != null && heading < 9 ? heading + 1 : null;
    if (heading == null) {
      for (final s in chain.reversed) {
        final match = _headingName.firstMatch(s.ox(Ox.w, 'name')?.wVal ?? '');
        if (match != null) {
          heading = int.parse(match[1]!);
          break;
        }
      }
    }
    final line = _Line();
    _inline(p, run, null, line);
    final contextual = _flag(props, 'contextualSpacing');
    final previous = _previous;
    if (previous != null && identical(previous.list, out) && previous.style == styleId && out.lastOrNull is ParagraphBlock) {
      if (contextual) format = format.copyWith(marginTop: 0);
      if (previous.contextual) {
        final last = out.last as ParagraphBlock;
        out[out.length - 1] = ParagraphBlock(
          last.inlines,
          last.format.copyWith(marginBottom: 0),
          last.base,
          heading: last.heading,
          marker: last.marker,
        );
      }
    }
    if ((format.breakBefore || line.breakBefore) && out.isNotEmpty && out.last is! PageBreak) {
      out.add(const PageBreak());
    }
    final hidden = _flag(mark, 'vanish') && line.isEmpty && line.extras.isEmpty;
    if (!hidden && !(line.isEmpty && line.extras.isNotEmpty && marker == null)) {
      out.add(ParagraphBlock(line.inlines, format, base, heading: heading, marker: marker));
      _previous = (list: out, style: styleId, contextual: contextual);
    }
    out.addAll(line.extras);
    final section = pPr?.ox(Ox.w, 'sectPr');
    final sectionBreak = section != null && section.ox(Ox.w, 'type')?.wVal != 'continuous';
    if (line.breakAfter || sectionBreak) out.add(const PageBreak());
  }

  String? get _fieldLink {
    for (final f in _fields.reversed) {
      final link = f.link;
      if (link != null) return link;
    }
    return null;
  }

  bool get _inContents => _fields.any((f) => f.separated && f.instruction.toString().trimLeft().startsWith('TOC'));

  void _inline(XmlElement parent, _Props run, String? link, _Line line) {
    for (final c in parent.unwrapped) {
      final ns = c.name.namespaceUri;
      if (ns == Ox.m && (c.name.local == 'oMath' || c.name.local == 'oMathPara')) {
        final text = c.descendantsOx(Ox.m, 't').map((t) => t.innerText).join();
        line.add(text, _format({...run, 'i.val': '1'}), link);
        continue;
      }
      if (ns != Ox.w) continue;
      switch (c.name.local) {
        case 'r':
          _run(c, run, link, line);
        case 'hyperlink':
          _inline(c, run, _package.link(_part, c.oxAttr(Ox.r, 'id')) ?? link, line);
        case 'fldSimple':
          final url = _hyperlinkField.firstMatch(c.oxAttr(Ox.w, 'instr') ?? '')?.group(1);
          _inline(c, run, url ?? link, line);
        case 'sdt':
          final content = c.ox(Ox.w, 'sdtContent');
          if (content != null) _inline(content, run, link, line);
        case 'smartTag' || 'customXml' || 'ins' || 'moveTo' || 'dir' || 'bdo':
          _inline(c, run, link, line);
      }
    }
  }

  void _run(XmlElement r, _Props paragraphRun, String? link, _Line line) {
    final rPr = r.ox(Ox.w, 'rPr');
    final props = {...paragraphRun};
    final style = rPr?.ox(Ox.w, 'rStyle')?.wVal;
    if (!(style == 'Hyperlink' && _inContents)) {
      for (final s in _chain(style)) {
        _absorb(props, s.ox(Ox.w, 'rPr'));
      }
    }
    _absorb(props, rPr);
    if (_flag(props, 'vanish')) return;
    final format = _format(props);
    for (final c in r.unwrapped) {
      if (c.name.namespaceUri != Ox.w) continue;
      final at = link ?? _fieldLink;
      switch (c.name.local) {
        case 't':
          line.add(c.innerText, format, at);
        case 'tab':
          line.add('\t', format, at);
        case 'br':
          if (c.oxAttr(Ox.w, 'type') == 'page') {
            if (line.isEmpty) {
              line.breakBefore = true;
            } else {
              line.breakAfter = true;
            }
          } else if (c.oxAttr(Ox.w, 'type') != 'column') {
            line.add('\n', format, at);
          }
        case 'cr':
          line.add('\n', format, at);
        case 'noBreakHyphen':
          line.add('‑', format, at);
        case 'softHyphen':
          line.add('­', format, at);
        case 'sym':
          final code = int.tryParse(c.oxAttr(Ox.w, 'char') ?? '', radix: 16);
          if (code != null) line.add(symbol(String.fromCharCode(code < 0x100 ? code + 0xF000 : code)), format, at);
        case 'fldChar':
          switch (c.oxAttr(Ox.w, 'fldCharType')) {
            case 'begin':
              _fields.add(_Field());
            case 'separate':
              _fields.lastOrNull?.separated = true;
            case 'end':
              if (_fields.isNotEmpty) _fields.removeLast();
          }
        case 'instrText':
          _fields.lastOrNull?.instruction.write(c.innerText);
        case 'drawing':
          _drawing(c, line);
        case 'pict' || 'object':
          _vml(c, line);
        case 'footnoteReference':
          _note(c, format, line, endnote: false);
        case 'endnoteReference':
          _note(c, format, line, endnote: true);
      }
    }
  }

  void _note(XmlElement reference, TextFormat format, _Line line, {required bool endnote}) {
    final body = (endnote ? _endnotes : _footnotes)[reference.oxAttr(Ox.w, 'id')];
    if (body == null) return;
    final citation = endnote ? formatNumber(++_endnoteCount, 'i') : '${++_footnoteCount}';
    line.inlines.add(NoteRef(citation, format));
    final part = _part;
    _part = _package.related(_package.main, endnote ? 'endnotes' : 'footnotes') ?? part;
    final fields = [..._fields];
    _fields.clear();
    _notes.add(Note(citation, _blocks(body, (paragraph: const {}, run: const {}))));
    _fields.addAll(fields);
    _part = part;
  }

  void _drawing(XmlElement drawing, _Line line) {
    for (final shape in drawing.childElements) {
      final inline = shape.isOx(Ox.wp, 'inline');
      if (!inline && !shape.isOx(Ox.wp, 'anchor')) continue;
      final extent = shape.ox(Ox.wp, 'extent');
      final width = (double.tryParse(extent?.getAttribute('cx') ?? '') ?? 0) / emuPerPixel;
      final height = (double.tryParse(extent?.getAttribute('cy') ?? '') ?? 0) / emuPerPixel;
      final info = shape.ox(Ox.wp, 'docPr');
      final description = [info?.getAttribute('descr'), info?.getAttribute('title')]
          .firstWhere((d) => d != null && d.trim().isNotEmpty, orElse: () => null);
      final data = shape.path(Ox.a, ['graphic', 'graphicData']);
      if (data == null) continue;
      final boxes = data.descendantsOx(Ox.w, 'txbxContent').toList();
      final blip = data.descendantsOx(Ox.a, 'blip').firstOrNull;
      if (blip == null && boxes.isNotEmpty) {
        for (final box in boxes) {
          line.extras.add(BoxBlock(_blocks(box, (paragraph: const {}, run: const {})), width: width > 0 ? width : null));
        }
        continue;
      }
      final uri = data.getAttribute('uri') ?? '';
      final picture = Picture(
        bytes: blip == null ? null : _package.image(_part, blip.oxAttr(Ox.r, 'embed')),
        width: width > 0 ? width : null,
        height: height > 0 ? height : null,
        description: description ??
            (uri.endsWith('/chart') ? 'Chart' : (uri.endsWith('/diagram') ? 'SmartArt graphic' : null)),
      );
      if (inline) {
        line.inlines.add(InlineImage(picture));
      } else {
        final align = switch (shape.path(Ox.wp, ['positionH', 'align'])?.innerText) {
          'center' => HorizontalAlign.center,
          'right' || 'outside' => HorizontalAlign.right,
          _ => HorizontalAlign.left,
        };
        line.extras.add(PictureBlock(picture, align: align));
      }
    }
  }

  void _vml(XmlElement pict, _Line line) {
    if (pict.descendantsOx(Ox.v, 'textpath').isNotEmpty) return;
    for (final box in pict.descendantsOx(Ox.w, 'txbxContent')) {
      line.extras.add(BoxBlock(_blocks(box, (paragraph: const {}, run: const {}))));
    }
    final image = pict.descendantsOx(Ox.v, 'imagedata').firstOrNull;
    if (image == null) return;
    final style = {
      for (final part in (image.parentElement?.getAttribute('style') ?? '').split(';'))
        if (part.contains(':')) part.split(':').first.trim(): part.split(':').last.trim(),
    };
    line.inlines.add(
      InlineImage(
        Picture(
          bytes: _package.image(_part, image.oxAttr(Ox.r, 'id')),
          width: lengthPx(style['width']),
          height: lengthPx(style['height']),
          description: image.getAttribute('title'),
        ),
      ),
    );
  }

  Iterable<XmlElement> _within(XmlElement parent, String local) sync* {
    for (final c in parent.unwrapped) {
      if (c.isOx(Ox.w, local)) {
        yield c;
      } else if (c.isOx(Ox.w, 'sdt')) {
        final content = c.ox(Ox.w, 'sdtContent');
        if (content != null) yield* _within(content, local);
      } else if (c.isOx(Ox.w, 'customXml') || c.isOx(Ox.w, 'ins')) {
        yield* _within(c, local);
      }
    }
  }

  TableBlock _table(XmlElement tbl) {
    final tblPr = tbl.ox(Ox.w, 'tblPr');
    final styles = _chain(tblPr?.ox(Ox.w, 'tblStyle')?.wVal ?? _defaultTable);
    final tableParagraph = <String, String>{};
    final tableRun = <String, String>{};
    final tableProps = <String, String>{};
    final cellProps = <String, String>{};
    final conditions = <String, List<XmlElement>>{};
    var borders = false;
    for (final s in styles) {
      _absorb(tableParagraph, s.ox(Ox.w, 'pPr'));
      _absorb(tableRun, s.ox(Ox.w, 'rPr'));
      _absorb(tableProps, s.ox(Ox.w, 'tblPr'));
      _absorb(cellProps, s.ox(Ox.w, 'tcPr'));
      borders = borders || _hasBorder(s.path(Ox.w, ['tblPr', 'tblBorders']));
      for (final c in s.oxAll(Ox.w, 'tblStylePr')) {
        (conditions[c.oxAttr(Ox.w, 'type') ?? ''] ??= []).add(c);
      }
    }
    _absorb(tableProps, tblPr);
    borders = borders || _hasBorder(tblPr?.ox(Ox.w, 'tblBorders'));
    final look = tblPr?.ox(Ox.w, 'tblLook');
    final bits = int.tryParse(look?.wVal ?? '', radix: 16) ?? 0x04A0;
    bool looks(String name, int bit) {
      final v = look?.oxAttr(Ox.w, name);
      return v == null ? bits & bit != 0 : onOff(v);
    }

    final firstRow = looks('firstRow', 0x0020);
    final lastRow = looks('lastRow', 0x0040);
    final firstColumn = looks('firstColumn', 0x0080);
    final banded = !looks('noHBand', 0x0200);
    final margins = _cellMargins([tblPr, ...styles.reversed.map((s) => s.ox(Ox.w, 'tblPr'))]);
    var columns = [for (final g in tbl.path(Ox.w, ['tblGrid'])?.oxAll(Ox.w, 'gridCol') ?? <XmlElement>[]) twips(g.oxAttr(Ox.w, 'w'))];
    final rows = _within(tbl, 'tr').take(5000).toList();
    var headerRows = 0;
    var counting = true;
    final out = <TableRowData>[];
    for (final (r, tr) in rows.indexed) {
      final trPr = tr.ox(Ox.w, 'trPr');
      final header = trPr?.ox(Ox.w, 'tblHeader');
      if (counting && header != null && onOff(header.wVal)) {
        headerRows++;
      } else {
        counting = false;
      }
      final cells = <TableCellData>[];
      final before = int.tryParse(tr.path(Ox.w, ['trPr', 'gridBefore'])?.wVal ?? '') ?? 0;
      for (var i = 0; i < before.clamp(0, 64); i++) {
        cells.add(const TableCellData([], covered: true));
      }
      final dataRow = firstRow ? r - 1 : r;
      for (final (column, tc) in _within(tr, 'tc').take(1024).indexed) {
        final kinds = [
          if (banded && dataRow >= 0 && !(lastRow && r == rows.length - 1)) dataRow.isEven ? 'band1Horz' : 'band2Horz',
          if (firstColumn && column == 0) 'firstCol',
          if (lastRow && r == rows.length - 1) 'lastRow',
          if (firstRow && r == 0) 'firstRow',
        ];
        final paragraph = {...tableParagraph};
        final run = {...tableRun};
        final cell = {...cellProps};
        for (final kind in kinds) {
          for (final c in conditions[kind] ?? const <XmlElement>[]) {
            _absorb(paragraph, c.ox(Ox.w, 'pPr'));
            _absorb(run, c.ox(Ox.w, 'rPr'));
            _absorb(cell, c.ox(Ox.w, 'tcPr'));
          }
        }
        final tcPr = tc.ox(Ox.w, 'tcPr');
        _absorb(cell, tcPr);
        final span = (int.tryParse(tcPr?.ox(Ox.w, 'gridSpan')?.wVal ?? '') ?? 1).clamp(1, 1024);
        final merge = tcPr?.ox(Ox.w, 'vMerge');
        final background = hexColor(cell['shd.fill']);
        final border = borders || _hasBorder(tcPr?.ox(Ox.w, 'tcBorders'));
        if (merge != null && merge.wVal != 'restart') {
          cells.add(TableCellData(const [], span: span, covered: true, background: background, border: border, padding: margins.horizontal, verticalPadding: margins.vertical));
          continue;
        }
        cells.add(
          TableCellData(
            _blocks(tc, (paragraph: paragraph, run: run)),
            span: span,
            background: background,
            border: border,
            padding: margins.horizontal,
            verticalPadding: margins.vertical,
          ),
        );
      }
      out.add(TableRowData(cells));
    }
    if (columns.isEmpty) {
      final count = out.fold(0, (n, r) => math.max(n, r.cells.fold(0, (m, c) => m + c.span)));
      columns = List.filled(count, 96);
    }
    return TableBlock(columns, out, headerRows: headerRows, marginLeft: twips(tableProps['tblInd.w']));
  }

  static ({double horizontal, double vertical}) _cellMargins(List<XmlElement?> sources) {
    double? horizontal;
    double? vertical;
    for (final source in sources) {
      final margins = source?.ox(Ox.w, 'tblCellMar');
      final left = margins?.ox(Ox.w, 'left') ?? margins?.ox(Ox.w, 'start');
      final top = margins?.ox(Ox.w, 'top');
      if (left != null) horizontal ??= twips(left.oxAttr(Ox.w, 'w'));
      if (top != null) vertical ??= twips(top.oxAttr(Ox.w, 'w'));
    }
    return (horizontal: horizontal ?? 7.2, vertical: vertical ?? 0);
  }

  static bool _hasBorder(XmlElement? borders) =>
      borders != null && borders.childElements.any((b) => !['nil', 'none'].contains(b.wVal));
}

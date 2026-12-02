// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;

import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

import '../grid/builder.dart';
import '../grid/excel_format.dart';
import '../grid/model.dart';
import '../text/model.dart';
import '../text/styles.dart' show guessKind;
import '../xml_events.dart' show skipElement, subtree;
import 'package.dart';
import 'xml.dart';

const _indexed = [
  0x000000, 0xFFFFFF, 0xFF0000, 0x00FF00, 0x0000FF, 0xFFFF00, 0xFF00FF, 0x00FFFF,
  0x000000, 0xFFFFFF, 0xFF0000, 0x00FF00, 0x0000FF, 0xFFFF00, 0xFF00FF, 0x00FFFF,
  0x800000, 0x008000, 0x000080, 0x808000, 0x800080, 0x008080, 0xC0C0C0, 0x808080,
  0x9999FF, 0x993366, 0xFFFFCC, 0xCCFFFF, 0x660066, 0xFF8080, 0x0066CC, 0xCCCCFF,
  0x000080, 0xFF00FF, 0xFFFF00, 0x00FFFF, 0x800080, 0x800000, 0x008080, 0x0000FF,
  0x00CCFF, 0xCCFFFF, 0xCCFFCC, 0xFFFF99, 0x99CCFF, 0xFF99CC, 0xCC99FF, 0xFFCC99,
  0x3366FF, 0x33CCCC, 0x99CC00, 0xFFCC00, 0xFF9900, 0xFF6600, 0x666699, 0x969696,
  0x003366, 0x339966, 0x003300, 0x333300, 0x993300, 0x993366, 0x333399, 0x333333,
  0x000000, 0xFFFFFF,
];

const _themeOrder = ['lt1', 'dk1', 'lt2', 'dk2', 'accent1', 'accent2', 'accent3', 'accent4', 'accent5', 'accent6', 'hlink', 'folHlink'];
const _defaultColumn = 64.0;
const _defaultRow = 20.0;
final _reference = RegExp(r'^([A-Z]+)(\d+)$');
final _mergeCell = RegExp(r'<(?:\w+:)?mergeCell\s[^>]*ref="([A-Z]+\d+):([A-Z]+\d+)"');

(int, int)? cellPosition(String reference) {
  final m = _reference.firstMatch(reference.replaceAll(r'$', '').toUpperCase());
  if (m == null) return null;
  var column = 0;
  for (final c in m[1]!.codeUnits) {
    column = column * 26 + c - 64;
  }
  return (int.parse(m[2]!) - 1, column - 1);
}

int _tinted(int rgb, double tint) {
  if (tint == 0) return rgb;
  final r = (rgb >> 16 & 0xFF) / 255, g = (rgb >> 8 & 0xFF) / 255, b = (rgb & 0xFF) / 255;
  final high = math.max(r, math.max(g, b)), low = math.min(r, math.min(g, b));
  var h = 0.0, s = 0.0;
  var l = (high + low) / 2;
  if (high != low) {
    final d = high - low;
    s = l > 0.5 ? d / (2 - high - low) : d / (high + low);
    h = high == r ? (g - b) / d + (g < b ? 6 : 0) : (high == g ? (b - r) / d + 2 : (r - g) / d + 4);
    h /= 6;
  }
  l = tint < 0 ? l * (1 + tint) : l * (1 - tint) + tint;
  double channel(double t) {
    final q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    final p = 2 * l - q;
    var x = t;
    if (x < 0) x += 1;
    if (x > 1) x -= 1;
    if (x < 1 / 6) return p + (q - p) * 6 * x;
    if (x < 1 / 2) return q;
    if (x < 2 / 3) return p + (q - p) * (2 / 3 - x) * 6;
    return p;
  }

  int byte(double v) => (v.clamp(0, 1) * 255).round();
  return s == 0
      ? byte(l) << 16 | byte(l) << 8 | byte(l)
      : byte(channel(h + 1 / 3)) << 16 | byte(channel(h)) << 8 | byte(channel(h - 1 / 3));
}

int? _hex(String? argb) =>
    argb == null || argb.length < 6 ? null : int.tryParse(argb.substring(argb.length - 6), radix: 16);

String? _plain(XmlStartElementEvent event, String local) {
  for (final a in event.attributes) {
    if (a.localName == local && a.namespacePrefix == null) return a.value;
  }
  return null;
}

class XlsxReader {
  XlsxReader(this._package);

  final OoxmlPackage _package;
  final _theme = <int>[];
  var _indexedColors = _indexed;
  final _formats = <int, String>{...builtInFormats};
  final _fonts = <TextFormat>[];
  final _fills = <int?>[];
  final _borders = <List<CellBorder?>>[];
  final _xfs = <XmlElement>[];
  final _styles = <int, CellStyle>{};
  final _numberStyles = <int, CellStyle>{};
  final _strings = <List<List<Inline>>>[];
  bool _date1904 = false;

  Workbook read() {
    final main = _package.main;
    final workbook = _package.xmlPart(main)?.rootElement;
    if (workbook == null) throw const OoxmlException('the workbook part is missing');
    _date1904 = onOff(workbook.ox(Ox.s, 'workbookPr')?.getAttribute('date1904') ?? '0');
    _readTheme(_xml(main, 'theme'));
    _readStyles(_xml(main, 'styles'));
    _readStrings(_xml(main, 'sharedStrings'));
    final sheets = <Sheet>[];
    final active = int.tryParse(workbook.path(Ox.s, ['bookViews', 'workbookView'])?.getAttribute('activeTab') ?? '') ?? 0;
    var shown = 0;
    for (final (i, s) in (workbook.ox(Ox.s, 'sheets')?.oxAll(Ox.s, 'sheet') ?? <XmlElement>[]).indexed) {
      final state = s.getAttribute('state');
      if (state == 'hidden' || state == 'veryHidden') continue;
      final name = s.getAttribute('name') ?? '';
      final path = _package.target(main, s.oxAttr(Ox.r, 'id'));
      final text = path == null ? null : _package.textPart(path);
      sheets.add(text == null ? Sheet(name) : _sheet(name, text));
      if (i <= active) shown = sheets.length - 1;
    }
    return Workbook(sheets, active: shown);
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

  void _readTheme(XmlDocument? doc) {
    final scheme = doc?.rootElement.path(Ox.a, ['themeElements', 'clrScheme']);
    if (scheme == null) return;
    for (final name in _themeOrder) {
      final entry = scheme.ox(Ox.a, name);
      final srgb = entry?.ox(Ox.a, 'srgbClr')?.getAttribute('val');
      final system = entry?.ox(Ox.a, 'sysClr')?.getAttribute('lastClr');
      _theme.add(int.tryParse(srgb ?? system ?? '', radix: 16) ?? (name.startsWith('dk') ? 0 : 0xFFFFFF));
    }
  }

  int? _color(XmlElement? c) {
    if (c == null || c.getAttribute('auto') == '1') return null;
    var rgb = _hex(c.getAttribute('rgb'));
    final theme = int.tryParse(c.getAttribute('theme') ?? '');
    final indexed = int.tryParse(c.getAttribute('indexed') ?? '');
    if (rgb == null && theme != null && theme < _theme.length) rgb = _theme[theme];
    if (rgb == null && indexed != null && indexed < _indexedColors.length) rgb = _indexedColors[indexed];
    if (rgb == null) return null;
    return 0xFF000000 | _tinted(rgb, double.tryParse(c.getAttribute('tint') ?? '') ?? 0);
  }

  void _readStyles(XmlDocument? doc) {
    final root = doc?.rootElement;
    if (root == null) return;
    final custom = root.path(Ox.s, ['colors', 'indexedColors'])?.oxAll(Ox.s, 'rgbColor').toList();
    if (custom != null && custom.isNotEmpty) {
      _indexedColors = [
        for (final c in custom) _hex(c.getAttribute('rgb')) ?? 0,
        ..._indexed.skip(custom.length),
      ];
    }
    for (final f in root.ox(Ox.s, 'numFmts')?.oxAll(Ox.s, 'numFmt') ?? <XmlElement>[]) {
      final id = int.tryParse(f.getAttribute('numFmtId') ?? '');
      if (id != null) _formats[id] = f.getAttribute('formatCode') ?? 'General';
    }
    for (final f in root.ox(Ox.s, 'fonts')?.oxAll(Ox.s, 'font') ?? <XmlElement>[]) {
      _fonts.add(_font(f, const TextFormat(kind: FontKind.sans, size: 11)));
    }
    for (final f in root.ox(Ox.s, 'fills')?.oxAll(Ox.s, 'fill') ?? <XmlElement>[]) {
      final pattern = f.ox(Ox.s, 'patternFill');
      final gradient = f.ox(Ox.s, 'gradientFill');
      final type = pattern?.getAttribute('patternType');
      _fills.add(
        pattern != null && type != null && type != 'none' && type != 'gray125'
            ? (_color(pattern.ox(Ox.s, 'fgColor')) ?? _color(pattern.ox(Ox.s, 'bgColor')))
            : (gradient == null ? null : _color(gradient.descendantsOx(Ox.s, 'color').firstOrNull)),
      );
    }
    for (final b in root.ox(Ox.s, 'borders')?.oxAll(Ox.s, 'border') ?? <XmlElement>[]) {
      _borders.add([for (final side in ['top', 'right', 'bottom', 'left']) _border(b.ox(Ox.s, side) ?? b.ox(Ox.s, side == 'left' ? 'start' : (side == 'right' ? 'end' : side)))]);
    }
    _xfs.addAll(root.ox(Ox.s, 'cellXfs')?.oxAll(Ox.s, 'xf') ?? const <XmlElement>[]);
  }

  TextFormat _font(XmlElement f, TextFormat base) {
    final name = (f.ox(Ox.s, 'name') ?? f.ox(Ox.s, 'rFont'))?.getAttribute('val');
    final family = switch (f.ox(Ox.s, 'family')?.getAttribute('val')) {
      '1' => 'roman',
      '2' => 'swiss',
      '3' => 'modern',
      _ => null,
    };
    bool flag(String local) {
      final e = f.ox(Ox.s, local);
      return e != null && onOff(e.getAttribute('val'));
    }

    final underline = f.ox(Ox.s, 'u');
    return TextFormat(
      family: name ?? base.family,
      kind: name == null ? base.kind : guessKind(name, family, null),
      size: double.tryParse(f.ox(Ox.s, 'sz')?.getAttribute('val') ?? '') ?? base.size,
      bold: flag('b'),
      italic: flag('i'),
      underline: underline != null && underline.getAttribute('val') != 'none',
      strike: flag('strike'),
      color: _color(f.ox(Ox.s, 'color')),
      shift: switch (f.ox(Ox.s, 'vertAlign')?.getAttribute('val')) {
        'superscript' => Shift.superscript,
        'subscript' => Shift.subscript,
        _ => Shift.none,
      },
    );
  }

  CellBorder? _border(XmlElement? side) {
    final style = side?.getAttribute('style');
    if (style == null || style == 'none') return null;
    final width = switch (style) {
      'hair' => 0.5,
      'medium' || 'mediumDashed' || 'mediumDashDot' || 'mediumDashDotDot' || 'slantDashDot' => 2.0,
      'thick' || 'double' => 3.0,
      _ => 1.0,
    };
    return CellBorder(width, _color(side?.ox(Ox.s, 'color')) ?? 0xFF000000);
  }

  void _readStrings(XmlDocument? doc) {
    if (doc == null) return;
    final base = _fonts.firstOrNull ?? const TextFormat(kind: FontKind.sans, size: 11);
    for (final si in doc.rootElement.oxAll(Ox.s, 'si')) {
      _strings.add(_rich(si, base));
    }
  }

  List<List<Inline>> _rich(XmlElement si, TextFormat base) {
    final runs = si.oxAll(Ox.s, 'r').toList();
    if (runs.isEmpty) return _lines(si.ox(Ox.s, 't')?.innerText ?? '', base);
    final out = <List<Inline>>[[]];
    for (final r in runs) {
      final properties = r.ox(Ox.s, 'rPr');
      final format = properties == null ? base : _font(properties, base);
      final lines = (r.ox(Ox.s, 't')?.innerText ?? '').split('\n');
      for (final (i, line) in lines.indexed) {
        if (i > 0) out.add([]);
        if (line.isNotEmpty) out.last.add(TextRun(line, format));
      }
    }
    return out;
  }

  static List<List<Inline>> _lines(String text, TextFormat format) => [
    for (final line in text.replaceAll('\r\n', '\n').split('\n')) [if (line.isNotEmpty) TextRun(line, format)],
  ];

  CellStyle _style(int xf, {required bool number}) {
    final cache = number ? _numberStyles : _styles;
    return cache.putIfAbsent(xf, () {
      final e = xf < _xfs.length ? _xfs[xf] : null;
      int? index(String name) => int.tryParse(e?.getAttribute(name) ?? '');
      final font = index('fontId');
      final fill = index('fillId');
      final border = index('borderId');
      final sides = border != null && border < _borders.length ? _borders[border] : const <CellBorder?>[null, null, null, null];
      final alignment = e?.ox(Ox.s, 'alignment');
      return CellStyle(
        text: font != null && font < _fonts.length ? _fonts[font] : const TextFormat(kind: FontKind.sans, size: 11),
        align: switch (alignment?.getAttribute('horizontal')) {
          'left' || 'fill' => HorizontalAlign.left,
          'center' || 'centerContinuous' => HorizontalAlign.center,
          'right' => HorizontalAlign.right,
          'justify' || 'distributed' => HorizontalAlign.justify,
          _ => number ? HorizontalAlign.right : null,
        },
        vertical: switch (alignment?.getAttribute('vertical')) {
          'top' => VerticalAlign.top,
          'center' || 'justify' || 'distributed' => VerticalAlign.middle,
          _ => VerticalAlign.bottom,
        },
        background: fill != null && fill < _fills.length ? _fills[fill] : null,
        top: sides[0],
        right: sides[1],
        bottom: sides[2],
        left: sides[3],
        wrap: onOff(alignment?.getAttribute('wrapText') ?? '0'),
        indent: (int.tryParse(alignment?.getAttribute('indent') ?? '') ?? 0) * 9.0,
      );
    });
  }

  String _formatCode(int xf) {
    final e = xf < _xfs.length ? _xfs[xf] : null;
    return _formats[int.tryParse(e?.getAttribute('numFmtId') ?? '') ?? 0] ?? 'General';
  }

  static double _columnPixels(double width) => (((256 * width + 18) / 256) * 7).truncateToDouble();

  Sheet _sheet(String name, String text) {
    final merges = <(int, int), (int, int)>{};
    final covered = <(int, int)>{};
    for (final m in _mergeCell.allMatches(text)) {
      final from = cellPosition(m[1]!);
      final to = cellPosition(m[2]!);
      if (from == null || to == null) continue;
      final rows = to.$1 - from.$1 + 1;
      final columns = to.$2 - from.$2 + 1;
      if (rows < 1 || columns < 1 || rows * columns > 1000000) continue;
      merges[from] = (rows, columns);
      for (var r = from.$1; r <= to.$1; r++) {
        for (var c = from.$2; c <= to.$2; c++) {
          if ((r, c) != from) covered.add((r, c));
        }
      }
    }
    final builder = SheetBuilder<SheetColumn>(name);
    var columnWidth = _defaultColumn;
    var rowHeight = _defaultRow;
    var frozenRows = 0;
    var frozenColumns = 0;
    var next = 0;
    XmlStartElementEvent? root;
    final events = parseEvents(text, withNamespace: true).iterator;
    while (events.moveNext()) {
      final event = events.current;
      if (event is! XmlStartElementEvent) continue;
      if (root == null) {
        root = event;
        continue;
      }
      switch (event.localName) {
        case 'sheetFormatPr':
          final width = double.tryParse(_plain(event, 'defaultColWidth') ?? '');
          final base = double.tryParse(_plain(event, 'baseColWidth') ?? '');
          if (width != null) {
            columnWidth = _columnPixels(width);
          } else if (base != null) {
            columnWidth = _columnPixels(base + 5 / 7);
          }
          final height = double.tryParse(_plain(event, 'defaultRowHeight') ?? '');
          if (height != null) rowHeight = height * 4 / 3;
        case 'pane':
          final state = _plain(event, 'state');
          if (state == 'frozen' || state == 'frozenSplit') {
            frozenColumns = double.tryParse(_plain(event, 'xSplit') ?? '')?.round() ?? 0;
            frozenRows = double.tryParse(_plain(event, 'ySplit') ?? '')?.round() ?? 0;
          }
        case 'col':
          final min = int.tryParse(_plain(event, 'min') ?? '') ?? 1;
          final max = math.min(int.tryParse(_plain(event, 'max') ?? '') ?? min, maxSheetColumns);
          final width = double.tryParse(_plain(event, 'width') ?? '');
          final hidden = onOff(_plain(event, 'hidden') ?? '0');
          while (builder.columns.length < min - 1) {
            builder.addColumn(SheetColumn(columnWidth, false), 1);
          }
          builder.addColumn(SheetColumn(width == null ? columnWidth : _columnPixels(width), hidden), max - min + 1);
        case 'row':
          final e = subtree(event, events, root);
          final index = (int.tryParse(e.getAttribute('r') ?? '') ?? next + 1) - 1;
          if (index < next) continue;
          if (builder.full) {
            builder.truncated = true;
            break;
          }
          if (index > next) builder.addRow(SheetRow(rowHeight, false, const [], -1, false), index - next);
          next = index + 1;
          builder.addRow(_row(e, index, rowHeight, merges, covered), 1);
        case 'sheetData' || 'cols' || 'sheetViews' || 'sheetView' || 'worksheet':
          break;
        default:
          skipElement(event, events);
      }
    }
    return builder.finish(frozenRows: frozenRows, frozenColumns: frozenColumns, columnWidth: columnWidth);
  }

  SheetRow _row(XmlElement e, int row, double rowHeight, Map<(int, int), (int, int)> merges, Set<(int, int)> covered) {
    final height = double.tryParse(e.getAttribute('ht') ?? '');
    final cells = <GridCell?>[];
    var lastContent = -1;
    var rowSpans = false;
    var next = 0;
    for (final c in e.oxAll(Ox.s, 'c')) {
      final column = cellPosition(c.getAttribute('r') ?? '')?.$2 ?? next;
      next = column + 1;
      if (column >= maxSheetColumns || column < cells.length) continue;
      while (cells.length < column) {
        cells.add(null);
      }
      if (covered.contains((row, column))) {
        cells.add(null);
        continue;
      }
      final span = merges[(row, column)];
      final cell = _cell(c, span?.$1 ?? 1, span?.$2 ?? 1);
      cells.add(cell);
      if (cell == null) continue;
      if (cell.rowSpan > 1) rowSpans = true;
      if (!cell.isEmpty) lastContent = math.max(lastContent, column + cell.columnSpan - 1);
    }
    while (cells.isNotEmpty && cells.last == null) {
      cells.removeLast();
    }
    return SheetRow(
      height == null ? math.max(rowHeight, _fittedHeight(cells)) : height * 4 / 3,
      onOff(e.getAttribute('hidden') ?? '0'),
      cells,
      lastContent,
      rowSpans,
    );
  }

  static double _fittedHeight(List<GridCell?> cells) {
    var tallest = 0.0;
    for (final cell in cells) {
      if (cell == null || cell.rowSpan > 1) continue;
      var size = cell.style.text.size;
      for (final p in cell.paragraphs) {
        for (final i in p) {
          if (i is TextRun) size = math.max(size, i.format.size);
        }
      }
      final lines = cell.style.wrap ? math.max(1, cell.paragraphs.length) : 1;
      tallest = math.max(tallest, size * 15 / 11 * 4 / 3 * lines);
    }
    return tallest;
  }

  GridCell? _cell(XmlElement c, int rowSpan, int columnSpan) {
    final xf = int.tryParse(c.getAttribute('s') ?? '') ?? 0;
    final type = c.getAttribute('t') ?? 'n';
    final value = c.ox(Ox.s, 'v')?.innerText;
    final number = type == 'n' && value != null && double.tryParse(value) != null;
    final style = _style(xf, number: number);
    List<List<Inline>> paragraphs;
    switch (type) {
      case 's':
        final i = int.tryParse(value ?? '');
        paragraphs = i != null && i < _strings.length ? _restyle(_strings[i], style.text) : const [];
      case 'inlineStr':
        final inline = c.ox(Ox.s, 'is');
        paragraphs = inline == null ? const [] : _rich(inline, style.text);
      case 'b':
        paragraphs = _lines(value == '1' ? 'TRUE' : 'FALSE', style.text);
      case 'str' || 'e':
        paragraphs = _lines(value ?? '', style.text);
      default:
        final n = value == null ? null : double.tryParse(value);
        if (n == null) {
          paragraphs = const [];
        } else {
          final code = _formatCode(xf);
          final color = formatColor(n, code);
          final format = color == null ? style.text : style.text.copyWith(color: () => color);
          paragraphs = _lines(code == '@' ? value! : formatValue(n, code, date1904: _date1904), format);
        }
    }
    if (paragraphs.every((p) => p.isEmpty) && style.background == null && style.top == null &&
        style.bottom == null && style.left == null && style.right == null && rowSpan == 1 && columnSpan == 1) {
      return null;
    }
    return GridCell(
      paragraphs: paragraphs,
      kind: number ? CellKind.number : CellKind.text,
      style: style,
      rowSpan: rowSpan,
      columnSpan: columnSpan,
    );
  }

  List<List<Inline>> _restyle(List<List<Inline>> shared, TextFormat cell) {
    final base = _fonts.firstOrNull;
    if (identical(base, cell)) return shared;
    return [
      for (final p in shared)
        [
          for (final i in p)
            if (i is TextRun && identical(i.format, base)) TextRun(i.text, cell) else i,
        ],
    ];
  }
}

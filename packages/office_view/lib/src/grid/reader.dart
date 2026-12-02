// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;

import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

import '../odf_xml.dart';
import '../package.dart';
import '../text/model.dart';
import '../text/reader.dart';
import '../text/styles.dart';
import 'model.dart';

const _maxRows = 100000;
const _maxColumns = 1024;
const _defaultColumnWidth = 0.8925 * 96;
const _defaultRowHeight = 0.1783 * 96;

class _Column {
  const _Column(this.width, this.hidden, this.cellStyle);

  final double width;
  final bool hidden;
  final String? cellStyle;
}

class _Row {
  _Row(this.height, this.hidden, this.cells, this.lastContent, this.rowSpans);

  final double height;
  final bool hidden;
  final List<GridCell?> cells;
  final int lastContent;
  final bool rowSpans;

  bool get hasContent => lastContent >= 0;
}

class _View {
  const _View(this.frozenColumns, this.frozenRows);

  final int frozenColumns;
  final int frozenRows;
}

class _SheetBuilder {
  _SheetBuilder(this.name);

  final String name;
  final columns = <_Column>[];
  final rows = <_Row>[];
  final _pending = <(_Row, int)>[];
  var truncated = false;

  bool get full => rows.length >= _maxRows;

  void addColumn(_Column column, int repeat) {
    for (var i = 0; i < repeat && columns.length < _maxColumns; i++) {
      columns.add(column);
    }
  }

  void addRow(_Row row, int repeat) {
    if (!row.hasContent) {
      _pending.add((row, repeat));
      return;
    }
    for (final (blank, count) in _pending) {
      for (var i = 0; i < count && !full; i++) {
        rows.add(blank);
      }
    }
    _pending.clear();
    for (var i = 0; i < repeat; i++) {
      if (full) {
        truncated = true;
        return;
      }
      rows.add(row);
    }
  }
}

class SheetReader {
  SheetReader(this._package, this._source, this._styleDocument, this._settings);

  final OdfPackage _package;
  final String _source;
  final XmlDocument? _styleDocument;
  final XmlDocument? _settings;
  final _cellStyles = <String, CellStyle>{};
  TextReader? _textReader;

  TextReader get _text => _textReader!;

  Styles get _styles => _text.styles;

  Workbook read() {
    try {
      return _read();
    } on XmlException catch (e) {
      throw OdfDamagedException('content.xml: ${e.message}');
    }
  }

  Workbook _read() {
    final (views, active) = _viewSettings();
    final events = parseEvents(_source, withNamespace: true).iterator;
    final sheets = <Sheet>[];
    final head = <XmlElement>[];
    XmlStartElementEvent? root;
    _SheetBuilder? sheet;
    var spreadsheet = false;
    var depth = 0;
    var sheetDepth = -1;
    while (events.moveNext()) {
      final event = events.current;
      if (event is XmlEndElementEvent) {
        depth--;
        if (depth == sheetDepth && sheet != null) {
          sheets.add(_finish(sheet, views[sheet.name]));
          sheet = null;
          sheetDepth = -1;
        }
        continue;
      }
      if (event is! XmlStartElementEvent) continue;
      if (root == null) {
        root = event;
        if (!event.isSelfClosing) depth++;
        continue;
      }
      final ns = event.namespaceUri;
      final local = event.localName;
      if (sheet != null && ns == Ns.table && local == 'table-row') {
        final row = _subtree(event, events, root);
        if (!sheet.full) sheet.addRow(_row(row, sheet.columns), _count(row, 'number-rows-repeated'));
        continue;
      }
      if (sheet != null && ns == Ns.table && local == 'table-column') {
        final column = _subtree(event, events, root);
        sheet.addColumn(_column(column), _count(column, 'number-columns-repeated'));
        continue;
      }
      if (sheet == null && depth == 1 && ns == Ns.office && (local == 'font-face-decls' || local == 'automatic-styles')) {
        head.add(_subtree(event, events, root));
        continue;
      }
      if (ns == Ns.office && local == 'spreadsheet') spreadsheet = true;
      if (sheet == null && spreadsheet && ns == Ns.table && local == 'table') {
        _textReader ??= TextReader(_package, _headDocument(root, head), _styleDocument);
        final style = _styles.merged('table', _attribute(event, Ns.table, 'style-name'), (s) => s.table);
        final name = _attribute(event, Ns.table, 'name') ?? '';
        if (style['table:display'] == 'false') {
          _skip(event, events);
        } else if (event.isSelfClosing) {
          sheets.add(Sheet(name));
        } else {
          sheet = _SheetBuilder(name);
          sheetDepth = depth;
          depth++;
        }
        continue;
      }
      if (!event.isSelfClosing) depth++;
    }
    if (!spreadsheet) throw const OdfDamagedException('content.xml has no spreadsheet body');
    final index = sheets.indexWhere((s) => s.name == active);
    return Workbook(sheets, active: math.max(0, index));
  }

  static XmlDocument _headDocument(XmlStartElementEvent root, List<XmlElement> head) => XmlDocument([
    XmlElement(
      XmlName.qualified(root.name),
      [for (final a in root.attributes) XmlAttribute(XmlName.qualified(a.name), a.value)],
      [for (final e in head) e.copy()],
    ),
  ]);

  static XmlElement _subtree(XmlStartElementEvent start, Iterator<XmlEvent> events, XmlStartElementEvent root) {
    final collected = <XmlEvent>[XmlStartElementEvent(root.name, root.attributes, false), start];
    var depth = start.isSelfClosing ? 0 : 1;
    while (depth > 0 && events.moveNext()) {
      final event = events.current;
      collected.add(event);
      if (event is XmlStartElementEvent && !event.isSelfClosing) depth++;
      if (event is XmlEndElementEvent) depth--;
    }
    collected.add(XmlEndElementEvent(root.name));
    return (const XmlNodeDecoder().convert(collected).single as XmlElement).childElements.single;
  }

  static void _skip(XmlStartElementEvent start, Iterator<XmlEvent> events) {
    var depth = start.isSelfClosing ? 0 : 1;
    while (depth > 0 && events.moveNext()) {
      final event = events.current;
      if (event is XmlStartElementEvent && !event.isSelfClosing) depth++;
      if (event is XmlEndElementEvent) depth--;
    }
  }

  static String? _attribute(XmlStartElementEvent event, String ns, String local) {
    for (final a in event.attributes) {
      if (a.namespaceUri == ns && a.localName == local) return a.value;
    }
    return null;
  }

  _Column _column(XmlElement e) {
    final props = _styles.merged('table-column', e.attr(Ns.table, 'style-name'), (s) => s.column);
    return _Column(
      lengthPx(props['style:column-width']) ?? _defaultColumnWidth,
      (e.attr(Ns.table, 'visibility') ?? 'visible') != 'visible',
      e.attr(Ns.table, 'default-cell-style-name'),
    );
  }

  Sheet _finish(_SheetBuilder sheet, _View? view) {
    final _SheetBuilder(:name, :columns, :rows, :truncated) = sheet;
    if (rows.isEmpty) return Sheet(name);
    final used = math.min(_maxColumns, rows.fold(0, (n, r) => math.max(n, r.lastContent + 1)));
    final visibleColumns = [
      for (var c = 0; c < used; c++)
        if (c >= columns.length || !columns[c].hidden) c,
    ];
    final visibleRows = [
      for (var r = 0; r < rows.length; r++)
        if (!rows[r].hidden) r,
    ];
    final frozenColumns = visibleColumns.where((c) => c < (view?.frozenColumns ?? 0)).length;
    final frozenRows = visibleRows.where((r) => r < (view?.frozenRows ?? 0)).length;

    int visibleBetween(List<int> visible, int from, int to) {
      var n = 0;
      for (final i in visible) {
        if (i >= to) break;
        if (i >= from) n++;
      }
      return n;
    }

    final shared = <_Row, List<GridCell?>>{};
    final out = <List<GridCell?>>[];
    for (final r in visibleRows) {
      final row = rows[r];
      final cached = row.rowSpans ? null : shared[row];
      if (cached != null) {
        out.add(cached);
        continue;
      }
      final cells = List<GridCell?>.filled(visibleColumns.length, null, growable: true);
      for (final (i, c) in visibleColumns.indexed) {
        final cell = c < row.cells.length ? row.cells[c] : null;
        if (cell == null) continue;
        if (cell.rowSpan == 1 && cell.columnSpan == 1) {
          cells[i] = cell;
          continue;
        }
        cells[i] = GridCell(
          paragraphs: cell.paragraphs,
          kind: cell.kind,
          style: cell.style,
          rowSpan: math.max(1, visibleBetween(visibleRows, r, r + cell.rowSpan)),
          columnSpan: math.max(1, visibleBetween(visibleColumns, c, c + cell.columnSpan)),
        );
      }
      while (cells.isNotEmpty && cells.last == null) {
        cells.removeLast();
      }
      out.add(cells);
      if (!row.rowSpans) shared[row] = cells;
    }
    _splitAtFrozen(out, frozenRows, frozenColumns);
    return Sheet(
      name,
      columnWidths: [for (final c in visibleColumns) c < columns.length ? columns[c].width : _defaultColumnWidth],
      rowHeights: [for (final r in visibleRows) rows[r].height],
      columnNumbers: visibleColumns,
      rowNumbers: visibleRows,
      rows: out,
      frozenRows: frozenRows,
      frozenColumns: frozenColumns,
      truncated: truncated,
    );
  }

  _Row _row(XmlElement e, List<_Column> columns) {
    final props = _styles.merged('table-row', e.attr(Ns.table, 'style-name'), (s) => s.row);
    final rowStyle = e.attr(Ns.table, 'default-cell-style-name');
    final cells = <GridCell?>[];
    var lastContent = -1;
    var rowSpans = false;
    for (final c in e.childElements) {
      final covered = c.isA(Ns.table, 'covered-table-cell');
      if (!covered && !c.isA(Ns.table, 'table-cell')) continue;
      final repeat = _count(c, 'number-columns-repeated');
      final cellStyle = c.attr(Ns.table, 'style-name');
      for (var i = 0; i < repeat && cells.length < _maxColumns; i++) {
        final index = cells.length;
        if (covered) {
          cells.add(null);
          continue;
        }
        final column = index < columns.length ? columns[index] : null;
        final cell = _cell(c, _style(cellStyle ?? rowStyle ?? column?.cellStyle));
        cells.add(cell);
        if (cell == null) continue;
        if (cell.rowSpan > 1) rowSpans = true;
        if (!cell.isEmpty) lastContent = math.max(lastContent, index + cell.columnSpan - 1);
      }
    }
    while (cells.isNotEmpty && cells.last == null) {
      cells.removeLast();
    }
    return _Row(
      lengthPx(props['style:row-height']) ?? _defaultRowHeight,
      (e.attr(Ns.table, 'visibility') ?? 'visible') != 'visible',
      cells,
      lastContent,
      rowSpans,
    );
  }

  GridCell? _cell(XmlElement c, CellStyle style) {
    final type = c.attr(Ns.office, 'value-type');
    var paragraphs = [
      for (final p in c.childElements)
        if (p.isA(Ns.text, 'p') || p.isA(Ns.text, 'h')) _text.inlines(p, style.text),
    ];
    if (paragraphs.every((p) => p.isEmpty) && type != null) {
      final value = _fallback(c, type);
      paragraphs = value == null ? const [] : [[TextRun(value, style.text)]];
    }
    final columnSpan = _count(c, 'number-columns-spanned');
    final rowSpan = _count(c, 'number-rows-spanned');
    final empty = paragraphs.every((p) => p.isEmpty);
    final decorated =
        style.background != null ||
        style.top != null ||
        style.right != null ||
        style.bottom != null ||
        style.left != null;
    if (empty && !decorated && columnSpan == 1 && rowSpan == 1) return null;
    return GridCell(
      paragraphs: empty ? const [] : paragraphs,
      kind: type == null || type == 'string' ? CellKind.text : CellKind.number,
      style: style,
      rowSpan: math.min(rowSpan, _maxRows),
      columnSpan: math.min(columnSpan, _maxColumns),
    );
  }

  String? _fallback(XmlElement c, String type) {
    String? value(String name) => c.attr(Ns.office, name);
    return switch (type) {
      'float' => value('value'),
      'percentage' => switch (double.tryParse(value('value') ?? '')) {
        final v? => '${_trim(v * 100)}%',
        null => null,
      },
      'currency' => [?value('value'), ?value('currency')].join(' '),
      'date' => value('date-value'),
      'time' => value('time-value'),
      'boolean' => switch (value('boolean-value')) {
        'true' => 'TRUE',
        'false' => 'FALSE',
        _ => null,
      },
      _ => value('string-value'),
    };
  }

  static String _trim(double v) {
    final s = v.toStringAsFixed(10);
    return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
  }

  CellStyle _style(String? name) {
    final key = name ?? 'Default';
    return _cellStyles[key] ??= _resolve(key);
  }

  CellStyle _resolve(String name) {
    final text = _styles.textFormat('table-cell', name, const TextFormat(kind: FontKind.sans, size: 10));
    final cell = _styles.merged('table-cell', name, (s) => s.cell);
    final paragraph = _styles.merged('table-cell', name, (s) => s.paragraph);
    final align = paragraph['fo:text-align'];
    final bySource = cell['style:text-align-source'] == 'value-type';
    CellBorder? side(String edge) => _border(cell['fo:border-$edge'] ?? cell['fo:border']);
    return CellStyle(
      text: text,
      align: align == null || bySource
          ? null
          : switch (align) {
              'end' => HorizontalAlign.end,
              'left' => HorizontalAlign.left,
              'right' => HorizontalAlign.right,
              'center' => HorizontalAlign.center,
              'justify' => HorizontalAlign.justify,
              _ => HorizontalAlign.start,
            },
      vertical: switch (cell['style:vertical-align']) {
        'top' => VerticalAlign.top,
        'middle' => VerticalAlign.middle,
        _ => VerticalAlign.bottom,
      },
      background: parseColor(cell['fo:background-color'] ?? ''),
      top: side('top'),
      right: side('right'),
      bottom: side('bottom'),
      left: side('left'),
      wrap: cell['fo:wrap-option'] == 'wrap',
      indent: lengthPx(paragraph['fo:margin-left']) ?? 0,
    );
  }

  static CellBorder? _border(String? value) {
    if (value == null || value.trim() == 'none') return null;
    double? width;
    int? color;
    for (final part in value.trim().split(RegExp(r'\s+'))) {
      if (part == 'none' || part == 'hidden') return null;
      width ??= lengthPx(part);
      color ??= parseColor(part);
    }
    if (width == null || width <= 0) return null;
    return CellBorder(width, color ?? 0xFF000000);
  }

  static int _count(XmlElement e, String name) =>
      (int.tryParse(e.attr(Ns.table, name) ?? '') ?? 1).clamp(1, 1 << 20);

  (Map<String, _View>, String?) _viewSettings() {
    final settings = _settings;
    if (settings == null) return (const {}, null);
    String? active;
    final views = <String, _View>{};
    for (final e in settings.descendantElements) {
      if (!e.isA(Ns.config, 'config-item-map-named') || e.attr(Ns.config, 'name') != 'Tables') continue;
      final view = e.parentElement;
      for (final item in view?.childrenOf(Ns.config, 'config-item') ?? const <XmlElement>[]) {
        if (item.attr(Ns.config, 'name') == 'ActiveTable') active = item.innerText;
      }
      for (final entry in e.childrenOf(Ns.config, 'config-item-map-entry')) {
        final items = {
          for (final item in entry.childrenOf(Ns.config, 'config-item'))
            item.attr(Ns.config, 'name') ?? '': item.innerText.trim(),
        };
        int split(String axis) =>
            items['${axis}SplitMode'] == '2' ? int.tryParse(items['${axis}SplitPosition'] ?? '') ?? 0 : 0;
        views[entry.attr(Ns.config, 'name') ?? ''] = _View(split('Horizontal'), split('Vertical'));
      }
      break;
    }
    return (views, active);
  }

  static void _splitAtFrozen(List<List<GridCell?>> rows, int frozenRows, int frozenColumns) {
    final copied = <int>{};
    void place(int r, int c, GridCell cell) {
      if (r >= rows.length) return;
      if (copied.add(r)) rows[r] = List<GridCell?>.of(rows[r]);
      final cells = rows[r];
      while (cells.length <= c) {
        cells.add(null);
      }
      cells[c] = cell;
    }

    for (var r = 0; r < rows.length; r++) {
      _split(rows, r, frozenRows, frozenColumns, place);
    }
  }

  static void _split(
    List<List<GridCell?>> rows,
    int r,
    int frozenRows,
    int frozenColumns,
    void Function(int, int, GridCell) place,
  ) {
    for (var c = 0; c < rows[r].length; c++) {
      final cell = rows[r][c];
      if (cell == null) continue;
      final crossesColumns = c < frozenColumns && c + cell.columnSpan > frozenColumns;
      final crossesRows = r < frozenRows && r + cell.rowSpan > frozenRows;
      if (!crossesColumns && !crossesRows) continue;
      final columns = crossesColumns ? frozenColumns - c : cell.columnSpan;
      final rowCount = crossesRows ? frozenRows - r : cell.rowSpan;
      GridCell piece(int rowSpan, int columnSpan, {bool content = false}) => GridCell(
        paragraphs: content ? cell.paragraphs : const [],
        kind: cell.kind,
        style: cell.style,
        rowSpan: rowSpan,
        columnSpan: columnSpan,
      );
      place(r, c, piece(rowCount, columns, content: true));
      if (crossesColumns) place(r, frozenColumns, piece(rowCount, cell.columnSpan - columns));
      if (crossesRows) place(frozenRows, c, piece(cell.rowSpan - rowCount, columns));
      if (crossesColumns && crossesRows) {
        place(frozenRows, frozenColumns, piece(cell.rowSpan - rowCount, cell.columnSpan - columns));
      }
    }
  }
}

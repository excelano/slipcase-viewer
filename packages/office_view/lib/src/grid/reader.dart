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
import '../xml_events.dart';
import 'builder.dart';
import 'model.dart';


class _Column extends SheetColumn {
  const _Column(super.width, super.hidden, this.cellStyle);

  final String? cellStyle;
}

class _View {
  const _View(this.frozenColumns, this.frozenRows);

  final int frozenColumns;
  final int frozenRows;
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
    SheetBuilder<_Column>? sheet;
    var spreadsheet = false;
    var depth = 0;
    var sheetDepth = -1;
    while (events.moveNext()) {
      final event = events.current;
      if (event is XmlEndElementEvent) {
        depth--;
        if (depth == sheetDepth && sheet != null) {
          final view = views[sheet.name];
          sheets.add(sheet.finish(frozenRows: view?.frozenRows ?? 0, frozenColumns: view?.frozenColumns ?? 0));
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
        final row = subtree(event, events, root);
        if (!sheet.full) sheet.addRow(_row(row, sheet.columns), _count(row, 'number-rows-repeated'));
        continue;
      }
      if (sheet != null && ns == Ns.table && local == 'table-column') {
        final column = subtree(event, events, root);
        sheet.addColumn(_column(column), _count(column, 'number-columns-repeated'));
        continue;
      }
      if (sheet == null && depth == 1 && ns == Ns.office && (local == 'font-face-decls' || local == 'automatic-styles')) {
        head.add(subtree(event, events, root));
        continue;
      }
      if (ns == Ns.office && local == 'spreadsheet') spreadsheet = true;
      if (sheet == null && spreadsheet && ns == Ns.table && local == 'table') {
        _textReader ??= TextReader(_package, _headDocument(root, head), _styleDocument);
        final style = _styles.merged('table', eventAttribute(event, Ns.table, 'style-name'), (s) => s.table);
        final name = eventAttribute(event, Ns.table, 'name') ?? '';
        if (style['table:display'] == 'false') {
          skipElement(event, events);
        } else if (event.isSelfClosing) {
          sheets.add(Sheet(name));
        } else {
          sheet = SheetBuilder<_Column>(name);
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

  _Column _column(XmlElement e) {
    final props = _styles.merged('table-column', e.attr(Ns.table, 'style-name'), (s) => s.column);
    return _Column(
      lengthPx(props['style:column-width']) ?? defaultColumnWidth,
      (e.attr(Ns.table, 'visibility') ?? 'visible') != 'visible',
      e.attr(Ns.table, 'default-cell-style-name'),
    );
  }

  SheetRow _row(XmlElement e, List<_Column> columns) {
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
      for (var i = 0; i < repeat && cells.length < maxSheetColumns; i++) {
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
    return SheetRow(
      lengthPx(props['style:row-height']) ?? defaultRowHeight,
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
      rowSpan: math.min(rowSpan, maxSheetRows),
      columnSpan: math.min(columnSpan, maxSheetColumns),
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
}

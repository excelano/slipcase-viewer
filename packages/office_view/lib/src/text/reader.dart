// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:xml/xml.dart';

import '../odf_xml.dart';
import '../package.dart';
import 'model.dart';
import 'numbering.dart';
import 'styles.dart';

class _ListContext {
  const _ListContext(this.style, this.level);

  final String? style;
  final int level;
}

class _Line {
  final inlines = <Inline>[];
  final extras = <Block>[];
  bool space = true;

  void add(String text, TextFormat format, String? link) {
    if (text.isEmpty) return;
    final last = inlines.lastOrNull;
    if (last is TextRun && identical(last.format, format) && last.link == link) {
      inlines[inlines.length - 1] = TextRun(last.text + text, format, link: link);
    } else {
      inlines.add(TextRun(text, format, link: link));
    }
  }

  void trimEnd() {
    final last = inlines.lastOrNull;
    if (last is TextRun && last.text.endsWith(' ')) {
      final trimmed = last.text.trimRight();
      if (trimmed.isEmpty) {
        inlines.removeLast();
      } else {
        inlines[inlines.length - 1] = TextRun(trimmed, last.format, link: last.link);
      }
    }
  }
}

const _maxDepth = 64;
const _maxColumns = 1024;
const _maxRows = 5000;
final _whitespace = RegExp(r'[ \t\r\n]+');

class TextReader {
  TextReader(this._package, this._content, XmlDocument? styles)
    : _styles = Styles(_content, styles);

  final OdfPackage _package;
  final XmlDocument _content;
  final Styles _styles;

  Styles get styles => _styles;
  final _notes = <Note>[];
  final _counters = <String, List<int>>{};
  final _outline = List<int>.filled(11, 0);
  String? _firstMaster;
  bool _started = false;
  bool _afterBreak = false;
  int _depth = 0;
  TextFormat _base = const TextFormat();
  ParagraphFormat _paragraphBase = const ParagraphFormat();

  FlowDocument read() {
    final body = _content.rootElement.child(Ns.office, 'body')?.child(Ns.office, 'text');
    if (body == null) throw const OdfDamagedException('content.xml has no text body');
    final blocks = _blocks(body, null);
    return FlowDocument(
      blocks,
      notes: _notes,
      textWidth: _styles.textWidth(_firstMaster),
      base: _styles.paragraphText(null, const TextFormat()),
    );
  }

  List<Block> blocksIn(XmlElement parent, TextFormat base, ParagraphFormat paragraph) {
    _base = base;
    _paragraphBase = paragraph;
    try {
      return _blocks(parent, null);
    } finally {
      _base = const TextFormat();
      _paragraphBase = const ParagraphFormat();
    }
  }

  List<Inline> inlines(XmlElement paragraph, TextFormat base) {
    final line = _Line();
    _inline(paragraph, base, null, line);
    line.trimEnd();
    return line.inlines;
  }

  List<Block> _blocks(XmlElement parent, _ListContext? list) {
    final out = <Block>[];
    if (_depth >= _maxDepth) return out;
    _depth++;
    for (final e in parent.childElements) {
      _block(e, list, out);
    }
    _depth--;
    return out;
  }

  void _block(XmlElement e, _ListContext? list, List<Block> out) {
    final ns = e.name.namespaceUri;
    final local = e.name.local;
    if (ns == Ns.text) {
      switch (local) {
        case 'p' || 'h':
          out.addAll(_paragraph(e));
        case 'list':
          out.addAll(_list(e, list));
        case 'section' || 'index-body' || 'index-title' || 'numbered-paragraph':
          out.addAll(_blocks(e, list));
        case 'table-of-content' ||
            'illustration-index' ||
            'table-index' ||
            'object-index' ||
            'user-index' ||
            'alphabetical-index' ||
            'bibliography':
          final body = e.child(Ns.text, 'index-body');
          if (body != null) out.addAll(_blocks(body, list));
      }
    } else if (ns == Ns.table && local == 'table') {
      out.addAll(_table(e));
    } else if (ns == Ns.draw && (local == 'frame' || local == 'a')) {
      final line = _Line();
      if (local == 'frame') {
        _frame(e, line);
      } else {
        _inline(e, _styles.paragraphText(null, _base), null, line);
      }
      for (final i in line.inlines) {
        if (i is InlineImage) out.add(PictureBlock(i.image));
      }
      out.addAll(line.extras);
    }
  }

  List<Block> _list(XmlElement list, _ListContext? outer) {
    final styleName = list.attr(Ns.text, 'style-name') ?? outer?.style;
    final level = math.min((outer?.level ?? 0) + 1, 10);
    if (outer == null) {
      final continues =
          list.attr(Ns.text, 'continue-numbering') == 'true' || list.attr(Ns.text, 'continue-list') != null;
      if (!continues) _counters.remove(styleName ?? '');
    }
    final context = _ListContext(styleName, level);
    final out = <Block>[];
    for (final item in list.childElements) {
      final header = item.isA(Ns.text, 'list-header');
      if (!header && !item.isA(Ns.text, 'list-item')) continue;
      var first = !header;
      for (final child in item.childElements) {
        if (child.isA(Ns.text, 'p') || child.isA(Ns.text, 'h')) {
          final style = styleName ?? _styles.listStyleOf('paragraph', child.attr(Ns.text, 'style-name'));
          final levelStyle = _levelStyle(style, level);
          String? label;
          if (first) {
            final start = int.tryParse(item.attr(Ns.text, 'start-value') ?? '');
            label = _count(style, level, levelStyle, start);
          }
          out.addAll(_paragraph(child, level: levelStyle, label: label ?? ''));
          first = false;
        } else {
          _block(child, context, out);
          first = false;
        }
      }
    }
    return out;
  }

  ListLevel _levelStyle(String? style, int level) {
    final levels = _styles.listStyle(style);
    return levels?[level] ?? ListLevel(bullet: true, labelStart: (level - 1) * 24.0, textStart: level * 24.0);
  }

  String _count(String? style, int level, ListLevel levelStyle, int? start) {
    final counts = _counters.putIfAbsent(style ?? '', () => List<int>.filled(11, 0));
    counts[level] = start ?? (counts[level] == 0 ? levelStyle.startValue : counts[level] + 1);
    for (var d = level + 1; d <= 10; d++) {
      counts[d] = 0;
    }
    if (levelStyle.bullet) return levelStyle.bulletChar;
    return _compose(_styles.listStyle(style) ?? const {}, counts, level, levelStyle);
  }

  String _compose(Map<int, ListLevel> levels, List<int> counts, int level, ListLevel levelStyle) {
    if (levelStyle.numFormat.isEmpty) return levelStyle.prefix + levelStyle.suffix;
    final from = math.max(1, level - levelStyle.displayLevels + 1);
    final parts = [
      for (var d = from; d <= level; d++)
        formatNumber(
          counts[d] == 0 ? (levels[d]?.startValue ?? 1) : counts[d],
          levels[d]?.numFormat ?? '1',
        ),
    ];
    return '${levelStyle.prefix}${parts.join('.')}${levelStyle.suffix}';
  }

  String? _headingLabel(XmlElement h, int level) {
    final levelStyle = _styles.outline[level];
    if (levelStyle == null || levelStyle.numFormat.isEmpty) return null;
    if (h.attr(Ns.text, 'is-list-header') == 'true') return null;
    if (h.attr(Ns.text, 'restart-numbering') == 'true') _outline[level] = 0;
    final start = int.tryParse(h.attr(Ns.text, 'start-value') ?? '');
    _outline[level] = start ?? (_outline[level] == 0 ? levelStyle.startValue : _outline[level] + 1);
    for (var d = level + 1; d <= 10; d++) {
      _outline[d] = 0;
    }
    return _compose(_styles.outline, _outline, level, levelStyle);
  }

  List<Block> _paragraph(XmlElement p, {ListLevel? level, String? label}) {
    final styleName = p.attr(Ns.text, 'style-name');
    final base = _styles.paragraphText(styleName, _base);
    var format = _styles.paragraphFormat(styleName, base, from: _paragraphBase);
    int? heading;
    final line = _Line();
    if (p.isA(Ns.text, 'h')) {
      heading = (int.tryParse(p.attr(Ns.text, 'outline-level') ?? '') ?? 1).clamp(1, 10);
      if (level == null) {
        final number = _headingLabel(p, heading);
        if (number != null && number.isNotEmpty) line.add('$number ', base, null);
      }
    }
    ListMarker? marker;
    if (level != null) {
      format = format.copyWith(marginLeft: level.textStart, indent: 0);
      var labelFormat = _styles.applyText(base, level.text);
      if (level.textStyle != null) {
        labelFormat = _styles.textFormat('text', level.textStyle, labelFormat);
      }
      marker = ListMarker(
        label ?? '',
        labelFormat,
        start: math.max(0, level.labelStart),
        width: math.max(0, level.textStart - math.max(0, level.labelStart)),
      );
    }
    _inline(p, base, null, line);
    line.trimEnd();
    final out = <Block>[];
    final master = _styles.masterPageOf(styleName);
    if (!_started && master != null) _firstMaster = master;
    if ((format.breakBefore || master != null) && _started && !_afterBreak) {
      out.add(const PageBreak());
    }
    final paragraph = ParagraphBlock(line.inlines, format, base, heading: heading, marker: marker);
    if (!(paragraph.isEmpty && line.extras.isNotEmpty && marker == null)) out.add(paragraph);
    out.addAll(line.extras);
    _started = true;
    _afterBreak = false;
    if (format.breakAfter) {
      out.add(const PageBreak());
      _afterBreak = true;
    }
    return out;
  }

  void _inline(XmlNode node, TextFormat format, String? link, _Line line) {
    if (_depth >= _maxDepth) return;
    _depth++;
    for (final c in node.children) {
      if (c is XmlText || c is XmlCDATA) {
        _text(c.value ?? '', format, link, line);
      } else if (c is XmlElement) {
        _inlineElement(c, format, link, line);
      }
    }
    _depth--;
  }

  void _inlineElement(XmlElement c, TextFormat format, String? link, _Line line) {
    final ns = c.name.namespaceUri;
    final local = c.name.local;
    if (ns == Ns.text) {
      switch (local) {
        case 'span':
          _inline(c, _styles.textFormat('text', c.attr(Ns.text, 'style-name'), format), link, line);
        case 'a':
          final style = c.attr(Ns.text, 'style-name');
          final linked = _styles.find('text', style) != null
              ? _styles.textFormat('text', style, format)
              : format.copyWith(underline: true, color: () => 0xFF0563C1);
          _inline(c, linked, c.attr(Ns.xlink, 'href'), line);
        case 's':
          final n = (int.tryParse(c.attr(Ns.text, 'c') ?? '') ?? 1).clamp(1, 1000);
          line.add(' ' * n, format, link);
          line.space = false;
        case 'tab':
          line.add('\t', format, link);
          line.space = false;
        case 'line-break':
          line.add('\n', format, link);
          line.space = true;
        case 'note':
          final citation = c.child(Ns.text, 'note-citation')?.innerText.trim();
          final label = citation == null || citation.isEmpty ? '${_notes.length + 1}' : citation;
          line.inlines.add(NoteRef(label, format));
          line.space = false;
          final body = c.child(Ns.text, 'note-body');
          _notes.add(Note(label, body == null ? const [] : _blocks(body, null)));
        case 'ruby':
          final base = c.child(Ns.text, 'ruby-base');
          if (base != null) _inline(base, format, link, line);
        case 'bookmark' ||
            'bookmark-start' ||
            'bookmark-end' ||
            'reference-mark' ||
            'reference-mark-start' ||
            'reference-mark-end' ||
            'change' ||
            'change-start' ||
            'change-end' ||
            'soft-page-break' ||
            'toc-mark' ||
            'toc-mark-start' ||
            'toc-mark-end' ||
            'alphabetical-index-mark' ||
            'alphabetical-index-mark-start' ||
            'alphabetical-index-mark-end' ||
            'user-index-mark' ||
            'user-index-mark-start' ||
            'user-index-mark-end' ||
            'number' ||
            'hidden-text' ||
            'hidden-paragraph' ||
            'tracked-changes':
          return;
        default:
          _inline(c, format, link, line);
      }
    } else if (ns == Ns.office && (local == 'annotation' || local == 'annotation-end')) {
      return;
    } else if (ns == Ns.draw && local == 'frame') {
      _frame(c, line);
    } else if (ns == Ns.draw && local == 'a') {
      _inline(c, format, c.attr(Ns.xlink, 'href'), line);
    } else {
      _inline(c, format, link, line);
    }
  }

  void _text(String raw, TextFormat format, String? link, _Line line) {
    var t = raw.replaceAll(_whitespace, ' ');
    if (line.space && t.startsWith(' ')) t = t.substring(1);
    if (t.isEmpty) return;
    line.add(t, format, link);
    line.space = t.endsWith(' ');
  }

  void _frame(XmlElement frame, _Line line) {
    final width = lengthPx(frame.attr(Ns.svg, 'width')) ?? lengthPx(frame.attr(Ns.fo, 'min-width'));
    final height = lengthPx(frame.attr(Ns.svg, 'height')) ?? lengthPx(frame.attr(Ns.fo, 'min-height'));
    final box = frame.child(Ns.draw, 'text-box');
    if (box != null) {
      line.extras.add(BoxBlock(_blocks(box, null), width: width));
      return;
    }
    final title = frame.child(Ns.svg, 'title')?.innerText.trim();
    final desc = frame.child(Ns.svg, 'desc')?.innerText.trim();
    final picture = Picture(
      bytes: image(frame),
      width: width,
      height: height,
      description: (title?.isNotEmpty ?? false) ? title : ((desc?.isNotEmpty ?? false) ? desc : null),
    );
    if (frame.attr(Ns.text, 'anchor-type') == 'as-char') {
      line.inlines.add(InlineImage(picture));
      line.space = false;
      return;
    }
    final graphic = _styles.merged('graphic', frame.attr(Ns.draw, 'style-name'), (s) => s.graphic);
    final align = switch (graphic['style:horizontal-pos']) {
      'left' || 'from-left' || 'inside' => HorizontalAlign.left,
      'right' || 'outside' => HorizontalAlign.right,
      _ => HorizontalAlign.center,
    };
    line.extras.add(PictureBlock(picture, align: align));
  }

  Uint8List? image(XmlElement frame) {
    for (final image in frame.childrenOf(Ns.draw, 'image')) {
      Uint8List? bytes;
      final binary = image.child(Ns.office, 'binary-data');
      if (binary != null) {
        try {
          bytes = base64.decode(binary.innerText.replaceAll(_whitespace, ''));
        } on FormatException {
          bytes = null;
        }
      } else {
        var href = image.attr(Ns.xlink, 'href') ?? '';
        if (href.startsWith('./')) href = href.substring(2);
        if (href.isEmpty || href.contains(':')) continue;
        try {
          bytes = _package.part(Uri.decodeFull(href));
        } on OdfDamagedException {
          bytes = null;
        }
      }
      if (bytes != null && isRaster(bytes)) return bytes;
    }
    return null;
  }

  List<Block> _table(XmlElement t) {
    final styleName = t.attr(Ns.table, 'style-name');
    final props = _styles.merged('table', styleName, (s) => s.table);
    final tableWidth = lengthPx(props['style:width']);
    final widths = <double?>[];
    final relative = <double?>[];
    final rows = <TableRowData>[];
    var headerRows = 0;

    void walk(XmlElement container, bool header) {
      for (final c in container.childElements) {
        if (c.name.namespaceUri != Ns.table) continue;
        switch (c.name.local) {
          case 'table-column':
            final repeat = int.tryParse(c.attr(Ns.table, 'number-columns-repeated') ?? '') ?? 1;
            final column = _styles.merged('table-column', c.attr(Ns.table, 'style-name'), (s) => s.column);
            final rel = column['style:rel-column-width'];
            for (var i = 0; i < repeat && widths.length < _maxColumns; i++) {
              widths.add(lengthPx(column['style:column-width']));
              relative.add(rel == null ? null : double.tryParse(rel.replaceAll('*', '')));
            }
          case 'table-columns' || 'table-header-columns' || 'table-column-group':
            walk(c, header);
          case 'table-header-rows':
            walk(c, true);
          case 'table-rows' || 'table-row-group':
            walk(c, header);
          case 'table-row':
            final repeat = int.tryParse(c.attr(Ns.table, 'number-rows-repeated') ?? '') ?? 1;
            final row = _row(c);
            for (var i = 0; i < repeat && rows.length < _maxRows; i++) {
              rows.add(row);
              if (header) headerRows++;
            }
        }
      }
    }

    final out = <Block>[];
    if (props['fo:break-before'] == 'page' && _started && !_afterBreak) out.add(const PageBreak());
    _depth++;
    walk(t, false);
    _depth--;
    final count = rows.fold(widths.length, (n, r) => math.max(n, r.cells.fold(0, (m, c) => m + c.span)));
    final columns = _columnWidths(widths, relative, count, tableWidth);
    out.add(
      TableBlock(
        columns,
        rows,
        headerRows: headerRows,
        marginLeft: lengthPx(props['fo:margin-left']) ?? 0,
      ),
    );
    _started = true;
    _afterBreak = false;
    return out;
  }

  List<double> _columnWidths(List<double?> widths, List<double?> relative, int count, double? tableWidth) {
    if (count == 0) return const [];
    final total = tableWidth ?? 624;
    if (widths.length >= count && widths.take(count).every((w) => w != null && w > 0)) {
      return [for (final w in widths.take(count)) w!];
    }
    if (relative.length >= count && relative.take(count).every((r) => r != null && r > 0)) {
      final sum = relative.take(count).fold<double>(0, (s, r) => s + r!);
      return [for (final r in relative.take(count)) total * r! / sum];
    }
    return List.filled(count, total / count);
  }

  TableRowData _row(XmlElement r) {
    final cells = <TableCellData>[];
    var skip = 0;
    for (final c in r.childElements) {
      final covered = c.isA(Ns.table, 'covered-table-cell');
      if (!covered && !c.isA(Ns.table, 'table-cell')) continue;
      final repeat = (int.tryParse(c.attr(Ns.table, 'number-columns-repeated') ?? '') ?? 1).clamp(1, 256);
      final props = _styles.merged('table-cell', c.attr(Ns.table, 'style-name'), (s) => s.cell);
      final background = parseColor(props['fo:background-color'] ?? '');
      final border = _hasBorder(props);
      final padding = lengthPx(props['fo:padding']) ?? 4;
      if (covered) {
        for (var i = 0; i < repeat && cells.length < _maxColumns; i++) {
          if (skip > 0) {
            skip--;
            continue;
          }
          cells.add(
            TableCellData(const [], covered: true, background: background, border: border, padding: padding),
          );
        }
        continue;
      }
      final span = (int.tryParse(c.attr(Ns.table, 'number-columns-spanned') ?? '') ?? 1).clamp(1, _maxColumns);
      final cell = TableCellData(
        _blocks(c, null),
        span: span,
        background: background,
        border: border,
        padding: padding,
      );
      for (var i = 0; i < repeat && cells.length < _maxColumns; i++) {
        cells.add(cell);
      }
      skip = span - 1;
    }
    return TableRowData(cells);
  }

  bool _hasBorder(Map<String, String> props) {
    for (final key in ['fo:border', 'fo:border-left', 'fo:border-right', 'fo:border-top', 'fo:border-bottom']) {
      final v = props[key];
      if (v != null && v != 'none' && !v.startsWith('0 ') && !v.startsWith('0pt') && !v.startsWith('0cm')) {
        return true;
      }
    }
    return false;
  }
}

bool isRaster(Uint8List b) {
  if (b.length < 12) return false;
  if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return true;
  if (b[0] == 0xFF && b[1] == 0xD8) return true;
  if (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return true;
  if (b[0] == 0x42 && b[1] == 0x4D) return true;
  return b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 && b[8] == 0x57 && b[9] == 0x45;
}

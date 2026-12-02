// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:two_dimensional_scrollables/two_dimensional_scrollables.dart';

import '../fonts.dart';
import '../text/model.dart';
import 'model.dart';

const _paper = Color(0xFFFFFFFF);
const _headerHeight = 22.0;
const _padding = 3.0;

class _Merge {
  const _Merge(this.row, this.column, this.rows, this.columns);

  final int row;
  final int column;
  final int rows;
  final int columns;

  bool contains(int r, int c) => r >= row && r < row + rows && c >= column && c < column + columns;
}

class _RowLayout {
  final spills = <_Merge>[];
  final tooWide = <int>{};
  final runOns = <int, ({int anchor, double offset})>{};
}

class SheetView extends StatefulWidget {
  const SheetView({
    super.key,
    required this.sheet,
    this.onLink,
    this.headerColor = const Color(0xFFF1F3F4),
    this.headerTextColor = const Color(0xFF5F6368),
    this.gridColor = const Color(0xFFDADCE0),
  });

  final Sheet sheet;
  final ValueChanged<String>? onLink;
  final Color headerColor;
  final Color headerTextColor;
  final Color gridColor;

  @override
  State<SheetView> createState() => _SheetViewState();
}

class _SheetViewState extends State<SheetView> {
  late List<_Merge> _merges;
  late double _headerWidth;
  final _layouts = <int, _RowLayout>{};

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didUpdateWidget(SheetView old) {
    super.didUpdateWidget(old);
    if (!identical(old.sheet, widget.sheet)) _prepare();
  }

  void _prepare() {
    final sheet = widget.sheet;
    _layouts.clear();
    _merges = [
      for (final (r, cells) in sheet.rows.indexed)
        for (final (c, cell) in cells.indexed)
          if (cell != null && (cell.rowSpan > 1 || cell.columnSpan > 1))
            _Merge(
              r,
              c,
              math.min(cell.rowSpan, sheet.rows.length - r),
              math.min(cell.columnSpan, sheet.columnWidths.length - c),
            ),
    ];
    final last = sheet.rowNumbers.isEmpty ? 1 : sheet.rowNumbers.last + 100;
    _headerWidth = math.max(32, _measure(TextSpan(text: '$last', style: _headerStyle)).width + 12);
  }

  TextStyle get _headerStyle => TextStyle(fontSize: 12, color: widget.headerTextColor);

  _Merge? _mergeAt(int r, int c) {
    for (final m in _merges) {
      if (m.contains(r, c)) return m;
    }
    for (final m in _layout(r).spills) {
      if (m.contains(r, c)) return m;
    }
    return null;
  }

  _RowLayout _layout(int r) => _layouts[r] ??= _computeLayout(r);

  _RowLayout _computeLayout(int r) {
    final sheet = widget.sheet;
    final layout = _RowLayout();
    if (r >= sheet.rows.length) return layout;
    final cells = sheet.rows[r];
    final widths = sheet.columnWidths;
    bool merged(int c) => _merges.any((m) => m.contains(r, c));
    for (var c = 0; c < cells.length; c++) {
      final cell = cells[c];
      if (cell == null || cell.isEmpty || cell.style.wrap || merged(c)) continue;
      final needed = _measure(_text(cell)).width + 2 * _padding + cell.style.indent;
      if (needed <= widths[c]) continue;
      if (cell.kind == CellKind.number) {
        layout.tooWide.add(c);
        continue;
      }
      if (_align(cell) != TextAlign.left || cell.paragraphs.length > 1) continue;
      bool free(int next) => (next >= cells.length || cells[next] == null) && !merged(next);
      final limit = c < sheet.frozenColumns ? sheet.frozenColumns : widths.length;
      var span = 1;
      var width = widths[c];
      while (width < needed && c + span < limit && free(c + span)) {
        width += widths[c + span];
        span++;
      }
      if (span > 1) layout.spills.add(_Merge(r, c, 1, span));
      final start = c + span;
      final offset = width;
      var next = start;
      while (width < needed && next < widths.length && free(next)) {
        width += widths[next++];
      }
      if (next > start) {
        layout.spills.add(_Merge(r, start, 1, next - start));
        layout.runOns[start] = (anchor: c, offset: offset);
      }
    }
    return layout;
  }

  static Size _measure(TextSpan span) {
    final painter = TextPainter(text: span, textDirection: TextDirection.ltr)..layout();
    final size = painter.size;
    painter.dispose();
    return size;
  }

  static TextSpan _text(GridCell cell) => TextSpan(
    style: textStyleFor(cell.style.text),
    children: [
      for (final (i, paragraph) in cell.paragraphs.indexed) ...[
        if (i > 0) const TextSpan(text: '\n'),
        for (final inline in paragraph)
          if (inline case TextRun(:final text, :final format))
            TextSpan(text: format.uppercase ? text.toUpperCase() : text, style: textStyleFor(format)),
      ],
    ],
  );

  static TextAlign _align(GridCell cell) => switch (cell.style.align) {
    null => cell.kind == CellKind.number ? TextAlign.right : TextAlign.left,
    HorizontalAlign.start || HorizontalAlign.left => TextAlign.left,
    HorizontalAlign.end || HorizontalAlign.right => TextAlign.right,
    HorizontalAlign.center => TextAlign.center,
    HorizontalAlign.justify => TextAlign.justify,
  };

  @override
  Widget build(BuildContext context) {
    final sheet = widget.sheet;
    return LayoutBuilder(
      builder: (context, constraints) {
        final widths = sheet.columnWidths;
        final heights = sheet.rowHeights;
        final shownWidth = widths.fold(_headerWidth, (s, w) => s + w);
        final shownHeight = heights.fold(_headerHeight, (s, h) => s + h);
        final extraColumns = math.max(0, ((constraints.maxWidth - shownWidth) / 86).ceil());
        final extraRows = math.max(0, ((constraints.maxHeight - shownHeight) / 17).ceil());
        return ColoredBox(
          color: _paper,
          child: DefaultTextStyle(
            style: const TextStyle(),
            child: TableView.builder(
              diagonalDragBehavior: DiagonalDragBehavior.free,
              pinnedRowCount: 1 + sheet.frozenRows,
              pinnedColumnCount: 1 + sheet.frozenColumns,
              rowCount: 1 + heights.length + extraRows,
              columnCount: 1 + widths.length + extraColumns,
              columnBuilder: (i) => TableSpan(
                extent: FixedTableSpanExtent(
                  i == 0
                      ? _headerWidth
                      : i <= widths.length
                      ? math.max(4, widths[i - 1])
                      : 86,
                ),
              ),
              rowBuilder: (i) => TableSpan(
                extent: FixedTableSpanExtent(
                  i == 0
                      ? _headerHeight
                      : i <= heights.length
                      ? math.max(4, heights[i - 1])
                      : 17,
                ),
              ),
              cellBuilder: (context, vicinity) => _cell(vicinity.row, vicinity.column),
            ),
          ),
        );
      },
    );
  }

  TableViewCell _cell(int row, int column) {
    final sheet = widget.sheet;
    final grid = BorderSide(color: widget.gridColor);
    if (row == 0 || column == 0) {
      final label = row == 0 && column == 0
          ? ''
          : row == 0
          ? columnLabel(_number(sheet.columnNumbers, column - 1))
          : '${_number(sheet.rowNumbers, row - 1) + 1}';
      return TableViewCell(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: widget.headerColor,
            border: Border(right: grid, bottom: grid),
          ),
          child: Center(child: Text(label, style: _headerStyle, maxLines: 1)),
        ),
      );
    }
    final r = row - 1;
    final c = column - 1;
    final merge = _mergeAt(r, c);
    final anchorRow = merge?.row ?? r;
    final anchorColumn = merge?.column ?? c;
    final cell = sheet.cell(anchorRow, anchorColumn);
    final runOn = merge == null ? null : _layout(r).runOns[merge.column];
    final child = runOn == null
        ? _content(cell, anchorRow, anchorColumn, merge, grid)
        : _runOn(sheet.cell(r, runOn.anchor)!, merge!, runOn.offset, grid);
    if (merge == null) return TableViewCell(child: child);
    return TableViewCell(
      rowMergeStart: merge.row + 1,
      rowMergeSpan: merge.rows,
      columnMergeStart: merge.column + 1,
      columnMergeSpan: merge.columns,
      child: child,
    );
  }

  int _number(List<int> numbers, int index) =>
      index < numbers.length ? numbers[index] : (numbers.isEmpty ? -1 : numbers.last) + index - numbers.length + 1;

  Widget _content(GridCell? cell, int r, int c, _Merge? merge, BorderSide grid) {
    final spill = merge != null && !_merges.contains(merge);
    final runsOn = _layout(r).runOns.containsKey(c + (merge?.columns ?? 1));
    final box = _box(cell?.style, grid, openRight: spill || runsOn);
    if (cell == null || cell.isEmpty) return box;
    final tooWide = merge == null && _layout(r).tooWide.contains(c);
    final text = _placed(cell, tooWide: tooWide, openRight: runsOn);
    final ownWidth = widget.sheet.columnWidths[c];
    return Stack(
      fit: StackFit.expand,
      children: [
        if (spill) ...[
          Positioned(left: 0, top: 0, bottom: 0, width: ownWidth, child: box),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(border: Border(right: runsOn ? BorderSide.none : grid, bottom: grid)),
            ),
          ),
        ] else
          box,
        ClipRect(child: text),
      ],
    );
  }

  Widget _runOn(GridCell anchor, _Merge merge, double offset, BorderSide grid) {
    final sheet = widget.sheet;
    final end = merge.column + merge.columns;
    final columns = [for (var c = merge.column; c < end; c++) c];
    final lefts = [0.0];
    for (final c in columns) {
      lefts.add(lefts.last + sheet.columnWidths[c]);
    }
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.hardEdge,
      children: [
        for (final (i, c) in columns.indexed)
          Positioned(
            left: lefts[i],
            top: 0,
            bottom: 0,
            width: lefts[i + 1] - lefts[i],
            child: _box(sheet.cell(merge.row, c)?.style, grid, openRight: c < end - 1),
          ),
        Positioned(
          left: -offset,
          top: 0,
          bottom: 0,
          width: offset + lefts.last,
          child: _placed(anchor, tooWide: false, linked: false),
        ),
      ],
    );
  }

  Widget _box(CellStyle? style, BorderSide grid, {required bool openRight}) {
    BorderSide side(CellBorder? b, BorderSide fallback) =>
        b == null ? fallback : BorderSide(color: Color(b.color), width: math.max(1, b.width));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style?.background == null ? null : Color(style!.background!),
        border: Border(
          top: side(style?.top, BorderSide.none),
          left: side(style?.left, BorderSide.none),
          right: side(style?.right, openRight ? BorderSide.none : grid),
          bottom: side(style?.bottom, grid),
        ),
      ),
    );
  }

  Widget _placed(GridCell cell, {required bool tooWide, bool openRight = false, bool linked = true}) {
    final align = _align(cell);
    Widget text = Text.rich(
      tooWide ? TextSpan(text: '###', style: textStyleFor(cell.style.text)) : _text(cell),
      textAlign: align,
      softWrap: cell.style.wrap,
      overflow: TextOverflow.clip,
    );
    text = Padding(
      padding: EdgeInsets.only(left: _padding + cell.style.indent, right: openRight ? 0 : _padding),
      child: Align(
        alignment: Alignment(switch (align) {
          TextAlign.right => 1,
          TextAlign.center => 0,
          _ => -1,
        }, switch (cell.style.vertical) {
          VerticalAlign.top => -1,
          VerticalAlign.middle => 0,
          VerticalAlign.bottom => 1,
        }),
        child: text,
      ),
    );
    final link = linked ? _firstLink(cell) : null;
    if (link != null && widget.onLink != null) {
      text = GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => widget.onLink!(link), child: text);
    }
    return text;
  }

  static String? _firstLink(GridCell cell) {
    for (final p in cell.paragraphs) {
      for (final i in p) {
        if (i is TextRun && i.link != null) return i.link;
      }
    }
    return null;
  }
}

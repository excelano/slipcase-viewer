// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;

import 'model.dart';

const maxSheetRows = 100000;
const maxSheetColumns = 1024;
const defaultColumnWidth = 0.8925 * 96;
const defaultRowHeight = 0.1783 * 96;

class SheetColumn {
  const SheetColumn(this.width, this.hidden);

  final double width;
  final bool hidden;
}

class SheetRow {
  SheetRow(this.height, this.hidden, this.cells, this.lastContent, this.rowSpans);

  final double height;
  final bool hidden;
  final List<GridCell?> cells;
  final int lastContent;
  final bool rowSpans;

  bool get hasContent => lastContent >= 0;
}

class SheetBuilder<C extends SheetColumn> {
  SheetBuilder(this.name);

  final String name;
  final columns = <C>[];
  final rows = <SheetRow>[];
  final _pending = <(SheetRow, int)>[];
  var truncated = false;

  bool get full => rows.length >= maxSheetRows;

  void addColumn(C column, int repeat) {
    for (var i = 0; i < repeat && columns.length < maxSheetColumns; i++) {
      columns.add(column);
    }
  }

  void addRow(SheetRow row, int repeat) {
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

  Sheet finish({int frozenRows = 0, int frozenColumns = 0, double columnWidth = defaultColumnWidth}) {
    if (rows.isEmpty) return Sheet(name);
    final used = math.min(maxSheetColumns, rows.fold(0, (n, r) => math.max(n, r.lastContent + 1)));
    final visibleColumns = [
      for (var c = 0; c < used; c++)
        if (c >= columns.length || !columns[c].hidden) c,
    ];
    final visibleRows = [
      for (var r = 0; r < rows.length; r++)
        if (!rows[r].hidden) r,
    ];
    final frozenColumnCount = visibleColumns.where((c) => c < frozenColumns).length;
    final frozenRowCount = visibleRows.where((r) => r < frozenRows).length;

    int visibleBetween(List<int> visible, int from, int to) {
      var n = 0;
      for (final i in visible) {
        if (i >= to) break;
        if (i >= from) n++;
      }
      return n;
    }

    final shared = <SheetRow, List<GridCell?>>{};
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
    _splitAtFrozen(out, frozenRowCount, frozenColumnCount);
    return Sheet(
      name,
      columnWidths: [for (final c in visibleColumns) c < columns.length ? columns[c].width : columnWidth],
      rowHeights: [for (final r in visibleRows) rows[r].height],
      columnNumbers: visibleColumns,
      rowNumbers: visibleRows,
      rows: out,
      frozenRows: frozenRowCount,
      frozenColumns: frozenColumnCount,
      truncated: truncated,
    );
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

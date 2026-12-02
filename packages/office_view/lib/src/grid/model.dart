// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import '../text/model.dart';

enum VerticalAlign { top, middle, bottom }

enum CellKind { text, number }

class CellBorder {
  const CellBorder(this.width, this.color);

  final double width;
  final int color;
}

class CellStyle {
  const CellStyle({
    this.text = const TextFormat(kind: FontKind.sans, size: 10),
    this.align,
    this.vertical = VerticalAlign.bottom,
    this.background,
    this.top,
    this.right,
    this.bottom,
    this.left,
    this.wrap = false,
    this.indent = 0,
  });

  final TextFormat text;
  final HorizontalAlign? align;
  final VerticalAlign vertical;
  final int? background;
  final CellBorder? top;
  final CellBorder? right;
  final CellBorder? bottom;
  final CellBorder? left;
  final bool wrap;
  final double indent;
}

class GridCell {
  const GridCell({
    this.paragraphs = const [],
    this.kind = CellKind.text,
    this.style = const CellStyle(),
    this.rowSpan = 1,
    this.columnSpan = 1,
  });

  final List<List<Inline>> paragraphs;
  final CellKind kind;
  final CellStyle style;
  final int rowSpan;
  final int columnSpan;

  bool get isEmpty => paragraphs.every((p) => p.isEmpty);

  String get plainText => [
    for (final p in paragraphs)
      p.map((i) => switch (i) {
        TextRun(:final text) => text,
        NoteRef(:final citation) => citation,
        InlineImage() => '',
      }).join(),
  ].join('\n');
}

class Sheet {
  const Sheet(
    this.name, {
    this.columnWidths = const [],
    this.rowHeights = const [],
    this.columnNumbers = const [],
    this.rowNumbers = const [],
    this.rows = const [],
    this.frozenRows = 0,
    this.frozenColumns = 0,
    this.truncated = false,
  });

  final String name;
  final List<double> columnWidths;
  final List<double> rowHeights;
  final List<int> columnNumbers;
  final List<int> rowNumbers;
  final List<List<GridCell?>> rows;
  final int frozenRows;
  final int frozenColumns;
  final bool truncated;

  bool get isEmpty => rows.isEmpty || columnWidths.isEmpty;

  GridCell? cell(int row, int column) {
    if (row >= rows.length) return null;
    final cells = rows[row];
    return column < cells.length ? cells[column] : null;
  }
}

class Workbook {
  const Workbook(this.sheets, {this.active = 0});

  final List<Sheet> sheets;
  final int active;
}

String columnLabel(int index) {
  final letters = <int>[];
  for (var n = index + 1; n > 0; n = (n - 1) ~/ 26) {
    letters.add(65 + (n - 1) % 26);
  }
  return String.fromCharCodes(letters.reversed);
}

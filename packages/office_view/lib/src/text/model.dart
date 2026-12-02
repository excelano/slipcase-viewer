// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:typed_data';

enum FontKind { sans, serif, mono }

enum HorizontalAlign { start, end, left, right, center, justify }

enum Shift { none, superscript, subscript }

class TextFormat {
  const TextFormat({
    this.family,
    this.kind = FontKind.serif,
    this.size = 12,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.color,
    this.background,
    this.shift = Shift.none,
    this.uppercase = false,
  });

  final String? family;
  final FontKind kind;
  final double size;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool strike;
  final int? color;
  final int? background;
  final Shift shift;
  final bool uppercase;

  TextFormat copyWith({
    String? family,
    FontKind? kind,
    double? size,
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strike,
    int? Function()? color,
    int? Function()? background,
    Shift? shift,
    bool? uppercase,
  }) => TextFormat(
    family: family ?? this.family,
    kind: kind ?? this.kind,
    size: size ?? this.size,
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    underline: underline ?? this.underline,
    strike: strike ?? this.strike,
    color: color == null ? this.color : color(),
    background: background == null ? this.background : background(),
    shift: shift ?? this.shift,
    uppercase: uppercase ?? this.uppercase,
  );
}

class ParagraphFormat {
  const ParagraphFormat({
    this.align = HorizontalAlign.start,
    this.marginLeft = 0,
    this.marginRight = 0,
    this.marginTop = 0,
    this.marginBottom = 0,
    this.indent = 0,
    this.lineHeight,
    this.background,
    this.breakBefore = false,
    this.breakAfter = false,
    this.rtl = false,
  });

  final HorizontalAlign align;
  final double marginLeft;
  final double marginRight;
  final double marginTop;
  final double marginBottom;
  final double indent;
  final double? lineHeight;
  final int? background;
  final bool breakBefore;
  final bool breakAfter;
  final bool rtl;

  ParagraphFormat copyWith({
    HorizontalAlign? align,
    double? marginLeft,
    double? marginRight,
    double? marginTop,
    double? marginBottom,
    double? indent,
    double? Function()? lineHeight,
    int? Function()? background,
    bool? breakBefore,
    bool? breakAfter,
    bool? rtl,
  }) => ParagraphFormat(
    align: align ?? this.align,
    marginLeft: marginLeft ?? this.marginLeft,
    marginRight: marginRight ?? this.marginRight,
    marginTop: marginTop ?? this.marginTop,
    marginBottom: marginBottom ?? this.marginBottom,
    indent: indent ?? this.indent,
    lineHeight: lineHeight == null ? this.lineHeight : lineHeight(),
    background: background == null ? this.background : background(),
    breakBefore: breakBefore ?? this.breakBefore,
    breakAfter: breakAfter ?? this.breakAfter,
    rtl: rtl ?? this.rtl,
  );
}

sealed class Inline {
  const Inline();
}

final class TextRun extends Inline {
  const TextRun(this.text, this.format, {this.link});

  final String text;
  final TextFormat format;
  final String? link;
}

final class NoteRef extends Inline {
  const NoteRef(this.citation, this.format);

  final String citation;
  final TextFormat format;
}

final class InlineImage extends Inline {
  const InlineImage(this.image);

  final Picture image;
}

class Picture {
  const Picture({this.bytes, this.width, this.height, this.description});

  final Uint8List? bytes;
  final double? width;
  final double? height;
  final String? description;
}

class ListMarker {
  const ListMarker(this.label, this.format, {required this.start, required this.width});

  final String label;
  final TextFormat format;
  final double start;
  final double width;
}

sealed class Block {
  const Block();
}

final class ParagraphBlock extends Block {
  const ParagraphBlock(
    this.inlines,
    this.format,
    this.base, {
    this.heading,
    this.marker,
  });

  final List<Inline> inlines;
  final ParagraphFormat format;
  final TextFormat base;
  final int? heading;
  final ListMarker? marker;

  bool get isEmpty => inlines.every((i) => i is TextRun && i.text.isEmpty);
}

final class TableBlock extends Block {
  const TableBlock(this.columns, this.rows, {this.headerRows = 0, this.marginLeft = 0});

  final List<double> columns;
  final List<TableRowData> rows;
  final int headerRows;
  final double marginLeft;
}

class TableRowData {
  const TableRowData(this.cells, {this.height = 0});

  final List<TableCellData> cells;
  final double height;
}

class TableCellData {
  const TableCellData(
    this.blocks, {
    this.span = 1,
    this.covered = false,
    this.background,
    this.border = false,
    this.padding = 4,
    double? verticalPadding,
  }) : verticalPadding = verticalPadding ?? padding;

  final List<Block> blocks;
  final int span;
  final bool covered;
  final int? background;
  final bool border;
  final double padding;
  final double verticalPadding;
}

final class PictureBlock extends Block {
  const PictureBlock(this.picture, {this.align = HorizontalAlign.center});

  final Picture picture;
  final HorizontalAlign align;
}

final class BoxBlock extends Block {
  const BoxBlock(this.blocks, {this.width});

  final List<Block> blocks;
  final double? width;
}

final class PageBreak extends Block {
  const PageBreak();
}

class Note {
  const Note(this.citation, this.blocks);

  final String citation;
  final List<Block> blocks;
}

class FlowDocument {
  const FlowDocument(this.blocks, {this.notes = const [], this.textWidth, this.base = const TextFormat()});

  final List<Block> blocks;
  final List<Note> notes;
  final double? textWidth;
  final TextFormat base;
}

// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:office_view/office_view.dart';

String dump(FlowDocument doc) {
  final out = StringBuffer();
  void blocks(List<Block> list, String indent) {
    for (final b in list) {
      switch (b) {
        case ParagraphBlock(:final inlines, :final heading, :final marker):
          final text = inlines
              .map(
                (i) => switch (i) {
                  TextRun(:final text, :final format, :final link) =>
                    '${format.bold ? '**' : ''}$text${format.bold ? '**' : ''}${link == null ? '' : '<$link>'}',
                  NoteRef(:final citation) => '[^$citation]',
                  InlineImage() => '[image]',
                },
              )
              .join();
          final prefix = heading != null ? '${'#' * heading} ' : (marker != null ? '${marker.label} ' : '');
          out.writeln('$indent$prefix$text');
        case TableBlock(:final rows, :final columns):
          out.writeln('${indent}table ${columns.length} columns');
          for (final r in rows) {
            out.writeln('$indent  row');
            for (final c in r.cells) {
              out.writeln('$indent    cell span ${c.span}${c.covered ? ' covered' : ''}');
              blocks(c.blocks, '$indent      ');
            }
          }
        case PictureBlock(:final picture):
          out.writeln('${indent}picture ${picture.bytes?.length ?? 'missing'} ${picture.description ?? ''}');
        case BoxBlock(blocks: final inner):
          out.writeln('${indent}box');
          blocks(inner, '$indent  ');
        case PageBreak():
          out.writeln('$indent---');
      }
    }
  }

  blocks(doc.blocks, '');
  for (final n in doc.notes) {
    out.writeln('note ${n.citation}');
    blocks(n.blocks, '  ');
  }
  return out.toString();
}

String dumpSheet(Sheet sheet) {
  final out = StringBuffer(
    '${sheet.name}: ${sheet.rows.length}x${sheet.columnWidths.length} frozen ${sheet.frozenRows}/${sheet.frozenColumns}\n',
  );
  for (final (r, cells) in sheet.rows.indexed) {
    final shown = [
      for (final (c, cell) in cells.indexed)
        if (cell != null && (!cell.isEmpty || cell.rowSpan > 1 || cell.columnSpan > 1))
          '${columnLabel(sheet.columnNumbers[c])}${sheet.rowNumbers[r] + 1}'
              '${cell.rowSpan > 1 || cell.columnSpan > 1 ? '(${cell.rowSpan}x${cell.columnSpan})' : ''}'
              '=${cell.plainText}',
    ];
    if (shown.isNotEmpty) out.writeln('  ${shown.join(' | ')}');
  }
  return out.toString();
}

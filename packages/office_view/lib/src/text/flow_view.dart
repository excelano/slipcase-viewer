// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../fonts.dart';
import 'model.dart';

const _paper = Color(0xFFFFFFFF);
const _rule = Color(0xFFBDBDBD);
const _defaultTextWidth = 624.0;
final _space = RegExp(r'\s+');

class FlowView extends StatelessWidget {
  const FlowView({
    super.key,
    required this.document,
    this.onLink,
    this.notesTitle = 'Notes',
    this.backdrop = const Color(0xFFE0E0E0),
    this.padding = EdgeInsets.zero,
  });

  final FlowDocument document;
  final ValueChanged<String>? onLink;
  final String notesTitle;
  final Color backdrop;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textWidth = document.textWidth ?? _defaultTextWidth;
        final wide = constraints.maxWidth >= textWidth + 2 * 56;
        final margin = wide ? 56.0 : 16.0;
        final width = math.min(constraints.maxWidth - 2 * margin, textWidth);
        final page = _Page(
          width: width,
          scale: math.min(1, width / textWidth),
          onLink: onLink,
        );
        final items = <Widget Function()>[
          for (final block in document.blocks) () => page.block(block),
          if (document.notes.isNotEmpty) ...[
            () => Padding(
              padding: const EdgeInsets.only(top: 24, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(height: 1, width: width / 3, color: _rule),
                  const SizedBox(height: 8),
                  Text(notesTitle, style: page.textStyle(document.base).copyWith(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            for (final note in document.notes) () => page.note(note, document.base),
          ],
        ];
        final side = (constraints.maxWidth - width) / 2 - margin;
        return ColoredBox(
          color: wide ? backdrop : _paper,
          child: DefaultTextStyle(
            style: page.textStyle(document.base),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: padding.add(EdgeInsets.symmetric(horizontal: side, vertical: wide ? 24 : 0)),
                  sliver: DecoratedSliver(
                    decoration: const BoxDecoration(color: _paper),
                    sliver: SliverPadding(
                      padding: EdgeInsets.all(margin),
                      sliver: SliverList.builder(
                        itemCount: items.length,
                        itemBuilder: (context, i) => items[i](),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class BlockColumn extends StatelessWidget {
  const BlockColumn({super.key, required this.blocks, this.onLink});

  final List<Block> blocks;
  final ValueChanged<String>? onLink;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final page = _Page(width: constraints.maxWidth, scale: 1, onLink: onLink);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [for (final b in blocks) page.block(b)],
      );
    },
  );
}

class _Page {
  const _Page({required this.width, required this.scale, required this.onLink});

  final double width;
  final double scale;
  final ValueChanged<String>? onLink;

  TextStyle textStyle(TextFormat f, {double? height}) => textStyleFor(f, height: height);

  Widget block(Block block) => switch (block) {
    ParagraphBlock() => _ParagraphView(block, this),
    TableBlock() => _TableView(block, this),
    PictureBlock(:final picture, :final align) => Align(
      alignment: switch (align) {
        HorizontalAlign.left || HorizontalAlign.start => Alignment.centerLeft,
        HorizontalAlign.right || HorizontalAlign.end => Alignment.centerRight,
        _ => Alignment.center,
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: _PictureView(picture, maxWidth: width),
      ),
    ),
    BoxBlock(:final blocks, width: final boxWidth) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        width: boxWidth == null ? null : math.min(boxWidth * scale, width),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(border: Border.all(color: _rule)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final b in blocks) this.block(b)],
        ),
      ),
    ),
    PageBreak() => const _PageBreakView(),
  };

  Widget note(Note note, TextFormat base) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 28,
          child: Text(note.citation, style: textStyle(base).copyWith(fontSize: base.size * pointToPixel * 0.8)),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final b in note.blocks) block(b)],
          ),
        ),
      ],
    ),
  );
}

class _PageBreakView extends StatelessWidget {
  const _PageBreakView();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Container(height: 1, color: _rule),
  );
}

class _ParagraphView extends StatefulWidget {
  const _ParagraphView(this.block, this.page);

  final ParagraphBlock block;
  final _Page page;

  @override
  State<_ParagraphView> createState() => _ParagraphViewState();
}

class _ParagraphViewState extends State<_ParagraphView> {
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    _dispose();
    super.dispose();
  }

  void _dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _dispose();
    final b = widget.block;
    final page = widget.page;
    final f = b.format;
    final scale = page.scale;
    final spans = <InlineSpan>[
      if (f.indent > 0 && b.marker == null) WidgetSpan(child: SizedBox(width: f.indent * scale)),
      for (final i in b.inlines) _span(i),
    ];
    if (b.inlines.isEmpty) {
      spans.add(TextSpan(text: '​', style: page.textStyle(b.base)));
    }
    final direction = f.rtl ? TextDirection.rtl : TextDirection.ltr;
    final text = Text.rich(
      TextSpan(children: spans),
      textDirection: direction,
      style: page.textStyle(b.base, height: f.lineHeight),
      textAlign: switch (f.align) {
        HorizontalAlign.start => TextAlign.start,
        HorizontalAlign.end => TextAlign.end,
        HorizontalAlign.left => TextAlign.left,
        HorizontalAlign.right => TextAlign.right,
        HorizontalAlign.center => TextAlign.center,
        HorizontalAlign.justify => TextAlign.justify,
      },
    );
    final marker = b.marker;
    Widget body;
    if (marker == null) {
      body = Padding(
        padding: EdgeInsetsDirectional.only(
          start: _clamp(f.marginLeft * scale, page.width),
          end: _clamp(f.marginRight * scale, page.width),
        ).resolve(direction),
        child: text,
      );
    } else {
      body = Row(
        textDirection: direction,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          SizedBox(width: _clamp(marker.start * scale, page.width)),
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: marker.width * scale),
            child: Padding(
              padding: EdgeInsets.only(right: marker.label.isEmpty ? 0 : 6),
              child: Text(marker.label, style: page.textStyle(marker.format, height: f.lineHeight)),
            ),
          ),
          Expanded(child: text),
        ],
      );
    }
    if (f.background != null) body = ColoredBox(color: Color(f.background!), child: body);
    body = Padding(
      padding: EdgeInsets.only(top: f.marginTop, bottom: f.marginBottom),
      child: body,
    );
    return b.heading == null ? body : Semantics(header: true, child: body);
  }

  double _clamp(double value, double width) => value.clamp(0, width * 0.4);

  InlineSpan _span(Inline inline) {
    final page = widget.page;
    switch (inline) {
      case TextRun(:final text, :final format, :final link):
        final shown = format.uppercase ? text.toUpperCase() : text;
        if (format.shift != Shift.none) return _shifted(shown, format);
        TapGestureRecognizer? recognizer;
        if (link != null && page.onLink != null) {
          recognizer = TapGestureRecognizer()..onTap = () => page.onLink!(link);
          _recognizers.add(recognizer);
        }
        return TextSpan(
          text: shown.replaceAll('\t', ' '),
          style: page.textStyle(format),
          recognizer: recognizer,
          mouseCursor: recognizer == null ? null : SystemMouseCursors.click,
        );
      case NoteRef(:final citation, :final format):
        return _shifted(citation, format.copyWith(shift: Shift.superscript));
      case InlineImage(:final image):
        return WidgetSpan(
          alignment: PlaceholderAlignment.bottom,
          child: _PictureView(image, maxWidth: page.width),
        );
    }
  }

  InlineSpan _shifted(String text, TextFormat format) {
    final style = widget.page.textStyle(format);
    final lift = format.size * pointToPixel * (format.shift == Shift.superscript ? -0.35 : 0.15);
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Transform.translate(offset: Offset(0, lift), child: Text(text, style: style)),
    );
  }
}

class _PictureView extends StatelessWidget {
  const _PictureView(this.picture, {required this.maxWidth});

  final Picture picture;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final w = picture.width;
    final h = picture.height;
    double? width;
    double? height;
    if (w != null && w > 0) {
      width = math.min(w, maxWidth);
      if (h != null && h > 0) height = h * width / w;
    }
    final bytes = picture.bytes;
    final placeholder = _placeholder(width ?? math.min(160, maxWidth), height ?? 90);
    if (bytes == null) return placeholder;
    return Image.memory(
      bytes,
      width: width,
      height: height,
      fit: BoxFit.contain,
      semanticLabel: picture.description,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => placeholder,
    );
  }

  Widget _placeholder(double width, double height) => Container(
    width: width,
    height: height,
    alignment: Alignment.center,
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: const Color(0xFFF2F2F2),
      border: Border.all(color: _rule),
    ),
    child: Text(
      picture.description ?? '',
      textAlign: TextAlign.center,
      overflow: TextOverflow.fade,
      style: const TextStyle(fontSize: 12, color: Color(0xFF616161)),
    ),
  );
}

class _TableView extends StatelessWidget {
  const _TableView(this.table, this.page);

  final TableBlock table;
  final _Page page;

  @override
  Widget build(BuildContext context) {
    final columns = table.columns;
    if (columns.isEmpty || table.rows.isEmpty) return const SizedBox.shrink();
    final indent = (table.marginLeft * page.scale).clamp(0.0, page.width * 0.4);
    final available = page.width - indent;
    final natural = columns.fold<double>(0, (s, w) => s + w);
    final factor = natural <= available ? 1.0 : available / natural;
    final floors = _floors(context);
    final widths = [for (var i = 0; i < columns.length; i++) math.max(columns[i] * factor, floors[i])];
    final excess = widths.fold<double>(0, (s, w) => s + w) - available;
    var scroll = false;
    if (excess > 0) {
      final slack = [for (var i = 0; i < widths.length; i++) math.max(0.0, widths[i] - floors[i])];
      final spare = slack.fold<double>(0, (s, w) => s + w);
      if (spare >= excess) {
        for (var i = 0; i < widths.length; i++) {
          widths[i] -= excess * slack[i] / spare;
        }
      } else {
        scroll = true;
      }
    }
    final rows = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [for (final row in table.rows) _row(row, widths)],
    );
    return Padding(
      padding: EdgeInsets.only(left: indent, top: 4, bottom: 4),
      child: scroll
          ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: rows)
          : rows,
    );
  }

  List<double> _floors(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final floors = List<double>.filled(table.columns.length, 24);
    for (final row in table.rows) {
      var column = 0;
      for (final cell in row.cells) {
        if (column >= floors.length) break;
        if (cell.span == 1) {
          final word = _longestWord(cell.blocks, scaler);
          floors[column] = math.max(floors[column], word + 2 * math.min(cell.padding, 8) + 1);
        }
        column += cell.span;
      }
    }
    return floors;
  }

  double _longestWord(List<Block> blocks, TextScaler scaler) {
    var widest = 0.0;
    for (final block in blocks) {
      if (block is! ParagraphBlock) continue;
      for (final run in block.inlines.whereType<TextRun>()) {
        final word = run.text.split(_space).fold('', (a, b) => b.length > a.length ? b : a);
        if (word.isEmpty) continue;
        final painter = TextPainter(
          text: TextSpan(text: word, style: page.textStyle(run.format)),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout();
        widest = math.max(widest, painter.width);
        painter.dispose();
      }
    }
    return widest.ceilToDouble();
  }

  Widget _row(TableRowData row, List<double> widths) {
    final cells = <Widget>[];
    var column = 0;
    for (final cell in row.cells) {
      if (column >= widths.length) break;
      final end = math.min(column + cell.span, widths.length);
      final width = widths.sublist(column, end).fold<double>(0, (s, w) => s + w);
      column = end;
      cells.add(
        Container(
          width: width,
          padding: EdgeInsets.symmetric(
            horizontal: math.min(cell.padding, 8),
            vertical: math.min(cell.verticalPadding, 8),
          ),
          decoration: BoxDecoration(
            color: cell.background == null ? null : Color(cell.background!),
            border: cell.border ? Border.all(color: ink, width: 0.5) : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [for (final b in cell.blocks) page.block(b)],
          ),
        ),
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: row.height),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: cells),
      ),
    );
  }
}

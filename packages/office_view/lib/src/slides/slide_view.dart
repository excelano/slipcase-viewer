// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../grid/model.dart' show VerticalAlign;
import '../text/flow_view.dart' show BlockColumn;
import '../text/model.dart' show Picture;
import 'model.dart';

const _paper = Color(0xFFFFFFFF);
const _rule = Color(0xFFBDBDBD);
const _steps = 64;

class SlideView extends StatelessWidget {
  const SlideView({super.key, required this.slide, this.onLink});

  final Slide slide;
  final ValueChanged<String>? onLink;

  @override
  Widget build(BuildContext context) {
    final size = slide.size;
    final whole = Rect.fromLTWH(0, 0, size.width, size.height);
    return AspectRatio(
      aspectRatio: size.width / size.height,
      child: FittedBox(
        child: SizedBox.fromSize(
          size: size,
          child: ClipRect(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(child: CustomPaint(painter: _BackgroundPainter(slide.background, whole))),
                if (slide.background case final ImageFill fill) Positioned.fill(child: _image(fill)),
                for (final shape in slide.shapes) ..._shape(shape),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Iterable<Widget> _shape(SlideShape shape) sync* {
    if (shape.shadow != null) {
      yield Positioned.fill(child: CustomPaint(painter: _ShapePainter(shape, shadow: true)));
    }
    if (shape.fill case final ImageFill fill) {
      yield Positioned.fill(
        child: ClipPath(
          clipper: _OutlineClipper(_outline(shape.paths, filling: true)),
          child: Stack(children: [_boxed(shape, _faded(shape.opacity, _image(fill)))]),
        ),
      );
    }
    yield Positioned.fill(child: CustomPaint(painter: _ShapePainter(shape)));
    if (shape.picture case final picture?) {
      yield _boxed(shape, _faded(shape.opacity, _picture(picture)));
    }
    if (shape.text.isNotEmpty && shape.size.width > 0) {
      final p = shape.padding;
      final alignment = switch (shape.anchor) {
        VerticalAlign.top => Alignment.topCenter,
        VerticalAlign.middle => Alignment.center,
        VerticalAlign.bottom => Alignment.bottomCenter,
      };
      final width = math.max(1.0, shape.size.width - p.left - p.right);
      final column = SizedBox(
        width: width,
        child: BlockColumn(blocks: shape.text, onLink: onLink),
      );
      yield _boxed(
        shape,
        Padding(
          padding: EdgeInsets.fromLTRB(p.left, p.top, p.right, p.bottom),
          child: shape.shrink
              ? FittedBox(fit: BoxFit.scaleDown, alignment: alignment, child: column)
              : OverflowBox(
                  minWidth: width,
                  maxWidth: width,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  alignment: alignment,
                  child: column,
                ),
        ),
      );
    }
  }

  Widget _boxed(SlideShape shape, Widget child) {
    final b = shape.box;
    return Positioned(
      left: 0,
      top: 0,
      child: Transform(
        transform: Matrix4(b.a, b.b, 0, 0, b.c, b.d, 0, 0, 0, 0, 1, 0, b.e, b.f, 0, 1),
        child: SizedBox.fromSize(size: shape.size, child: child),
      ),
    );
  }

  Widget _faded(double opacity, Widget child) => opacity >= 1 ? child : Opacity(opacity: opacity, child: child);

  Widget _image(ImageFill fill) => _FillImage(fill);

  Widget _picture(Picture picture) {
    final placeholder = Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: const Color(0xFFF2F2F2), border: Border.all(color: _rule)),
      child: Text(
        picture.description ?? '',
        textAlign: TextAlign.center,
        overflow: TextOverflow.fade,
        style: const TextStyle(fontSize: 14, color: Color(0xFF616161)),
      ),
    );
    final bytes = picture.bytes;
    if (bytes == null) return placeholder;
    return Image.memory(
      bytes,
      fit: BoxFit.fill,
      semanticLabel: picture.description,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}

Path _outline(List<SubPath> paths, {required bool filling}) {
  final path = Path()..fillType = PathFillType.evenOdd;
  for (final p in paths) {
    if (p.points.length < 2 || (filling && !p.fill) || (!filling && !p.stroke)) continue;
    path.moveTo(p.points.first.dx, p.points.first.dy);
    for (final o in p.points.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    if (p.closed || filling) path.close();
  }
  return path;
}

class _OutlineClipper extends CustomClipper<Path> {
  const _OutlineClipper(this.path);

  final Path path;

  @override
  Path getClip(Size size) => path;

  @override
  bool shouldReclip(_OutlineClipper old) => old.path != path;
}

class _BackgroundPainter extends CustomPainter {
  const _BackgroundPainter(this.fill, this.rect);

  final Fill? fill;
  final Rect rect;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(rect, Paint()..color = _paper);
    final f = fill;
    if (f is SolidFill || f is GradientFill) _paintFill(canvas, f!, rect.size, 1);
  }

  @override
  bool shouldRepaint(_BackgroundPainter old) => old.fill != fill;
}

class _ShapePainter extends CustomPainter {
  const _ShapePainter(this.shape, {this.shadow = false});

  final SlideShape shape;
  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final fillPath = _outline(shape.paths, filling: true);
    final strokePath = _outline(shape.paths, filling: false);
    final stroke = shape.stroke;
    if (shadow) {
      final color = Color(shape.shadow!.color).withValues(alpha: Color(shape.shadow!.color).a * shape.opacity);
      canvas.save();
      canvas.translate(shape.shadow!.offset.dx, shape.shadow!.offset.dy);
      if (shape.fill != null || shape.picture != null) {
        final area = shape.picture != null && shape.fill == null ? _boxPath() : fillPath;
        canvas.drawPath(area, _blurred(Paint()..color = color));
      }
      if (stroke != null) _stroke(canvas, strokePath, stroke, color, blur: shape.shadow!.blur);
      canvas.restore();
      return;
    }
    final fill = shape.fill;
    if (fill is SolidFill || fill is GradientFill) {
      canvas.save();
      canvas.clipPath(fillPath);
      final b = shape.box;
      canvas.transform(Matrix4(b.a, b.b, 0, 0, b.c, b.d, 0, 0, 0, 0, 1, 0, b.e, b.f, 0, 1).storage);
      _paintFill(canvas, fill!, shape.size, shape.opacity);
      canvas.restore();
    }
    if (stroke != null) {
      _stroke(canvas, strokePath, stroke, Color(stroke.color).withValues(alpha: shape.opacity));
    }
  }

  Path _boxPath() {
    final b = shape.box;
    final s = shape.size;
    final corners = [Offset.zero, Offset(s.width, 0), Offset(s.width, s.height), Offset(0, s.height)];
    return Path()..addPolygon([for (final c in corners) b.apply(c)], true);
  }

  Paint _blurred(Paint paint, [double? blur]) {
    final radius = blur ?? shape.shadow!.blur;
    return radius > 0 ? (paint..maskFilter = MaskFilter.blur(BlurStyle.normal, radius / 2)) : paint;
  }

  void _stroke(Canvas canvas, Path path, Stroke stroke, Color color, {double blur = 0}) {
    final paint = _blurred(Paint(), blur)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke.width
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    canvas.drawPath(stroke.dashed ? _dashed(path, math.max(stroke.width, 1) * 4) : path, paint);
  }

  Path _dashed(Path path, double dash) {
    final out = Path();
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash * 2) {
        out.addPath(metric.extractPath(d, math.min(d + dash, metric.length)), Offset.zero);
      }
    }
    return out;
  }

  @override
  bool shouldRepaint(_ShapePainter old) => old.shape != shape || old.shadow != shadow;
}

void _paintFill(Canvas canvas, Fill fill, Size size, double opacity) {
  final rect = Offset.zero & size;
  switch (fill) {
    case SolidFill(:final color):
      canvas.drawRect(rect, Paint()..color = Color(color).withValues(alpha: opacity));
    case GradientFill():
      _paintGradient(canvas, fill, size, opacity);
    case ImageFill():
      break;
  }
}

void _paintGradient(Canvas canvas, GradientFill g, Size size, double opacity) {
  final w = size.width, h = size.height;
  if (w <= 0 || h <= 0) return;
  Color at(double level) => Color.lerp(Color(g.start), Color(g.end), level.clamp(0, 1))!.withValues(alpha: opacity);
  final rect = Offset.zero & size;
  final border = g.border.clamp(0.0, 0.99);
  final radians = g.angle * math.pi / 180;
  final sin = math.sin(radians), cos = math.cos(radians);
  switch (g.style) {
    case GradientStyle.linear || GradientStyle.axial:
      final axis = Offset(-sin, -cos);
      final half = w / 2 * sin.abs() + h / 2 * cos.abs();
      final centre = Offset(w / 2, h / 2);
      final from = centre + axis * half, to = centre - axis * half;
      final linear = g.style == GradientStyle.linear;
      final colors = linear ? [at(0), at(0), at(1)] : [at(1), at(1), at(0), at(1)];
      final stops = linear ? [0.0, border, 1.0] : [0.0, border, border + (1 - border) / 2, 1.0];
      canvas.drawRect(rect, Paint()..shader = ui.Gradient.linear(from, to, colors, stops));
    case GradientStyle.radial:
      final radius = math.max(1e-3, math.sqrt(w * w + h * h) / 2 * (1 - border));
      final centre = Offset(g.center.dx * w, g.center.dy * h);
      canvas.drawRect(rect, Paint()..shader = ui.Gradient.radial(centre, radius, [at(1), at(0)]));
    case GradientStyle.ellipsoid || GradientStyle.square || GradientStyle.rectangular:
      final centre = Offset(g.center.dx * w, g.center.dy * h);
      final scale = 1 - border;
      final turnedW = w * cos.abs() + h * sin.abs();
      final turnedH = w * sin.abs() + h * cos.abs();
      final outer = switch (g.style) {
        GradientStyle.ellipsoid => Size(w / math.sqrt2 * scale, h / math.sqrt2 * scale),
        GradientStyle.rectangular => Size(turnedW / 2 * scale, turnedH / 2 * scale),
        _ => Size.square(math.max(w, h) * (cos.abs() + sin.abs()) / 2 * scale),
      };
      final step = math.max(1e-3, math.min(outer.width, outer.height));
      canvas.drawRect(rect, Paint()..color = at(0));
      canvas.save();
      canvas.translate(centre.dx, centre.dy);
      canvas.rotate(-radians);
      for (var k = 1; k <= _steps; k++) {
        final level = k / _steps;
        final rx = outer.width - level * step, ry = outer.height - level * step;
        if (rx <= 0 || ry <= 0) break;
        final r = Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2);
        final paint = Paint()..color = at(level);
        if (g.style == GradientStyle.ellipsoid) {
          canvas.drawOval(r, paint);
        } else {
          canvas.drawRect(r, paint);
        }
      }
      canvas.restore();
  }
}

class _FillImage extends StatefulWidget {
  const _FillImage(this.fill);

  final ImageFill fill;

  @override
  State<_FillImage> createState() => _FillImageState();
}

class _FillImageState extends State<_FillImage> {
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(_FillImage old) {
    super.didUpdateWidget(old);
    if (!identical(old.fill.bytes, widget.fill.bytes)) _decode();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.fill.bytes);
      final frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() {
        _image?.dispose();
        _image = frame.image;
      });
    } on Exception {
      return;
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return const SizedBox.expand();
    return SizedBox.expand(child: CustomPaint(painter: _TilePainter(widget.fill, image)));
  }
}

class _TilePainter extends CustomPainter {
  const _TilePainter(this.fill, this.image);

  final ImageFill fill;
  final ui.Image image;

  static const _maxTiles = 20000;

  @override
  void paint(Canvas canvas, Size size) {
    final source = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if (fill.stretch) {
      canvas.drawImageRect(image, source, Offset.zero & size, paint);
      return;
    }
    final tile = fill.tile(size, source.size);
    if (tile == null) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (!fill.repeat) {
      canvas.drawImageRect(image, source, tile, paint);
      canvas.restore();
      return;
    }
    final w = tile.width, h = tile.height;
    final firstRow = ((0 - tile.top) / h).floor() - 1;
    final lastRow = ((size.height - tile.top) / h).ceil();
    final firstColumn = ((0 - tile.left) / w).floor() - 1;
    final lastColumn = ((size.width - tile.left) / w).ceil();
    if ((lastRow - firstRow + 1) * (lastColumn - firstColumn + 1) > _maxTiles) {
      canvas.restore();
      return;
    }
    for (var r = firstRow; r <= lastRow; r++) {
      for (var c = firstColumn; c <= lastColumn; c++) {
        final dx = r.isOdd ? fill.rowOffset * w : 0.0;
        final dy = c.isOdd ? fill.columnOffset * h : 0.0;
        canvas.drawImageRect(image, source, Rect.fromLTWH(tile.left + c * w + dx, tile.top + r * h + dy, w, h), paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TilePainter old) => old.fill != fill || old.image != image;
}

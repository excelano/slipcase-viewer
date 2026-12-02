// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:typed_data';
import 'dart:ui' show Offset, Rect, Size;

import '../grid/model.dart' show VerticalAlign;
import '../text/model.dart';
import 'geometry.dart';

export 'geometry.dart' show Affine, SubPath;

enum GradientStyle { linear, axial, radial, ellipsoid, square, rectangular }

sealed class Fill {
  const Fill();
}

final class SolidFill extends Fill {
  const SolidFill(this.color);

  final int color;
}

final class GradientFill extends Fill {
  const GradientFill({
    required this.style,
    required this.start,
    required this.end,
    this.angle = 0,
    this.border = 0,
    this.center = const Offset(0.5, 0.5),
  });

  final GradientStyle style;
  final int start;
  final int end;
  final double angle;
  final double border;
  final Offset center;
}

final class ImageFill extends Fill {
  const ImageFill(
    this.bytes, {
    this.stretch = false,
    this.repeat = true,
    this.natural,
    this.width,
    this.height,
    this.anchor = const Offset(0.5, 0.5),
    this.shift = Offset.zero,
    this.rowOffset = 0,
    this.columnOffset = 0,
  });

  final Uint8List bytes;
  final bool stretch;
  final bool repeat;
  final Size? natural;
  final Extent? width;
  final Extent? height;
  final Offset anchor;
  final Offset shift;
  final double rowOffset;
  final double columnOffset;

  Rect? tile(Size shape, Size picture) {
    final w = width?.resolve(shape.width) ?? natural?.width ?? picture.width;
    final h = height?.resolve(shape.height) ?? natural?.height ?? picture.height;
    if (w <= 0 || h <= 0 || !w.isFinite || !h.isFinite) return null;
    return Rect.fromLTWH(
      anchor.dx * (shape.width - w) + shift.dx * w,
      anchor.dy * (shape.height - h) + shift.dy * h,
      w,
      h,
    );
  }
}

class Extent {
  const Extent.length(double this.length) : share = null;
  const Extent.share(double this.share) : length = null;

  final double? length;
  final double? share;

  double resolve(double whole) => length ?? share! * whole;
}

class Stroke {
  const Stroke(this.color, this.width, {this.dashed = false});

  final int color;
  final double width;
  final bool dashed;
}

class Shadow {
  const Shadow(this.offset, this.color, {this.blur = 0});

  final Offset offset;
  final int color;
  final double blur;
}

class SlideShape {
  const SlideShape({
    required this.box,
    required this.size,
    this.paths = const [],
    this.fill,
    this.opacity = 1,
    this.stroke,
    this.shadow,
    this.text = const [],
    this.anchor = VerticalAlign.top,
    this.padding = const (left: 0, top: 0, right: 0, bottom: 0),
    this.picture,
    this.shrink = false,
  });

  final Affine box;
  final Size size;
  final List<SubPath> paths;
  final Fill? fill;
  final double opacity;
  final Stroke? stroke;
  final Shadow? shadow;
  final List<Block> text;
  final VerticalAlign anchor;
  final ({double left, double top, double right, double bottom}) padding;
  final Picture? picture;
  final bool shrink;
}

class Slide {
  const Slide({
    required this.size,
    this.name,
    this.background,
    this.shapes = const [],
    this.notes = const [],
    this.hidden = false,
  });

  final Size size;
  final String? name;
  final Fill? background;
  final List<SlideShape> shapes;
  final List<Block> notes;
  final bool hidden;
}

class Deck {
  const Deck(this.slides);

  final List<Slide> slides;
}

// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Size;

import 'package:xml/xml.dart';

import '../grid/model.dart' show VerticalAlign;
import '../odf_xml.dart';
import '../package.dart';
import '../text/model.dart';
import '../text/reader.dart';
import '../text/styles.dart';
import 'geometry.dart';
import 'model.dart';

const _maxDepth = 32;
const _maxShapes = 5000;
const _defaultSize = Size(28 * 96 / 2.54, 15.75 * 96 / 2.54);
const _white = 0xFFFFFFFF;

class _Scope {
  _Scope(this.reader) : styles = reader.styles;

  final TextReader reader;
  final Styles styles;
}

class _Master {
  const _Master(this.element, this.size, this.page);

  final XmlElement element;
  final Size size;
  final Map<String, String> page;
}

class SlideReader {
  SlideReader(this._package, this._content, XmlDocument? styles)
    : _own = _Scope(TextReader(_package, _content, styles)),
      _shared = _Scope(TextReader(_package, styles ?? _content, styles)) {
    final common = styles?.rootElement.child(Ns.office, 'styles');
    for (final e in common?.childElements ?? const <XmlElement>[]) {
      final name = e.attr(Ns.draw, 'name');
      if (name == null) continue;
      if (e.isA(Ns.draw, 'gradient')) _gradients[name] = e;
      if (e.isA(Ns.draw, 'fill-image')) _images[name] = e;
    }
    final layouts = <String, Size>{};
    for (final e in styles?.rootElement.child(Ns.office, 'automatic-styles')?.childrenOf(Ns.style, 'page-layout') ??
        const <XmlElement>[]) {
      final props = e.child(Ns.style, 'page-layout-properties');
      final width = lengthPx(props?.attr(Ns.fo, 'page-width'));
      final height = lengthPx(props?.attr(Ns.fo, 'page-height'));
      if (width != null && height != null && width > 0 && height > 0) {
        layouts[e.attr(Ns.style, 'name') ?? ''] = Size(width, height);
      }
    }
    final masters = styles?.rootElement.child(Ns.office, 'master-styles');
    for (final m in masters?.childrenOf(Ns.style, 'master-page') ?? const <XmlElement>[]) {
      _masters[m.attr(Ns.style, 'name') ?? ''] = _Master(
        m,
        layouts[m.attr(Ns.style, 'page-layout-name')] ?? _defaultSize,
        _shared.styles.merged('drawing-page', m.attr(Ns.draw, 'style-name'), (s) => s.drawingPage),
      );
    }
  }

  final OdfPackage _package;
  final XmlDocument _content;
  final _Scope _own;
  final _Scope _shared;
  final _gradients = <String, XmlElement>{};
  final _images = <String, XmlElement>{};
  final _masters = <String, _Master>{};
  final _declarations = <String, String>{};
  final _dateSources = <String, String>{};
  int _count = 0;

  Deck read() {
    final body = _content.rootElement.child(Ns.office, 'body')?.child(Ns.office, 'presentation');
    if (body == null) throw const OdfDamagedException('content.xml has no presentation body');
    for (final e in body.childElements) {
      if (e.isA(Ns.presentation, 'footer-decl') || e.isA(Ns.presentation, 'date-time-decl')) {
        final name = e.attr(Ns.presentation, 'name');
        if (name == null) continue;
        _declarations['${e.name.local}:$name'] = e.innerText;
        if (e.attr(Ns.presentation, 'source') == 'current-date') _dateSources[name] = 'current-date';
      }
    }
    final pages = body.childrenOf(Ns.draw, 'page').toList();
    return Deck([for (final (i, page) in pages.indexed) _slide(page, i + 1)]);
  }

  Slide _slide(XmlElement page, int number) {
    _count = 0;
    final master = _masters[page.attr(Ns.draw, 'master-page-name')];
    final own = _own.styles.merged('drawing-page', page.attr(Ns.draw, 'style-name'), (s) => s.drawingPage);
    Fill? background;
    if (own['presentation:background-visible'] != 'false') {
      background = _fill(own) ?? (master == null ? null : _fill(master.page));
    }
    final ground = _ground(background) ?? _white;
    final shapes = <SlideShape>[];
    if (master != null && own['presentation:background-objects-visible'] != 'false') {
      for (final e in master.element.childElements) {
        if (e.attr(Ns.presentation, 'class') == null) _shape(e, _shared, ground, shapes, 0);
      }
    }
    if (master != null) {
      for (final field in _fields(master.element, page, own, number)) {
        _shape(field, _shared, ground, shapes, 0);
      }
    }
    final masterName = page.attr(Ns.draw, 'master-page-name');
    for (final e in page.childElements) {
      _shape(e, _own, ground, shapes, 0, masterName);
    }
    final notes = <Block>[];
    for (final frame in page.child(Ns.presentation, 'notes')?.childrenOf(Ns.draw, 'frame') ?? const <XmlElement>[]) {
      final box = frame.child(Ns.draw, 'text-box');
      if ((frame.attr(Ns.presentation, 'class') ?? 'notes') != 'notes' || box == null) continue;
      final (text, paragraph) = _textStyle(_chain(frame, _own, page.attr(Ns.draw, 'master-page-name')), _own);
      notes.addAll(_own.reader.blocksIn(box, text, paragraph));
    }
    return Slide(
      size: master?.size ?? _defaultSize,
      name: page.attr(Ns.draw, 'name'),
      background: background,
      shapes: shapes,
      notes: _hasText(notes) ? notes : const [],
      hidden: own['presentation:visibility'] == 'hidden',
    );
  }

  Iterable<XmlElement> _fields(XmlElement master, XmlElement page, Map<String, String> own, int number) sync* {
    String? declared(String kind, String naming) {
      final name = page.attr(Ns.presentation, naming);
      if (name == null) return null;
      if (kind == 'date-time-decl' && _dateSources[name] == 'current-date') {
        final now = DateTime.now();
        return '${now.year}-${'${now.month}'.padLeft(2, '0')}-${'${now.day}'.padLeft(2, '0')}';
      }
      return _declarations['$kind:$name'];
    }

    final footer = own['presentation:display-footer'] == 'false' ? null : declared('footer-decl', 'use-footer-name');
    final date = own['presentation:display-date-time'] == 'false'
        ? null
        : declared('date-time-decl', 'use-date-time-name');
    final pageNumber = own['presentation:display-page-number'] == 'true' ? '$number' : null;
    for (final frame in master.childElements) {
      final text = switch (frame.attr(Ns.presentation, 'class')) {
        'footer' => footer,
        'date-time' => date,
        'page-number' => pageNumber,
        _ => null,
      };
      if (text == null || text.trim().isEmpty) continue;
      final copy = frame.copy();
      _putFields(copy, text);
      yield copy;
    }
  }

  void _putFields(XmlElement element, String text) {
    for (final child in element.childElements.toList()) {
      if (child.isA(Ns.presentation, 'footer') ||
          child.isA(Ns.presentation, 'date-time') ||
          child.isA(Ns.text, 'page-number')) {
        child.replace(XmlText(text));
      } else {
        _putFields(child, text);
      }
    }
  }

  List<StyleDef> _chain(XmlElement e, _Scope scope, [String? master]) {
    var presentation = e.attr(Ns.presentation, 'style-name');
    final kind = e.attr(Ns.presentation, 'class');
    if (presentation == null && e.attr(Ns.draw, 'style-name') == null && kind != null && master != null) {
      presentation = '$master-${kind == 'outline' ? 'outline1' : kind}';
    }
    if (presentation != null) return scope.styles.chain('presentation', presentation, defaults: 'graphic');
    return scope.styles.chain('graphic', e.attr(Ns.draw, 'style-name'));
  }

  (TextFormat, ParagraphFormat) _textStyle(List<StyleDef> chain, _Scope scope) {
    var text = const TextFormat(kind: FontKind.sans, size: 18);
    for (final s in chain) {
      text = scope.styles.applyText(text, s.text);
    }
    var paragraph = const ParagraphFormat();
    for (final s in chain) {
      paragraph = scope.styles.applyParagraph(paragraph, s.paragraph, text.size);
    }
    return (text, paragraph);
  }

  void _shape(XmlElement e, _Scope scope, int ground, List<SlideShape> out, int depth, [String? master]) {
    if (e.name.namespaceUri != Ns.draw || depth > _maxDepth || _count >= _maxShapes) return;
    if (e.attr(Ns.presentation, 'placeholder') == 'true') return;
    final local = e.name.local;
    if (local == 'g') {
      for (final child in e.childElements) {
        _shape(child, scope, ground, out, depth + 1, master);
      }
      return;
    }
    if (local == 'page-thumbnail') return;
    final chain = _chain(e, scope, master);
    final graphic = {for (final s in chain) ...s.graphic};
    final placed = _placement(e);
    if (placed == null) return;
    final (box, size, paths) = placed;
    if (paths == null) return;
    final unfilled = local == 'line' || local == 'connector' || local == 'measure' || local == 'polyline';
    final fill = unfilled ? null : _fill({'draw:fill': 'solid', ...graphic});
    _count++;

    Picture? picture;
    var blocks = const <Block>[];
    final (text, paragraph) = _textStyle(chain, scope);
    final inked = _ink(text, _ground(fill) ?? ground);
    if (local == 'frame') {
      final textBox = e.child(Ns.draw, 'text-box');
      if (textBox != null) {
        blocks = scope.reader.blocksIn(textBox, inked, paragraph);
      } else if (e.child(Ns.table, 'table') != null) {
        blocks = scope.reader.blocksIn(e, inked, paragraph);
      } else if (e.child(Ns.draw, 'image') != null || e.child(Ns.draw, 'object') != null) {
        final title = e.child(Ns.svg, 'title')?.innerText.trim();
        final desc = e.child(Ns.svg, 'desc')?.innerText.trim();
        picture = Picture(
          bytes: scope.reader.image(e),
          width: size.width,
          height: size.height,
          description: (title?.isNotEmpty ?? false) ? title : ((desc?.isNotEmpty ?? false) ? desc : null),
        );
      }
    } else {
      blocks = scope.reader.blocksIn(e, inked, paragraph);
    }

    final stroke = graphic['draw:stroke'];
    final strokeColor = parseColor(graphic['svg:stroke-color'] ?? '');
    final shadowColor = parseColor(graphic['draw:shadow-color'] ?? '') ?? 0xFF808080;
    final shadowOpacity = _percent(graphic['draw:shadow-opacity']) ?? 1;
    final padding = lengthPx(graphic['fo:padding']) ?? 0;
    out.add(
      SlideShape(
        box: box,
        size: size,
        paths: paths,
        fill: fill,
        opacity: (_percent(graphic['draw:opacity']) ?? 1).clamp(0, 1),
        stroke: stroke == 'none' || strokeColor == null
            ? null
            : Stroke(strokeColor, lengthPx(graphic['svg:stroke-width']) ?? 0, dashed: stroke == 'dash'),
        shadow: graphic['draw:shadow'] == 'visible'
            ? Shadow(
                Offset(
                  lengthPx(graphic['draw:shadow-offset-x']) ?? 0.2 * 96 / 2.54,
                  lengthPx(graphic['draw:shadow-offset-y']) ?? 0.2 * 96 / 2.54,
                ),
                (shadowColor & 0xFFFFFF) | ((shadowOpacity.clamp(0, 1) * 255).round() << 24),
                blur: lengthPx(graphic['draw:shadow-blur']) ?? 0,
              )
            : null,
        text: _hasText(blocks) ? blocks : const [],
        anchor: switch (graphic['draw:textarea-vertical-align']) {
          'middle' => VerticalAlign.middle,
          'bottom' => VerticalAlign.bottom,
          _ => VerticalAlign.top,
        },
        padding: (
          left: lengthPx(graphic['fo:padding-left']) ?? padding,
          top: lengthPx(graphic['fo:padding-top']) ?? padding,
          right: lengthPx(graphic['fo:padding-right']) ?? padding,
          bottom: lengthPx(graphic['fo:padding-bottom']) ?? padding,
        ),
        picture: picture,
        shrink: graphic['style:shrink-to-fit'] == 'true' || graphic['draw:fit-to-size'] == 'shrink-to-fit',
      ),
    );
  }

  (Affine, Size, List<SubPath>?)? _placement(XmlElement e) {
    final local = e.name.local;
    double? at(String name) => lengthPx(e.attr(Ns.svg, name));
    if (local == 'line' || local == 'measure' || local == 'connector') {
      final from = Offset(at('x1') ?? 0, at('y1') ?? 0);
      final to = Offset(at('x2') ?? 0, at('y2') ?? 0);
      final left = math.min(from.dx, to.dx), top = math.min(from.dy, to.dy);
      final size = Size((from.dx - to.dx).abs(), (from.dy - to.dy).abs());
      final box = Affine(1, 0, 0, 1, left, top);
      final route = local == 'connector' ? Geometry.svg(e)?.refit() : null;
      if (route != null) {
        return (box, size, _mapped(route.fractions(), box, size));
      }
      return (box, size, [SubPath([from, to], fill: false)]);
    }
    final width = at('width') ?? 0, height = at('height') ?? 0;
    final size = Size(width, height);
    final transform = Affine.parse(e.attr(Ns.draw, 'transform'));
    final Affine box;
    if (transform != null) {
      box = Affine(1, 0, 0, 1, at('x') ?? 0, at('y') ?? 0).then(transform);
    } else {
      final x = at('x'), y = at('y');
      if (x == null || y == null) return null;
      box = Affine(1, 0, 0, 1, x, y);
    }
    final List<SubPath>? fractions = switch (local) {
      'rect' || 'frame' || 'caption' => [_rectangle(lengthPx(e.attr(Ns.draw, 'corner-radius')) ?? 0, size)],
      'ellipse' || 'circle' => [SubPath(ellipse(), closed: true)],
      'polygon' || 'polyline' => _polygon(e, local == 'polygon'),
      'path' => Geometry.svg(e)?.fractions(),
      'custom-shape' => switch (e.child(Ns.draw, 'enhanced-geometry')) {
        final g? => Geometry.enhanced(g)?.fractions() ?? const [],
        null => const [],
      },
      _ => null,
    };
    return (box, size, fractions == null ? null : _mapped(fractions, box, size));
  }

  List<SubPath> _mapped(List<SubPath> fractions, Affine box, Size size) => [
    for (final p in fractions) p.map((o) => box.apply(Offset(o.dx * size.width, o.dy * size.height))),
  ];

  SubPath _rectangle(double radius, Size size) {
    if (radius <= 0 || size.width <= 0 || size.height <= 0) {
      return const SubPath([Offset(0, 0), Offset(1, 0), Offset(1, 1), Offset(0, 1)], closed: true);
    }
    final rx = math.min(radius, size.width / 2) / size.width;
    final ry = math.min(radius, size.height / 2) / size.height;
    final points = <Offset>[];
    for (final (cx, cy, start) in [(1 - rx, ry, -90.0), (1 - rx, 1 - ry, 0.0), (rx, 1 - ry, 90.0), (rx, ry, 180.0)]) {
      for (var i = 0; i <= 8; i++) {
        final a = (start + i * 90 / 8) * math.pi / 180;
        points.add(Offset(cx + rx * math.cos(a), cy + ry * math.sin(a)));
      }
    }
    return SubPath(points, closed: true);
  }

  List<SubPath> _polygon(XmlElement e, bool closed) {
    final points = pointList(e.attr(Ns.draw, 'points'));
    final view = viewBox(e.attr(Ns.svg, 'viewBox'));
    if (points.length < 2 || view == null) return const [];
    return [
      SubPath(
        [for (final p in points) Offset((p.dx - view.left) / view.width, (p.dy - view.top) / view.height)],
        closed: closed,
        fill: closed,
      ),
    ];
  }

  Fill? _fill(Map<String, String> p) {
    switch (p['draw:fill']) {
      case 'solid':
        final color = parseColor(p['draw:fill-color'] ?? '');
        return color == null ? null : SolidFill(color);
      case 'gradient':
        final g = _gradients[p['draw:fill-gradient-name']];
        return g == null ? null : _gradient(g);
      case 'bitmap':
        final image = _images[p['draw:fill-image-name']];
        var href = image?.attr(Ns.xlink, 'href') ?? '';
        if (href.startsWith('./')) href = href.substring(2);
        if (href.isEmpty || href.contains(':')) return null;
        final bytes = _safePart(Uri.decodeFull(href));
        if (bytes == null || !isRaster(bytes)) return null;
        Extent? extent(String key) {
          final v = p[key];
          if (_percent(v) case final share?) return Extent.share(share);
          final length = lengthPx(v);
          return length == null ? null : Extent.length(length);
        }

        final point = p['draw:fill-image-ref-point'] ?? 'center';
        final offset = (p['draw:tile-repeat-offset'] ?? '').trim().split(RegExp(r'\s+'));
        final amount = _percent(offset.first) ?? 0;
        return ImageFill(
          bytes,
          stretch: p['style:repeat'] == 'stretch',
          repeat: p['style:repeat'] != 'no-repeat',
          natural: naturalSize(bytes),
          width: extent('draw:fill-image-width'),
          height: extent('draw:fill-image-height'),
          anchor: Offset(
            point.endsWith('left') ? 0 : (point.endsWith('right') ? 1 : 0.5),
            point.startsWith('top') ? 0 : (point.startsWith('bottom') ? 1 : 0.5),
          ),
          shift: Offset(
            _percent(p['draw:fill-image-ref-point-x']) ?? 0,
            _percent(p['draw:fill-image-ref-point-y']) ?? 0,
          ),
          rowOffset: offset.length > 1 && offset[1] == 'vertical' ? 0 : amount,
          columnOffset: offset.length > 1 && offset[1] == 'vertical' ? amount : 0,
        );
    }
    return null;
  }

  Uint8List? _safePart(String name) {
    try {
      return _package.part(name);
    } on OdfDamagedException {
      return null;
    }
  }

  GradientFill _gradient(XmlElement g) {
    int color(String local, int fallback) {
      final c = parseColor(g.attr(Ns.draw, local) ?? '') ?? fallback;
      final intensity = (_percent(g.attr(Ns.draw, local.replaceAll('color', 'intensity'))) ?? 1).clamp(0.0, 1.0);
      int dim(int shift) => (((c >> shift) & 0xFF) * intensity).round() << shift;
      return 0xFF000000 | dim(16) | dim(8) | dim(0);
    }

    return GradientFill(
      style: switch (g.attr(Ns.draw, 'style')) {
        'axial' => GradientStyle.axial,
        'radial' => GradientStyle.radial,
        'ellipsoid' => GradientStyle.ellipsoid,
        'square' => GradientStyle.square,
        'rectangular' => GradientStyle.rectangular,
        _ => GradientStyle.linear,
      },
      start: color('start-color', 0xFF000000),
      end: color('end-color', _white),
      angle: _angle(g.attr(Ns.draw, 'angle')),
      border: _percent(g.attr(Ns.draw, 'border')) ?? 0,
      center: Offset(_percent(g.attr(Ns.draw, 'cx')) ?? 0.5, _percent(g.attr(Ns.draw, 'cy')) ?? 0.5),
    );
  }

  int? _ground(Fill? fill) => switch (fill) {
    SolidFill(:final color) => color,
    GradientFill(:final start, :final end) => _mix(start, end),
    _ => null,
  };

  TextFormat _ink(TextFormat text, int ground) {
    if (text.color != null || !_isDark(ground)) return text;
    return text.copyWith(color: () => _white);
  }

  bool _hasText(List<Block> blocks) => blocks.any((b) => b is! ParagraphBlock || !b.isEmpty || b.marker != null);
}

double? _percent(String? value) {
  final v = value?.trim();
  if (v == null || !v.endsWith('%')) return null;
  final n = double.tryParse(v.substring(0, v.length - 1));
  return n == null ? null : n / 100;
}

double _angle(String? value) {
  final v = value?.trim() ?? '';
  final m = RegExp(r'^(-?[0-9.]+)\s*(deg|rad|grad)?$').firstMatch(v);
  if (m == null) return 0;
  final n = double.parse(m.group(1)!);
  return switch (m.group(2)) {
    'deg' => n,
    'rad' => n * 180 / math.pi,
    'grad' => n * 0.9,
    _ => n / 10,
  };
}

int _mix(int a, int b) {
  int channel(int shift) => ((((a >> shift) & 0xFF) + ((b >> shift) & 0xFF)) / 2).round() << shift;
  return 0xFF000000 | channel(16) | channel(8) | channel(0);
}

double _luminance(int color) {
  double linear(int shift) {
    final c = ((color >> shift) & 0xFF) / 255;
    return c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0);
}

bool _isDark(int color) {
  final l = _luminance(color);
  return (1.05) / (l + 0.05) > (l + 0.05) / 0.05;
}

Size? naturalSize(Uint8List b) {
  final data = ByteData.sublistView(b);
  if (b.length > 24 && b[0] == 0x89 && b[1] == 0x50) {
    final w = data.getUint32(16), h = data.getUint32(20);
    var dpiX = 96.0, dpiY = 96.0;
    var at = 8;
    while (at + 8 <= b.length) {
      final length = data.getUint32(at);
      final type = String.fromCharCodes(b.sublist(at + 4, at + 8));
      if (type == 'pHYs' && at + 17 <= b.length && b[at + 16] == 1) {
        dpiX = data.getUint32(at + 8) * 0.0254;
        dpiY = data.getUint32(at + 12) * 0.0254;
        break;
      }
      if (type == 'IDAT' || type == 'IEND') break;
      at += 12 + length;
    }
    if (dpiX <= 0 || dpiY <= 0) return null;
    return Size(w * 96 / dpiX, h * 96 / dpiY);
  }
  return null;
}

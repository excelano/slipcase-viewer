// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:xml/xml.dart';

import '../slides/geometry.dart';
import 'xml.dart';

const _curveSteps = 16;
const _arcStepDegrees = 6.0;
const _maxPoints = 20000;

double _angle(double sixtieths) => sixtieths / 60000 * math.pi / 180;

class _Pen {
  _Pen({required this.fill, required this.stroke});

  final bool fill;
  final bool stroke;
  final paths = <SubPath>[];
  var _points = <Offset>[];
  var _count = 0;

  Offset get last => _points.isEmpty ? Offset.zero : _points.last;

  void move(Offset p) {
    _flush(closed: false);
    _add(p);
  }

  void line(Offset p) => _add(p);

  void cubic(Offset c1, Offset c2, Offset to) {
    final from = last;
    for (var i = 1; i <= _curveSteps; i++) {
      final t = i / _curveSteps, u = 1 - t;
      _add(from * (u * u * u) + c1 * (3 * u * u * t) + c2 * (3 * u * t * t) + to * (t * t * t));
    }
  }

  void quad(Offset c, Offset to) {
    final from = last;
    for (var i = 1; i <= _curveSteps; i++) {
      final t = i / _curveSteps, u = 1 - t;
      _add(from * (u * u) + c * (2 * u * t) + to * (t * t));
    }
  }

  void arc(double wR, double hR, double start, double sweep) {
    Offset at(double visual) {
      final t = math.atan2(wR * math.sin(visual), hR * math.cos(visual));
      return Offset(wR * math.cos(t), hR * math.sin(t));
    }

    final centre = last - at(start);
    final steps = math.max(1, (sweep.abs() * 180 / math.pi / _arcStepDegrees).ceil());
    for (var i = 1; i <= steps; i++) {
      _add(centre + at(start + sweep * i / steps));
    }
  }

  void close() => _flush(closed: true);

  void _add(Offset p) {
    if (_count++ < _maxPoints) _points.add(p);
  }

  void _flush({required bool closed}) {
    if (_points.length >= 2) paths.add(SubPath(_points, closed: closed, fill: fill, stroke: stroke));
    _points = [];
  }

  List<SubPath> done() {
    _flush(closed: false);
    return paths;
  }
}

class _Guides {
  _Guides(this.w, this.h) {
    final ss = math.min(w, h), ls = math.max(w, h);
    _values.addAll({
      'w': w, 'h': h, 'l': 0, 't': 0, 'r': w, 'b': h, 'hc': w / 2, 'vc': h / 2, 'ss': ss, 'ls': ls,
      'cd2': 10800000, 'cd4': 5400000, 'cd8': 2700000, '3cd4': 16200000, '3cd8': 8100000, '5cd8': 13500000,
      '7cd8': 18900000,
      for (final n in [2, 3, 4, 5, 6, 8, 10, 12, 16, 32]) ...{'wd$n': w / n, 'hd$n': h / n, 'ssd$n': ss / n},
    });
  }

  final double w;
  final double h;
  final _values = <String, double>{};

  double operator [](String token) => double.tryParse(token) ?? _values[token] ?? 0;

  void define(String name, String formula) {
    final parts = formula.trim().split(RegExp(r'\s+'));
    double arg(int i) => i < parts.length ? this[parts[i]] : 0;
    final x = arg(1), y = arg(2), z = arg(3);
    _values[name] = switch (parts.first) {
      '*/' => z == 0 ? 0 : x * y / z,
      '+-' => x + y - z,
      '+/' => z == 0 ? 0 : (x + y) / z,
      '?:' => x > 0 ? y : z,
      'abs' => x.abs(),
      'at2' => math.atan2(y, x) * 180 / math.pi * 60000,
      'cat2' => x * math.cos(math.atan2(z, y)),
      'cos' => x * math.cos(_angle(y)),
      'max' => math.max(x, y),
      'min' => math.min(x, y),
      'mod' => math.sqrt(x * x + y * y + z * z),
      'pin' => y < x ? x : (y > z ? z : y),
      'sat2' => x * math.sin(math.atan2(z, y)),
      'sin' => x * math.sin(_angle(y)),
      'sqrt' => math.sqrt(math.max(0, x)),
      'tan' => x * math.tan(_angle(y)),
      'val' => x,
      _ => 0,
    };
  }
}

List<SubPath> customPaths(XmlElement geometry, Size extent) {
  final guides = _Guides(extent.width, extent.height);
  for (final list in ['avLst', 'gdLst']) {
    for (final g in geometry.ox(Ox.a, list)?.oxAll(Ox.a, 'gd') ?? const <XmlElement>[]) {
      guides.define(g.getAttribute('name') ?? '', g.getAttribute('fmla') ?? '');
    }
  }
  final out = <SubPath>[];
  for (final path in geometry.ox(Ox.a, 'pathLst')?.oxAll(Ox.a, 'path') ?? const <XmlElement>[]) {
    final w = double.tryParse(path.getAttribute('w') ?? '') ?? 0;
    final h = double.tryParse(path.getAttribute('h') ?? '') ?? 0;
    final pw = w > 0 ? w : extent.width, ph = h > 0 ? h : extent.height;
    if (pw <= 0 || ph <= 0) continue;
    Offset point(XmlElement? pt) => Offset(guides[pt?.getAttribute('x') ?? '0'], guides[pt?.getAttribute('y') ?? '0']);
    final pen = _Pen(fill: path.getAttribute('fill') != 'none', stroke: onOff(path.getAttribute('stroke')));
    for (final c in path.childElements) {
      final pts = c.oxAll(Ox.a, 'pt').map(point).toList();
      switch (c.name.local) {
        case 'moveTo' when pts.isNotEmpty:
          pen.move(pts[0]);
        case 'lnTo' when pts.isNotEmpty:
          pen.line(pts[0]);
        case 'cubicBezTo' when pts.length >= 3:
          pen.cubic(pts[0], pts[1], pts[2]);
        case 'quadBezTo' when pts.length >= 2:
          pen.quad(pts[0], pts[1]);
        case 'arcTo':
          pen.arc(
            guides[c.getAttribute('wR') ?? '0'],
            guides[c.getAttribute('hR') ?? '0'],
            _angle(guides[c.getAttribute('stAng') ?? '0']),
            _angle(guides[c.getAttribute('swAng') ?? '0']),
          );
        case 'close':
          pen.close();
      }
    }
    for (final p in pen.done()) {
      out.add(p.map((o) => Offset(o.dx / pw, o.dy / ph)));
    }
  }
  return out;
}

List<SubPath>? presetPaths(String name, Map<String, double> adjust, Size size) {
  final w = size.width, h = size.height;
  if (w <= 0 || h <= 0) return null;
  final ss = math.min(w, h);
  double adj(String key, double fallback, [double low = 0, double high = 100000]) =>
      (adjust[key] ?? fallback).clamp(low, high);
  List<SubPath> polygon(List<Offset> points) => [SubPath([for (final p in points) Offset(p.dx / w, p.dy / h)], closed: true)];
  List<SubPath> open(List<Offset> points) =>
      [SubPath([for (final p in points) Offset(p.dx / w, p.dy / h)], fill: false)];
  List<SubPath> rounded(double r) {
    final pen = _Pen(fill: true, stroke: true)..move(Offset(r, 0));
    pen
      ..line(Offset(w - r, 0))
      ..arc(r, r, -math.pi / 2, math.pi / 2)
      ..line(Offset(w, h - r))
      ..arc(r, r, 0, math.pi / 2)
      ..line(Offset(r, h))
      ..arc(r, r, math.pi / 2, math.pi / 2)
      ..line(Offset(0, r))
      ..arc(r, r, math.pi, math.pi / 2)
      ..close();
    return [for (final p in pen.done()) p.map((o) => Offset(o.dx / w, o.dy / h))];
  }

  List<SubPath> arrow(double length, double breadth, Offset Function(double along, double across) place) {
    final a1 = adj('adj1', 50000), a2 = adj('adj2', 50000, 0, 100000 * length / ss);
    final head = ss * a2 / 100000, half = breadth * a1 / 200000;
    final x1 = length - head, y1 = breadth / 2 - half, y2 = breadth / 2 + half;
    return polygon([
      place(0, y1), place(x1, y1), place(x1, 0), place(length, breadth / 2), place(x1, breadth), place(x1, y2), place(0, y2),
    ]);
  }

  switch (name) {
    case 'rect' || 'flowChartProcess' || 'flowChartPredefinedProcess' || 'flowChartInternalStorage':
      return polygon([Offset.zero, Offset(w, 0), Offset(w, h), Offset(0, h)]);
    case 'roundRect':
      return rounded(ss * adj('adj', 16667, 0, 50000) / 100000);
    case 'flowChartAlternateProcess':
      return rounded(ss / 6);
    case 'ellipse' || 'flowChartConnector':
      return [SubPath(ellipse(), closed: true)];
    case 'triangle' || 'flowChartExtract':
      return polygon([Offset(w * adj('adj', 50000) / 100000, 0), Offset(w, h), Offset(0, h)]);
    case 'flowChartMerge':
      return polygon([Offset.zero, Offset(w, 0), Offset(w / 2, h)]);
    case 'rtTriangle':
      return polygon([Offset(0, h), Offset.zero, Offset(w, h)]);
    case 'diamond' || 'flowChartDecision':
      return polygon([Offset(w / 2, 0), Offset(w, h / 2), Offset(w / 2, h), Offset(0, h / 2)]);
    case 'parallelogram' || 'flowChartInputOutput':
      final x = name == 'parallelogram' ? ss * adj('adj', 25000, 0, 100000 * w / ss) / 100000 : w / 5;
      return polygon([Offset(x, 0), Offset(w, 0), Offset(w - x, h), Offset(0, h)]);
    case 'trapezoid' || 'flowChartManualOperation':
      final x = name == 'trapezoid' ? ss * adj('adj', 25000, 0, 50000 * w / ss) / 100000 : w / 5;
      return name == 'trapezoid'
          ? polygon([Offset(0, h), Offset(x, 0), Offset(w - x, 0), Offset(w, h)])
          : polygon([Offset.zero, Offset(w, 0), Offset(w - x, h), Offset(x, h)]);
    case 'hexagon' || 'flowChartPreparation':
      final x = name == 'hexagon' ? ss * adj('adj', 25000, 0, 50000 * w / ss) / 100000 : w / 5;
      return polygon([Offset(0, h / 2), Offset(x, 0), Offset(w - x, 0), Offset(w, h / 2), Offset(w - x, h), Offset(x, h)]);
    case 'octagon':
      final x = ss * adj('adj', 29289, 0, 50000) / 100000;
      return polygon([
        Offset(x, 0), Offset(w - x, 0), Offset(w, x), Offset(w, h - x),
        Offset(w - x, h), Offset(x, h), Offset(0, h - x), Offset(0, x),
      ]);
    case 'pentagon':
      return polygon([
        Offset(w / 2, 0), Offset(w, h * 0.3820), Offset(w * 0.8090, h), Offset(w * 0.1910, h), Offset(0, h * 0.3820),
      ]);
    case 'homePlate':
      final x = ss * adj('adj', 50000, 0, 100000 * w / ss) / 100000;
      return polygon([Offset.zero, Offset(w - x, 0), Offset(w, h / 2), Offset(w - x, h), Offset(0, h)]);
    case 'chevron':
      final x = ss * adj('adj', 50000, 0, 100000 * w / ss) / 100000;
      return polygon([Offset.zero, Offset(w - x, 0), Offset(w, h / 2), Offset(w - x, h), Offset(0, h), Offset(x, h / 2)]);
    case 'rightArrow':
      return arrow(w, h, (a, b) => Offset(a, b));
    case 'leftArrow':
      return arrow(w, h, (a, b) => Offset(w - a, b));
    case 'downArrow':
      return arrow(h, w, (a, b) => Offset(b, a));
    case 'upArrow':
      return arrow(h, w, (a, b) => Offset(b, h - a));
    case 'leftRightArrow':
      final a1 = adj('adj1', 50000), x = ss * adj('adj2', 50000, 0, 50000 * w / ss) / 100000;
      final y1 = h / 2 - h * a1 / 200000, y2 = h / 2 + h * a1 / 200000;
      return polygon([
        Offset(0, h / 2), Offset(x, 0), Offset(x, y1), Offset(w - x, y1), Offset(w - x, 0), Offset(w, h / 2),
        Offset(w - x, h), Offset(w - x, y2), Offset(x, y2), Offset(x, h),
      ]);
    case 'plus':
      final x = ss * adj('adj', 25000, 0, 50000) / 100000;
      return polygon([
        Offset(x, 0), Offset(w - x, 0), Offset(w - x, x), Offset(w, x), Offset(w, h - x), Offset(w - x, h - x),
        Offset(w - x, h), Offset(x, h), Offset(x, h - x), Offset(0, h - x), Offset(0, x), Offset(x, x),
      ]);
    case 'star4' || 'star5' || 'star6' || 'star8':
      final n = int.parse(name.substring(4));
      final inner = adj('adj', switch (n) { 4 => 12500, 5 => 19098, 6 => 28868, _ => 38250 }, 0, 50000) / 50000;
      return polygon([
        for (var i = 0; i < 2 * n; i++)
          Offset(
            w / 2 + w / 2 * (i.isEven ? 1 : inner) * math.cos(-math.pi / 2 + i * math.pi / n),
            h / 2 + h / 2 * (i.isEven ? 1 : inner) * math.sin(-math.pi / 2 + i * math.pi / n),
          ),
      ]);
    case 'flowChartTerminator':
      final pen = _Pen(fill: true, stroke: true)..move(Offset(w * 0.1609, 0));
      pen
        ..line(Offset(w * 0.8391, 0))
        ..arc(w * 0.1609, h / 2, -math.pi / 2, math.pi)
        ..line(Offset(w * 0.1609, h))
        ..arc(w * 0.1609, h / 2, math.pi / 2, math.pi)
        ..close();
      return [for (final p in pen.done()) p.map((o) => Offset(o.dx / w, o.dy / h))];
    case 'flowChartDocument':
      final pen = _Pen(fill: true, stroke: true)..move(Offset.zero);
      pen
        ..line(Offset(w, 0))
        ..line(Offset(w, h * 17322 / 21600))
        ..cubic(Offset(w / 2, h * 17322 / 21600), Offset(w / 2, h * 23922 / 21600), Offset(0, h * 20172 / 21600))
        ..close();
      return [for (final p in pen.done()) p.map((o) => Offset(o.dx / w, o.dy / h))];
    case 'wedgeRectCallout' || 'wedgeRoundRectCallout':
      final tip = Offset(w / 2 + w * (adjust['adj1'] ?? -20833) / 100000, h / 2 + h * (adjust['adj2'] ?? 62500) / 100000);
      final left = tip.dx < w / 2;
      final base = left ? [w / 6, w / 3] : [2 * w / 3, 5 * w / 6];
      if (tip.dy > h) {
        return polygon([Offset.zero, Offset(w, 0), Offset(w, h), Offset(base[1], h), tip, Offset(base[0], h), Offset(0, h)]);
      }
      if (tip.dy < 0) {
        return polygon([Offset.zero, Offset(base[0], 0), tip, Offset(base[1], 0), Offset(w, 0), Offset(w, h), Offset(0, h)]);
      }
      return polygon([Offset.zero, Offset(w, 0), Offset(w, h), Offset(0, h)]);
    case 'line' || 'straightConnector1':
      return [const SubPath([Offset.zero, Offset(1, 1)], fill: false)];
    case 'bentConnector2':
      return open([Offset.zero, Offset(w, 0), Offset(w, h)]);
    case 'bentConnector3':
      final x = w * (adjust['adj1'] ?? 50000) / 100000;
      return open([Offset.zero, Offset(x, 0), Offset(x, h), Offset(w, h)]);
    case 'curvedConnector3':
      final x = w * (adjust['adj1'] ?? 50000) / 100000;
      final pen = _Pen(fill: false, stroke: true)..move(Offset.zero);
      pen
        ..cubic(Offset(x / 2, 0), Offset(x, h / 4), Offset(x, h / 2))
        ..cubic(Offset(x, 3 * h / 4), Offset((x + w) / 2, h), Offset(w, h));
      return [for (final p in pen.done()) p.map((o) => Offset(o.dx / w, o.dy / h))];
  }
  return null;
}

Map<String, double> adjustments(XmlElement? geometry) => {
  for (final g in geometry?.ox(Ox.a, 'avLst')?.oxAll(Ox.a, 'gd') ?? const <XmlElement>[])
    if (RegExp(r'^val\s+(-?[\d.]+)$').firstMatch((g.getAttribute('fmla') ?? '').trim()) case final m?)
      g.getAttribute('name') ?? '': double.parse(m[1]!),
};

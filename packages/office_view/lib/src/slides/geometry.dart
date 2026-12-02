// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'package:xml/xml.dart';

import '../odf_xml.dart';
import '../text/styles.dart' show lengthPx;

class SubPath {
  const SubPath(this.points, {this.closed = false, this.fill = true, this.stroke = true});

  final List<Offset> points;
  final bool closed;
  final bool fill;
  final bool stroke;

  SubPath map(Offset Function(Offset) f) =>
      SubPath([for (final p in points) f(p)], closed: closed, fill: fill, stroke: stroke);
}

class Geometry {
  const Geometry(this.view, this.paths);

  final Rect view;
  final List<SubPath> paths;

  static Geometry? enhanced(XmlElement geometry) {
    final view = viewBox(geometry.attr(Ns.svg, 'viewBox'));
    final path = geometry.attr(Ns.draw, 'enhanced-path');
    if (view == null || path == null) return null;
    final pen = _Pen()..run(path, _Formulas(geometry, view));
    var paths = pen.finish();
    final flipX = geometry.attr(Ns.draw, 'mirror-horizontal') == 'true';
    final flipY = geometry.attr(Ns.draw, 'mirror-vertical') == 'true';
    if (flipX || flipY) {
      paths = [
        for (final p in paths)
          p.map((o) => Offset(
            flipX ? view.left + view.right - o.dx : o.dx,
            flipY ? view.top + view.bottom - o.dy : o.dy,
          )),
      ];
    }
    return Geometry(view, paths);
  }

  static Geometry? svg(XmlElement shape) {
    final view = viewBox(shape.attr(Ns.svg, 'viewBox'));
    final data = shape.attr(Ns.svg, 'd');
    if (view == null || data == null) return null;
    final pen = _Pen()..svg(data);
    return Geometry(view, pen.finish());
  }

  Geometry refit() {
    final points = paths.expand((p) => p.points);
    if (points.isEmpty) return this;
    var left = double.infinity, top = double.infinity;
    var right = -double.infinity, bottom = -double.infinity;
    for (final p in points) {
      left = math.min(left, p.dx);
      right = math.max(right, p.dx);
      top = math.min(top, p.dy);
      bottom = math.max(bottom, p.dy);
    }
    return Geometry(
      Rect.fromLTWH(left, top, math.max(right - left, 1e-6), math.max(bottom - top, 1e-6)),
      paths,
    );
  }

  List<SubPath> fractions() => [
    for (final p in paths)
      p.map((o) => Offset((o.dx - view.left) / view.width, (o.dy - view.top) / view.height)),
  ];
}

Rect? viewBox(String? text) {
  if (text == null) return null;
  final n = text.trim().split(RegExp(r'[\s,]+')).map(double.tryParse).whereType<double>().toList();
  if (n.length != 4 || n[2] <= 0 || n[3] <= 0) return null;
  return Rect.fromLTWH(n[0], n[1], n[2], n[3]);
}

List<Offset> pointList(String? text) {
  if (text == null) return const [];
  final n = text.trim().split(RegExp(r'[\s,]+')).map(double.tryParse).whereType<double>().toList();
  return [for (var i = 0; i + 1 < n.length; i += 2) Offset(n[i], n[i + 1])];
}

List<Offset> ellipse([int segments = 72]) => [
  for (var i = 0; i < segments; i++)
    Offset(0.5 + 0.5 * math.cos(2 * math.pi * i / segments), 0.5 + 0.5 * math.sin(2 * math.pi * i / segments)),
];

class Affine {
  const Affine(this.a, this.b, this.c, this.d, this.e, this.f);

  static const identity = Affine(1, 0, 0, 1, 0, 0);

  final double a, b, c, d, e, f;

  Affine then(Affine o) => Affine(
    o.a * a + o.c * b,
    o.b * a + o.d * b,
    o.a * c + o.c * d,
    o.b * c + o.d * d,
    o.a * e + o.c * f + o.e,
    o.b * e + o.d * f + o.f,
  );

  Offset apply(Offset p) => Offset(a * p.dx + c * p.dy + e, b * p.dx + d * p.dy + f);

  static Affine? parse(String? text) {
    if (text == null) return null;
    var placement = identity;
    var read = 0;
    for (final m in RegExp(r'([a-zA-Z]+)\s*\(([^)]*)\)').allMatches(text)) {
      final numbers = [
        for (final word in m.group(2)!.split(RegExp(r'[\s,]+')))
          if (word.isNotEmpty) ?(lengthPx(word) ?? double.tryParse(word)),
      ];
      final step = _step(m.group(1)!, numbers);
      if (step == null) continue;
      placement = placement.then(step);
      read++;
    }
    return read > 0 ? placement : null;
  }

  static Affine? _step(String name, List<double> n) {
    if (n.isEmpty) return null;
    return switch (name) {
      'translate' => Affine(1, 0, 0, 1, n[0], n.length > 1 ? n[1] : 0),
      'scale' => Affine(n[0], 0, 0, n.length > 1 ? n[1] : n[0], 0, 0),
      'rotate' => Affine(math.cos(n[0]), -math.sin(n[0]), math.sin(n[0]), math.cos(n[0]), 0, 0),
      'skewX' => Affine(1, 0, math.tan(n[0]), 1, 0, 0),
      'skewY' => Affine(1, math.tan(n[0]), 0, 1, 0, 0),
      'matrix' when n.length >= 6 => Affine(n[0], n[1], n[2], n[3], n[4], n[5]),
      _ => null,
    };
  }
}

const _curveSegments = 16;
const _degreesPerSegment = 6.0;
const _maxDepth = 64;

class _Formulas {
  _Formulas(XmlElement geometry, this.view)
    : byName = {
        for (final e in geometry.childrenOf(Ns.draw, 'equation'))
          ?e.attr(Ns.draw, 'name'): e.attr(Ns.draw, 'formula') ?? '',
      },
      modifiers = (geometry.attr(Ns.draw, 'modifiers') ?? '')
          .trim()
          .split(RegExp(r'\s+'))
          .map(double.tryParse)
          .whereType<double>()
          .toList();

  final Map<String, String> byName;
  final List<double> modifiers;
  final Rect view;
  final known = <String, double>{};
  int depth = 0;

  double named(String name) {
    if (known[name] case final v?) return v;
    final text = byName[name];
    if (text == null || depth >= _maxDepth) return 0;
    depth++;
    final value = evaluate(text);
    depth--;
    known[name] = value;
    return value;
  }

  double modifier(int index) => index < modifiers.length ? modifiers[index] : 0;

  double? constant(String name) => switch (name) {
    'left' => view.left,
    'top' => view.top,
    'right' => view.right,
    'bottom' => view.bottom,
    'width' || 'logwidth' => view.width,
    'height' || 'logheight' => view.height,
    'pi' => math.pi,
    'hasstroke' || 'hasfill' => 1,
    'xstretch' || 'ystretch' => 0,
    _ => null,
  };

  double evaluate(String text) => _Expression(text, this).expression();
}

class _Expression {
  _Expression(this.text, this.formulas, [this.at = 0]);

  final String text;
  final _Formulas formulas;
  int at;

  static bool _isSpace(int c) => c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D;
  static bool _isDigit(int c) => c >= 0x30 && c <= 0x39;
  static bool _isAlpha(int c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

  void skip() {
    while (at < text.length && _isSpace(text.codeUnitAt(at))) {
      at++;
    }
  }

  int? peek() {
    skip();
    return at < text.length ? text.codeUnitAt(at) : null;
  }

  bool take(String c) {
    if (peek() == c.codeUnitAt(0)) {
      at++;
      return true;
    }
    return false;
  }

  double expression() {
    var value = term();
    while (true) {
      if (take('+')) {
        value += term();
      } else if (take('-')) {
        value -= term();
      } else {
        return value;
      }
    }
  }

  double term() {
    var value = factor();
    while (true) {
      if (take('*')) {
        value *= factor();
      } else if (take('/')) {
        final divisor = factor();
        value = divisor == 0 ? 0 : value / divisor;
      } else {
        return value;
      }
    }
  }

  double factor() {
    if (take('-')) return -factor();
    if (take('+')) return factor();
    if (take('(')) {
      final value = expression();
      take(')');
      return value;
    }
    if (take('?')) return formulas.named(word());
    if (take(r'$')) return formulas.modifier(int.tryParse(word()) ?? 0);
    final c = peek();
    if (c != null && _isAlpha(c)) {
      final name = word();
      if (take('(')) return _call(name, arguments());
      return formulas.constant(name) ?? 0;
    }
    return number();
  }

  List<double> arguments() {
    final out = <double>[];
    if (take(')')) return out;
    while (true) {
      out.add(expression());
      if (!take(',')) {
        take(')');
        return out;
      }
    }
  }

  String word() {
    skip();
    final start = at;
    while (at < text.length) {
      final c = text.codeUnitAt(at);
      if (!_isAlpha(c) && !_isDigit(c) && c != 0x5F) break;
      at++;
    }
    return text.substring(start, at);
  }

  double number() {
    skip();
    final start = at;
    while (at < text.length && (_isDigit(text.codeUnitAt(at)) || text.codeUnitAt(at) == 0x2E)) {
      at++;
    }
    if (start == at) {
      at++;
      return 0;
    }
    return double.tryParse(text.substring(start, at)) ?? 0;
  }
}

double _call(String name, List<double> args) {
  double arg(int n) => n < args.length ? args[n] : 0;
  return switch (name) {
    'abs' => arg(0).abs(),
    'sqrt' => math.sqrt(math.max(0, arg(0))),
    'sin' => math.sin(arg(0)),
    'cos' => math.cos(arg(0)),
    'tan' => math.tan(arg(0)),
    'atan' => math.atan(arg(0)),
    'atan2' => math.atan2(arg(0), arg(1)),
    'min' => math.min(arg(0), arg(1)),
    'max' => math.max(arg(0), arg(1)),
    'if' => arg(0) > 0 ? arg(1) : arg(2),
    _ => 0,
  };
}

class _Pen {
  final done = <SubPath>[];
  var points = <Offset>[];
  var closed = false;
  var fill = true;
  var stroke = true;

  Offset get at => points.isEmpty ? Offset.zero : points.last;

  void brk() {
    if (points.length >= 2) {
      done.add(SubPath(points, closed: closed, fill: fill, stroke: stroke));
    }
    points = [];
    closed = false;
  }

  List<SubPath> finish() {
    brk();
    return done;
  }

  void run(String path, _Formulas formulas) {
    final tokens = _Tokens(path, formulas);
    String? command;
    while (true) {
      final token = tokens.next();
      if (token is String) {
        command = token;
        this.command(token, tokens);
      } else if (token is double) {
        if (command == null) return;
        tokens.pushed = token;
        this.command(command, tokens);
        if (tokens.pushed != null) return;
      } else {
        return;
      }
    }
  }

  void command(String letter, _Tokens t) {
    switch (letter) {
      case 'M':
        final p = t.point();
        brk();
        points.add(p);
      case 'L':
        points.add(t.point());
      case 'C':
        final a = t.point(), b = t.point(), end = t.point();
        cubic(a, b, end);
      case 'Q':
        final control = t.point(), end = t.point();
        final from = at;
        cubic(from + (control - from) * (2 / 3), end + (control - end) * (2 / 3), end);
      case 'Z':
        closed = true;
        brk();
      case 'N':
        brk();
      case 'F':
        fill = false;
      case 'S':
        stroke = false;
      case 'T' || 'U':
        final centre = t.point(), radii = t.point();
        final from = t.number(), to = t.number();
        if (letter == 'U') brk();
        arc(centre, radii, from, to);
      case 'X' || 'Y':
        quadrant(t.point(), letter == 'X');
      case 'A' || 'B' || 'W' || 'V':
        final corner = t.point(), opposite = t.point(), from = t.point(), to = t.point();
        if (letter == 'B' || letter == 'V') brk();
        boxArc(corner, opposite, from, to, letter == 'W' || letter == 'V');
    }
  }

  void svg(String data) {
    final scan = _Numbers(data);
    var command = ' ';
    Offset? reflected;
    var start = Offset.zero;
    while (true) {
      final letter = scan.command();
      if (letter != null) {
        command = letter;
      } else if (!scan.hasNumber()) {
        return;
      }
      final lower = command.toLowerCase();
      final relative = command == lower;
      final here = at;
      Offset offset(Offset p) => relative ? here + p : p;
      switch (lower) {
        case 'm':
          final to = scan.point();
          if (to == null) return;
          brk();
          points.add(offset(to));
          start = offset(to);
          reflected = null;
          command = relative ? 'l' : 'L';
        case 'l':
          final to = scan.point();
          if (to == null) return;
          points.add(offset(to));
          reflected = null;
        case 'h':
          final x = scan.number();
          if (x == null) return;
          points.add(Offset(relative ? here.dx + x : x, here.dy));
          reflected = null;
        case 'v':
          final y = scan.number();
          if (y == null) return;
          points.add(Offset(here.dx, relative ? here.dy + y : y));
          reflected = null;
        case 'c' || 's' || 'q' || 't':
          final next = svgCurve(lower, scan, offset, reflected);
          if (next == null) return;
          reflected = next;
        case 'a':
          for (var i = 0; i < 5; i++) {
            if (scan.number() == null) return;
          }
          final to = scan.point();
          if (to == null) return;
          points.add(offset(to));
          reflected = null;
        case 'z':
          closed = true;
          brk();
          points.add(start);
          reflected = null;
        default:
          return;
      }
    }
  }

  Offset? svgCurve(String lower, _Numbers scan, Offset Function(Offset) offset, Offset? reflected) {
    final here = at;
    Offset quadratic(Offset end, Offset control) => end + (control - end) * (2 / 3);
    final Offset first, second, end;
    switch (lower) {
      case 'c':
        final a = scan.point(), b = scan.point(), e = scan.point();
        if (a == null || b == null || e == null) return null;
        (first, second, end) = (offset(a), offset(b), offset(e));
      case 's':
        final b = scan.point(), e = scan.point();
        if (b == null || e == null) return null;
        (first, second, end) = (reflected ?? here, offset(b), offset(e));
      case 'q':
        final c = scan.point(), e = scan.point();
        if (c == null || e == null) return null;
        final (cc, ee) = (offset(c), offset(e));
        (first, second, end) = (quadratic(here, cc), quadratic(ee, cc), ee);
      default:
        final e = scan.point();
        if (e == null) return null;
        final ee = offset(e);
        final c = reflected ?? here;
        (first, second, end) = (quadratic(here, c), quadratic(ee, c), ee);
    }
    cubic(first, second, end);
    return end * 2 - second;
  }

  void cubic(Offset a, Offset b, Offset end) {
    final from = at;
    for (var step = 1; step <= _curveSegments; step++) {
      final t = step / _curveSegments;
      final u = 1 - t;
      points.add(from * (u * u * u) + a * (3 * u * u * t) + b * (3 * u * t * t) + end * (t * t * t));
    }
  }

  void arc(Offset centre, Offset radii, double from, double to) {
    var sweep = to - from;
    if (sweep <= 0) sweep += 360;
    final steps = math.max(2, (sweep / _degreesPerSegment).ceil());
    for (var step = 0; step <= steps; step++) {
      final angle = (from + sweep * step / steps) * math.pi / 180;
      points.add(centre + Offset(radii.dx * math.cos(angle), radii.dy * math.sin(angle)));
    }
  }

  void quadrant(Offset to, bool xFirst) {
    final from = at;
    final centre = xFirst ? Offset(from.dx, to.dy) : Offset(to.dx, from.dy);
    final radii = Offset((to.dx - from.dx).abs(), (to.dy - from.dy).abs());
    if (radii.dx == 0 || radii.dy == 0) {
      points.add(to);
      return;
    }
    double angleOf(Offset p) => math.atan2(p.dy - centre.dy, p.dx - centre.dx) * 180 / math.pi;
    final start = angleOf(from);
    var sweep = angleOf(to) - start;
    while (sweep > 180) {
      sweep -= 360;
    }
    while (sweep < -180) {
      sweep += 360;
    }
    final steps = math.max(2, (sweep.abs() / _degreesPerSegment).ceil());
    for (var step = 1; step <= steps; step++) {
      final angle = (start + sweep * step / steps) * math.pi / 180;
      points.add(centre + Offset(radii.dx * math.cos(angle), radii.dy * math.sin(angle)));
    }
  }

  void boxArc(Offset corner, Offset opposite, Offset from, Offset to, bool clockwise) {
    final centre = (corner + opposite) / 2;
    final radii = Offset((opposite.dx - corner.dx).abs() / 2, (opposite.dy - corner.dy).abs() / 2);
    if (radii.dx == 0 || radii.dy == 0) {
      points.add(to);
      return;
    }
    double angleOf(Offset p) =>
        math.atan2((p.dy - centre.dy) / radii.dy, (p.dx - centre.dx) / radii.dx) * 180 / math.pi;
    final start = angleOf(from), end = angleOf(to);
    var sweep = clockwise ? start - end : end - start;
    if (sweep <= 0) sweep += 360;
    final target = clockwise ? start - sweep : start + sweep;
    final steps = math.max(2, ((target - start).abs() / _degreesPerSegment).ceil());
    for (var step = 0; step <= steps; step++) {
      final angle = (start + (target - start) * step / steps) * math.pi / 180;
      points.add(centre + Offset(radii.dx * math.cos(angle), radii.dy * math.sin(angle)));
    }
  }
}

class _Numbers {
  _Numbers(this.text);

  final String text;
  int at = 0;

  void skip() {
    while (at < text.length) {
      final c = text.codeUnitAt(at);
      if (c != 0x20 && c != 0x09 && c != 0x0A && c != 0x0D && c != 0x2C) break;
      at++;
    }
  }

  String? command() {
    skip();
    if (at >= text.length) return null;
    final c = text[at];
    if (RegExp(r'[a-zA-Z]').hasMatch(c) && c != 'e' && c != 'E') {
      at++;
      return c;
    }
    return null;
  }

  bool hasNumber() {
    skip();
    return at < text.length && RegExp(r'[0-9.+\-]').hasMatch(text[at]);
  }

  double? number() {
    if (!hasNumber()) return null;
    final start = at;
    if (text[at] == '-' || text[at] == '+') at++;
    var seenPoint = false;
    while (at < text.length) {
      final c = text[at];
      if (_Expression._isDigit(c.codeUnitAt(0))) {
        at++;
      } else if (c == '.' && !seenPoint) {
        seenPoint = true;
        at++;
      } else if (c == 'e' || c == 'E') {
        at++;
        if (at < text.length && (text[at] == '-' || text[at] == '+')) at++;
      } else {
        break;
      }
    }
    return double.tryParse(text.substring(start, at));
  }

  Offset? point() {
    final x = number();
    final y = number();
    return x == null || y == null ? null : Offset(x, y);
  }
}

class _Tokens {
  _Tokens(this.text, this.formulas);

  final String text;
  final _Formulas formulas;
  int at = 0;
  double? pushed;

  Object? next() {
    if (pushed case final n?) {
      pushed = null;
      return n;
    }
    while (at < text.length) {
      final c = text.codeUnitAt(at);
      if (c != 0x20 && c != 0x09 && c != 0x0A && c != 0x0D && c != 0x2C) break;
      at++;
    }
    if (at >= text.length) return null;
    if (_Expression._isAlpha(text.codeUnitAt(at))) return text[at++];
    final expression = _Expression(text, formulas, at);
    final value = expression.factor();
    at = expression.at;
    return value;
  }

  double number() => switch (next()) {
    final double n => n,
    _ => 0,
  };

  Offset point() => Offset(number(), number());
}

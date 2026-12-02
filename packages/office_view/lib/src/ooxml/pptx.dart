// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:xml/xml.dart';

import '../grid/model.dart' show VerticalAlign;
import '../slides/model.dart';
import '../slides/reader.dart' show naturalSize;
import '../text/model.dart';
import '../text/numbering.dart';
import '../text/styles.dart' show guessKind;
import 'package.dart';
import 'shapes.dart';
import 'xml.dart';

const _maxDepth = 32;
const _maxShapes = 5000;
const _defaultSlide = Size(12192000 / emuPerPixel, 6858000 / emuPerPixel);
const _lineFactor = 1.2;

const _mediumStyle2 = '''
<a:tblStyle xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
<a:wholeTbl><a:tcTxStyle><a:schemeClr val="dk1"/></a:tcTxStyle><a:tcStyle><a:tcBdr>
<a:left><a:ln w="12700"><a:solidFill><a:schemeClr val="lt1"/></a:solidFill></a:ln></a:left>
</a:tcBdr><a:fill><a:solidFill><a:schemeClr val="accent1"><a:tint val="20000"/></a:schemeClr></a:solidFill></a:fill></a:tcStyle></a:wholeTbl>
<a:band1H><a:tcStyle><a:fill><a:solidFill><a:schemeClr val="accent1"><a:tint val="40000"/></a:schemeClr></a:solidFill></a:fill></a:tcStyle></a:band1H>
<a:lastCol><a:tcTxStyle b="on"><a:schemeClr val="lt1"/></a:tcTxStyle><a:tcStyle><a:fill><a:solidFill><a:schemeClr val="accent1"/></a:solidFill></a:fill></a:tcStyle></a:lastCol>
<a:firstCol><a:tcTxStyle b="on"><a:schemeClr val="lt1"/></a:tcTxStyle><a:tcStyle><a:fill><a:solidFill><a:schemeClr val="accent1"/></a:solidFill></a:fill></a:tcStyle></a:firstCol>
<a:lastRow><a:tcTxStyle b="on"><a:schemeClr val="lt1"/></a:tcTxStyle><a:tcStyle><a:fill><a:solidFill><a:schemeClr val="accent1"/></a:solidFill></a:fill></a:tcStyle></a:lastRow>
<a:firstRow><a:tcTxStyle b="on"><a:schemeClr val="lt1"/></a:tcTxStyle><a:tcStyle><a:fill><a:solidFill><a:schemeClr val="accent1"/></a:solidFill></a:fill></a:tcStyle></a:firstRow>
</a:tblStyle>''';
const _mediumStyle2Id = '{5C22544A-7EE6-4342-B048-85BDC9FD1C3A}';

const _fillKinds = {'noFill', 'solidFill', 'gradFill', 'blipFill', 'pattFill', 'grpFill'};
const _bulletKinds = {'buNone', 'buChar', 'buAutoNum', 'buBlip'};
const _bulletColors = {'buClrTx', 'buClr'};
const _bulletSizes = {'buSzTx', 'buSzPct', 'buSzPts'};
const _bulletFonts = {'buFontTx', 'buFont'};
const _colorKinds = {'srgbClr', 'schemeClr', 'sysClr', 'prstClr', 'scrgbClr', 'hslClr'};
const _presetColors = {
  'black': 0x000000, 'white': 0xFFFFFF, 'red': 0xFF0000, 'green': 0x008000, 'blue': 0x0000FF, 'yellow': 0xFFFF00,
  'gray': 0x808080, 'grey': 0x808080, 'orange': 0xFFA500, 'purple': 0x800080, 'darkBlue': 0x00008B,
  'darkRed': 0x8B0000, 'darkGreen': 0x006400, 'lightGray': 0xD3D3D3, 'cyan': 0x00FFFF, 'magenta': 0xFF00FF,
};
const _symbolFonts = ['wingdings', 'symbol', 'webdings', 'marlett'];

double _emu(String? value) => (double.tryParse(value ?? '') ?? 0) / emuPerPixel;

double _fraction(String? value, [double fallback = 0]) {
  final v = value?.trim();
  if (v == null || v.isEmpty) return fallback;
  if (v.endsWith('%')) return (double.tryParse(v.substring(0, v.length - 1)) ?? 0) / 100;
  return (double.tryParse(v) ?? fallback * 100000) / 100000;
}

(double, double, double) _hsl(int rgb) {
  final r = (rgb >> 16 & 0xFF) / 255, g = (rgb >> 8 & 0xFF) / 255, b = (rgb & 0xFF) / 255;
  final high = math.max(r, math.max(g, b)), low = math.min(r, math.min(g, b));
  final l = (high + low) / 2;
  if (high == low) return (0, 0, l);
  final d = high - low;
  final s = l > 0.5 ? d / (2 - high - low) : d / (high + low);
  var h = high == r ? (g - b) / d + (g < b ? 6 : 0) : (high == g ? (b - r) / d + 2 : (r - g) / d + 4);
  return (h / 6, s, l);
}

int _rgb(double h, double s, double l) {
  int byte(double v) => (v.clamp(0, 1) * 255).round();
  if (s == 0) return byte(l) << 16 | byte(l) << 8 | byte(l);
  final q = l < 0.5 ? l * (1 + s) : l + s - l * s;
  final p = 2 * l - q;
  double channel(double t) {
    var x = t;
    if (x < 0) x += 1;
    if (x > 1) x -= 1;
    if (x < 1 / 6) return p + (q - p) * 6 * x;
    if (x < 1 / 2) return q;
    if (x < 2 / 3) return p + (q - p) * (2 / 3 - x) * 6;
    return p;
  }

  return byte(channel(h + 1 / 3)) << 16 | byte(channel(h)) << 8 | byte(channel(h - 1 / 3));
}

class _Props {
  final attributes = <String, String>{};
  final children = <String, XmlElement>{};

  void absorb(XmlElement? e, {bool attributesOnly = false}) {
    if (e == null) return;
    for (final a in e.attributes) {
      attributes[a.name.local] = a.value;
    }
    if (attributesOnly) return;
    for (final c in e.childElements) {
      final local = c.name.local;
      for (final group in [_fillKinds, _bulletKinds, _bulletColors, _bulletSizes, _bulletFonts]) {
        if (group.contains(local)) children.removeWhere((k, _) => group.contains(k));
      }
      children[local] = c;
    }
  }

  _Props copy() => _Props()
    ..attributes.addAll(attributes)
    ..children.addAll(children);

  XmlElement? bullet() {
    for (final k in _bulletKinds) {
      if (children[k] case final e?) return e;
    }
    return null;
  }

  XmlElement? fillOf() {
    for (final k in _fillKinds) {
      if (children[k] case final e?) return e;
    }
    return null;
  }
}

class _Master {
  _Master(this.path, this.root, this.colorMap, this.theme);

  final String path;
  final XmlElement root;
  final Map<String, String> colorMap;
  final _Theme theme;
}

class _Layout {
  _Layout(this.path, this.root, this.master);

  final String path;
  final XmlElement root;
  final _Master master;
}

class _Theme {
  final colors = <String, int>{};
  String major = 'Calibri Light';
  String minor = 'Calibri';
  List<XmlElement> fills = const [];
  List<XmlElement> lines = const [];
  List<XmlElement> backgrounds = const [];
}

class _Placement {
  const _Placement(this.scaleX, this.scaleY, this.dx, this.dy, this.turn);

  static const identity = _Placement(1, 1, 0, 0, Affine.identity);

  final double scaleX;
  final double scaleY;
  final double dx;
  final double dy;
  final Affine turn;
}

class _Text {
  _Text({
    required this.sources,
    required this.base,
    required this.part,
    required this.colors,
    this.scale = 1,
    this.spacingCut = 0,
    this.seed,
  });

  final List<XmlElement?> sources;
  final _Props base;
  final String part;
  final _Colors colors;
  final double scale;
  final double spacingCut;
  final _Props? seed;
}

class _Colors {
  _Colors(this.theme, this.map, [this.placeholder]);

  final _Theme theme;
  final Map<String, String> map;
  final int? placeholder;

  _Colors withPlaceholder(int? color) => _Colors(theme, map, color);

  int? of(XmlElement? holder) {
    if (holder == null) return null;
    for (final c in holder.childElements) {
      if (_colorKinds.contains(c.name.local)) return resolve(c);
    }
    return null;
  }

  int? resolve(XmlElement c) {
    int? rgb;
    final val = c.getAttribute('val');
    switch (c.name.local) {
      case 'srgbClr':
        rgb = int.tryParse(val ?? '', radix: 16);
      case 'sysClr':
        rgb = int.tryParse(c.getAttribute('lastClr') ?? '', radix: 16) ?? (val == 'window' ? 0xFFFFFF : 0);
      case 'prstClr':
        rgb = _presetColors[val];
      case 'scrgbClr':
        int channel(String n) => (math.pow(_fraction(c.getAttribute(n)).clamp(0, 1), 1 / 2.2) * 255).round();
        rgb = channel('r') << 16 | channel('g') << 8 | channel('b');
      case 'hslClr':
        rgb = _rgb(
          (double.tryParse(c.getAttribute('hue') ?? '') ?? 0) / 21600000,
          _fraction(c.getAttribute('sat')),
          _fraction(c.getAttribute('lum')),
        );
      case 'schemeClr':
        if (val == 'phClr') {
          final p = placeholder;
          return p == null ? null : _modified(p & 0xFFFFFF, c, p >>> 24);
        }
        rgb = theme.colors[map[val] ?? val];
    }
    return rgb == null ? null : _modified(rgb, c, 0xFF);
  }

  int _modified(int rgb, XmlElement c, int alpha) {
    var (r, g, b) = _unpack(rgb);
    var a = alpha / 255;
    for (final m in c.childElements) {
      final v = _fraction(m.getAttribute('val'));
      final local = m.name.local;
      switch (local) {
        case 'lumMod' || 'lumOff' || 'satMod':
          var (h, s, l) = _hsl(_pack(r, g, b));
          if (local == 'lumMod') l *= v;
          if (local == 'lumOff') l += v;
          if (local == 'satMod') s *= v;
          (r, g, b) = _unpack(_rgb(h, s.clamp(0, 1), l.clamp(0, 1)));
        case 'tint':
          (r, g, b) = (_light(r, (x) => x * v + 1 - v), _light(g, (x) => x * v + 1 - v), _light(b, (x) => x * v + 1 - v));
        case 'shade':
          (r, g, b) = (_light(r, (x) => x * v), _light(g, (x) => x * v), _light(b, (x) => x * v));
        case 'alpha':
          a = v;
        case 'alphaMod':
          a *= v;
        case 'alphaOff':
          a += v;
      }
    }
    return (a.clamp(0, 1) * 255).round() << 24 | _pack(r, g, b);
  }

  int get text => 0xFF000000 | (theme.colors[map['tx1'] ?? 'dk1'] ?? 0);

  static double _light(double channel, double Function(double) change) {
    final linear = channel <= 0.04045 ? channel / 12.92 : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
    final changed = change(linear).clamp(0.0, 1.0);
    return changed <= 0.0031308 ? changed * 12.92 : 1.055 * math.pow(changed, 1 / 2.4) - 0.055;
  }

  static int _pack(double r, double g, double b) {
    int byte(double v) => (v.clamp(0, 1) * 255).round();
    return byte(r) << 16 | byte(g) << 8 | byte(b);
  }

  static (double, double, double) _unpack(int rgb) =>
      ((rgb >> 16 & 0xFF) / 255, (rgb >> 8 & 0xFF) / 255, (rgb & 0xFF) / 255);
}

class PptxReader {
  PptxReader(this._package);

  final OoxmlPackage _package;
  final _masters = <String, _Master>{};
  final _layouts = <String, _Layout>{};
  final _themes = <String, _Theme>{};
  final _tableStyles = <String, XmlElement>{};
  XmlElement? _defaultText;
  int _count = 0;
  int _number = 0;

  Deck read() {
    final main = _package.main;
    final presentation = _package.xmlPart(main)?.rootElement;
    if (presentation == null) throw const OoxmlException('the presentation part is missing');
    final size = presentation.ox(Ox.p, 'sldSz');
    final cx = _emu(size?.getAttribute('cx')), cy = _emu(size?.getAttribute('cy'));
    final slideSize = cx > 0 && cy > 0 ? Size(cx, cy) : _defaultSlide;
    _defaultText = presentation.ox(Ox.p, 'defaultTextStyle');
    final styles = _xml(_package.related(main, 'tableStyles'));
    for (final s in styles?.rootElement.oxAll(Ox.a, 'tblStyle') ?? const <XmlElement>[]) {
      _tableStyles[s.getAttribute('styleId') ?? ''] = s;
    }
    final slides = <Slide>[];
    for (final id in presentation.ox(Ox.p, 'sldIdLst')?.oxAll(Ox.p, 'sldId') ?? const <XmlElement>[]) {
      final path = _package.target(main, id.oxAttr(Ox.r, 'id'));
      final root = _xml(path)?.rootElement;
      if (path == null || root == null) continue;
      _number = slides.length + 1;
      slides.add(_slide(path, root, slideSize));
    }
    return Deck(slides);
  }

  XmlDocument? _xml(String? path) {
    if (path == null) return null;
    try {
      return _package.xmlPart(path);
    } on OoxmlException {
      return null;
    }
  }

  _Theme _theme(String? path) => _themes.putIfAbsent(path ?? '', () {
    final theme = _Theme();
    final elements = _xml(path)?.rootElement.ox(Ox.a, 'themeElements');
    for (final c in elements?.ox(Ox.a, 'clrScheme')?.childElements ?? const <XmlElement>[]) {
      final value = c.childElements.firstOrNull;
      if (value == null) continue;
      final rgb = value.name.local == 'sysClr' ? value.getAttribute('lastClr') : value.getAttribute('val');
      final parsed = int.tryParse(rgb ?? '', radix: 16);
      if (parsed != null) theme.colors[c.name.local] = parsed;
    }
    final fonts = elements?.ox(Ox.a, 'fontScheme');
    theme.major = fonts?.path(Ox.a, ['majorFont', 'latin'])?.getAttribute('typeface') ?? theme.major;
    theme.minor = fonts?.path(Ox.a, ['minorFont', 'latin'])?.getAttribute('typeface') ?? theme.minor;
    final format = elements?.ox(Ox.a, 'fmtScheme');
    theme.fills = format?.ox(Ox.a, 'fillStyleLst')?.childElements.toList() ?? const [];
    theme.lines = format?.ox(Ox.a, 'lnStyleLst')?.childElements.toList() ?? const [];
    theme.backgrounds = format?.ox(Ox.a, 'bgFillStyleLst')?.childElements.toList() ?? const [];
    return theme;
  });

  _Master? _master(String? path) {
    if (path == null) return null;
    if (_masters[path] case final m?) return m;
    final root = _xml(path)?.rootElement;
    if (root == null) return null;
    final map = <String, String>{
      for (final a in root.ox(Ox.p, 'clrMap')?.attributes ?? const <XmlAttribute>[]) a.name.local: a.value,
    };
    if (map.isEmpty) map.addAll({'bg1': 'lt1', 'tx1': 'dk1', 'bg2': 'lt2', 'tx2': 'dk2'});
    return _masters[path] = _Master(path, root, map, _theme(_package.related(path, 'theme')));
  }

  _Layout? _layout(String? path) {
    if (path == null) return null;
    if (_layouts[path] case final l?) return l;
    final root = _xml(path)?.rootElement;
    final master = _master(_package.related(path, 'slideMaster'));
    if (root == null || master == null) return null;
    return _layouts[path] = _Layout(path, root, master);
  }

  static Iterable<XmlElement> _tree(XmlElement root) =>
      root.path(Ox.p, ['cSld', 'spTree'])?.unwrapped ?? const <XmlElement>[];

  static XmlElement? _placeholderOf(XmlElement shape) {
    for (final holder in ['nvSpPr', 'nvPicPr', 'nvGraphicFramePr', 'nvCxnSpPr']) {
      final ph = shape.ox(Ox.p, holder)?.path(Ox.p, ['nvPr', 'ph']);
      if (ph != null) return ph;
    }
    return null;
  }

  static String _kind(String? type) => switch (type) {
    'ctrTitle' || 'title' => 'title',
    null || 'obj' || 'body' || 'subTitle' => 'body',
    _ => type,
  };

  static XmlElement? _match(XmlElement root, XmlElement ph, {required bool byIndex}) {
    final idx = ph.getAttribute('idx');
    final type = ph.getAttribute('type');
    XmlElement? typed;
    for (final shape in _tree(root)) {
      final other = _placeholderOf(shape);
      if (other == null) continue;
      if (byIndex && idx != null && other.getAttribute('idx') == idx) return shape;
      if (typed == null && _kind(other.getAttribute('type')) == _kind(type)) {
        if (type != null || other.getAttribute('type') == null || !byIndex) typed = shape;
      }
    }
    return typed;
  }

  Fill? _background(XmlElement? root, _Colors colors) {
    final bg = root?.path(Ox.p, ['cSld', 'bg']);
    if (bg == null) return null;
    final props = bg.ox(Ox.p, 'bgPr');
    if (props != null) {
      final fill = props.childElements.where((e) => _fillKinds.contains(e.name.local)).firstOrNull;
      return fill == null ? null : _fill(fill, colors, '');
    }
    final ref = bg.ox(Ox.p, 'bgRef');
    if (ref == null) return null;
    final idx = int.tryParse(ref.getAttribute('idx') ?? '') ?? 0;
    final list = idx >= 1001 ? colors.theme.backgrounds : colors.theme.fills;
    final at = idx >= 1001 ? idx - 1001 : idx - 1;
    if (at < 0 || at >= list.length) return null;
    return _fill(list[at], colors.withPlaceholder(colors.of(ref)), '');
  }

  Slide _slide(String path, XmlElement root, Size size) {
    _count = 0;
    final layout = _layout(_package.related(path, 'slideLayout'));
    final master = layout?.master;
    final colors = _Colors(master?.theme ?? _Theme(), master?.colorMap ?? const {});
    final background = _background(root, colors) ?? _background(layout?.root, colors) ?? _background(master?.root, colors);
    final shapes = <SlideShape>[];
    final showMaster = root.getAttribute('showMasterSp') != '0';
    if (master != null && showMaster && layout!.root.getAttribute('showMasterSp') != '0') {
      for (final e in _tree(master.root)) {
        if (_placeholderOf(e) == null) _shape(e, master.path, null, null, colors, _Placement.identity, shapes, 0);
      }
    }
    if (layout != null && showMaster) {
      for (final e in _tree(layout.root)) {
        if (_placeholderOf(e) == null) _shape(e, layout.path, null, null, colors, _Placement.identity, shapes, 0);
      }
    }
    for (final e in _tree(root)) {
      _shape(e, path, layout, master, colors, _Placement.identity, shapes, 0);
    }
    return Slide(
      size: size,
      background: background,
      shapes: shapes,
      notes: _notes(path, colors),
      hidden: root.getAttribute('show') == '0',
    );
  }

  List<Block> _notes(String slide, _Colors colors) {
    final path = _package.related(slide, 'notesSlide');
    final root = _xml(path)?.rootElement;
    if (path == null || root == null) return const [];
    final shapes = _tree(root).where((e) => e.ox(Ox.p, 'txBody') != null).toList();
    final bodies = shapes.where((e) => _placeholderOf(e)?.getAttribute('type') == 'body').toList();
    final out = <Block>[];
    for (final e in bodies.isNotEmpty ? bodies : shapes.where((e) => _placeholderOf(e) == null)) {
      final base = _Props()..attributes['sz'] = '1200';
      out.addAll(_blocks(e.ox(Ox.p, 'txBody')!, _Text(sources: const [], base: base, part: path, colors: colors)));
    }
    return _hasText(out) ? out : const [];
  }

  void _shape(
    XmlElement e,
    String part,
    _Layout? layout,
    _Master? master,
    _Colors colors,
    _Placement placement,
    List<SlideShape> out,
    int depth,
  ) {
    if (e.name.namespaceUri != Ox.p || depth > _maxDepth || _count >= _maxShapes) return;
    switch (e.name.local) {
      case 'grpSp':
        final xfrm = e.ox(Ox.p, 'grpSpPr')?.ox(Ox.a, 'xfrm');
        var inner = placement;
        if (xfrm != null) {
          final (x, y, w, h) = _rect(xfrm, placement);
          final child = xfrm.ox(Ox.a, 'chOff'), childExtent = xfrm.ox(Ox.a, 'chExt');
          final cw = _emu(childExtent?.getAttribute('cx')), ch = _emu(childExtent?.getAttribute('cy'));
          final sx = cw > 0 ? w / cw : 1.0, sy = ch > 0 ? h / ch : 1.0;
          final turn = _turn(x, y, w, h, xfrm).then(placement.turn);
          inner = _Placement(
            sx,
            sy,
            x - _emu(child?.getAttribute('x')) * sx,
            y - _emu(child?.getAttribute('y')) * sy,
            turn,
          );
        }
        for (final child in e.unwrapped) {
          _shape(child, part, layout, master, colors, inner, out, depth + 1);
        }
      case 'sp' || 'cxnSp' || 'pic' || 'graphicFrame':
        _count++;
        final shape = _drawn(e, part, layout, master, colors, placement);
        if (shape != null) out.add(shape);
    }
  }

  (double, double, double, double) _rect(XmlElement xfrm, _Placement p) {
    final off = xfrm.ox(Ox.a, 'off'), ext = xfrm.ox(Ox.a, 'ext');
    return (
      _emu(off?.getAttribute('x')) * p.scaleX + p.dx,
      _emu(off?.getAttribute('y')) * p.scaleY + p.dy,
      _emu(ext?.getAttribute('cx')) * p.scaleX,
      _emu(ext?.getAttribute('cy')) * p.scaleY,
    );
  }

  static Affine _turn(double x, double y, double w, double h, XmlElement xfrm) {
    final degrees = (double.tryParse(xfrm.getAttribute('rot') ?? '') ?? 0) / 60000;
    if (degrees == 0) return Affine.identity;
    final r = degrees * math.pi / 180, cos = math.cos(r), sin = math.sin(r);
    final cx = x + w / 2, cy = y + h / 2;
    return Affine(cos, sin, -sin, cos, cx - cos * cx + sin * cy, cy - sin * cx - cos * cy);
  }

  SlideShape? _drawn(
    XmlElement e,
    String part,
    _Layout? layout,
    _Master? master,
    _Colors colors,
    _Placement placement,
  ) {
    final local = e.name.local;
    final ph = _placeholderOf(e);
    final layoutShape = ph == null || layout == null ? null : _match(layout.root, ph, byIndex: true);
    final masterPh = layoutShape == null ? ph : _placeholderOf(layoutShape);
    final masterShape = masterPh == null || master == null ? null : _match(master.root, masterPh, byIndex: false);
    final inherited = [masterShape, layoutShape];

    final properties = e.ox(Ox.p, 'spPr');
    XmlElement? xfrm = local == 'graphicFrame' ? e.ox(Ox.p, 'xfrm') : properties?.ox(Ox.a, 'xfrm');
    for (final s in inherited.reversed) {
      xfrm ??= s?.ox(Ox.p, 'spPr')?.ox(Ox.a, 'xfrm');
    }
    if (xfrm == null) return null;
    final (x, y, w, h) = _rect(xfrm, placement);
    final size = Size(w, h);
    final box = Affine(1, 0, 0, 1, x, y).then(_turn(x, y, w, h, xfrm)).then(placement.turn);
    final flipH = onOff(xfrm.getAttribute('flipH') ?? '0'), flipV = onOff(xfrm.getAttribute('flipV') ?? '0');

    final style = e.ox(Ox.p, 'style');
    final spProps = _Props();
    for (final s in inherited) {
      spProps.absorb(s?.ox(Ox.p, 'spPr'));
    }
    spProps.absorb(properties);

    var fractions = _geometry(spProps, size, local);
    if (flipH || flipV) {
      fractions = [for (final p in fractions) p.map((o) => Offset(flipH ? 1 - o.dx : o.dx, flipV ? 1 - o.dy : o.dy))];
    }
    final paths = [for (final p in fractions) p.map((o) => box.apply(Offset(o.dx * w, o.dy * h)))];

    Fill? fill;
    final ownFill = spProps.fillOf();
    if (ownFill != null) {
      fill = _fill(ownFill, colors, part);
    } else if (style?.ox(Ox.a, 'fillRef') case final ref?) {
      final idx = int.tryParse(ref.getAttribute('idx') ?? '') ?? 0;
      if (idx >= 1 && idx <= colors.theme.fills.length) {
        fill = _fill(colors.theme.fills[idx - 1], colors.withPlaceholder(colors.of(ref)), part);
      }
    }
    if (local == 'cxnSp' || local == 'graphicFrame') fill = null;

    final stroke = _stroke(spProps.children['ln'], style?.ox(Ox.a, 'lnRef'), colors, part);

    Picture? picture;
    if (local == 'pic') {
      final blip = e.ox(Ox.p, 'blipFill')?.ox(Ox.a, 'blip');
      final bytes = _package.image(part, blip?.oxAttr(Ox.r, 'embed'));
      final description = e.ox(Ox.p, 'nvPicPr')?.ox(Ox.p, 'cNvPr')?.getAttribute('descr')?.trim();
      picture = Picture(
        bytes: bytes,
        width: w,
        height: h,
        description: description == null || description.isEmpty ? null : description,
      );
    }

    var blocks = const <Block>[];
    var anchor = VerticalAlign.top;
    var padding = (left: 0.0, top: 0.0, right: 0.0, bottom: 0.0);
    var shrink = false;
    final body = e.ox(Ox.p, 'txBody');
    if (body != null) {
      final bodyProps = _Props();
      for (final s in inherited) {
        bodyProps.absorb(s?.ox(Ox.p, 'txBody')?.ox(Ox.a, 'bodyPr'));
      }
      bodyProps.absorb(body.ox(Ox.a, 'bodyPr'));
      final a = bodyProps.attributes;
      double inset(String key, double fallback) => a.containsKey(key) ? _emu(a[key]) : fallback;
      padding = (
        left: inset('lIns', 9.6),
        top: inset('tIns', 4.8),
        right: inset('rIns', 9.6),
        bottom: inset('bIns', 4.8),
      );
      anchor = switch (a['anchor']) {
        'ctr' => VerticalAlign.middle,
        'b' => VerticalAlign.bottom,
        _ => VerticalAlign.top,
      };
      final autofit = bodyProps.children['normAutofit'];
      shrink = autofit != null;
      final type = ph?.getAttribute('type');
      final textStyles = master?.root.ox(Ox.p, 'txStyles');
      final classStyle = ph == null
          ? null
          : switch (_kind(type)) {
              'title' => textStyles?.ox(Ox.p, 'titleStyle'),
              'body' => textStyles?.ox(Ox.p, 'bodyStyle'),
              _ => textStyles?.ox(Ox.p, 'otherStyle'),
            };
      final base = _Props();
      if (style?.ox(Ox.a, 'fontRef') case final ref?) {
        final color = colors.of(ref);
        if (color != null) base.children['solidFill'] = _solid(ref);
        if (ref.getAttribute('idx') == 'major') base.children['latin'] = _latin('+mj-lt');
      }
      blocks = _blocks(
        body,
        _Text(
          sources: [
            _defaultText,
            classStyle,
            for (final s in inherited) s?.ox(Ox.p, 'txBody')?.ox(Ox.a, 'lstStyle'),
          ],
          base: base,
          part: part,
          colors: colors,
          scale: _fraction(autofit?.getAttribute('fontScale'), 1),
          spacingCut: _fraction(autofit?.getAttribute('lnSpcReduction')),
        ),
      );
    } else if (local == 'graphicFrame') {
      final data = e.ox(Ox.a, 'graphic')?.ox(Ox.a, 'graphicData');
      final table = data?.ox(Ox.a, 'tbl');
      if (table != null) {
        blocks = [_table(table, part, colors)];
      } else if (data != null) {
        final uri = data.getAttribute('uri') ?? '';
        final label = uri.endsWith('/chart') ? 'Chart' : (uri.endsWith('/diagram') ? 'SmartArt graphic' : null);
        if (label != null) {
          blocks = [
            ParagraphBlock(
              [TextRun(label, const TextFormat(kind: FontKind.sans, size: 14, italic: true, color: 0xFF808080))],
              const ParagraphFormat(align: HorizontalAlign.center),
              const TextFormat(kind: FontKind.sans, size: 14),
            ),
          ];
          anchor = VerticalAlign.middle;
        }
      }
    }

    return SlideShape(
      box: box,
      size: size,
      paths: paths,
      fill: fill,
      stroke: stroke,
      shadow: _shadow(spProps.children['effectLst'], colors),
      text: _hasText(blocks) ? blocks : const [],
      anchor: anchor,
      padding: padding,
      picture: picture,
      shrink: shrink,
    );
  }

  static XmlElement _solid(XmlElement colorHolder) =>
      XmlElement.tag('a:solidFill', children: [for (final c in colorHolder.childElements) c.copy()]);

  static XmlElement _latin(String typeface) => XmlElement.tag('a:latin', attributes: [XmlAttribute(XmlName.qualified('typeface'), typeface)]);

  List<SubPath> _geometry(_Props props, Size size, String local) {
    final custom = props.children['custGeom'];
    if (custom != null) {
      final paths = customPaths(custom, Size(size.width * emuPerPixel, size.height * emuPerPixel));
      if (paths.isNotEmpty) return paths;
    }
    final preset = props.children['prstGeom'];
    final name = preset?.getAttribute('prst') ?? (local == 'cxnSp' ? 'line' : 'rect');
    return presetPaths(name, adjustments(preset), size) ??
        presetPaths('rect', const {}, size) ??
        const [SubPath([Offset.zero, Offset(1, 0), Offset(1, 1), Offset(0, 1)], closed: true)];
  }

  Fill? _fill(XmlElement fill, _Colors colors, String part) {
    switch (fill.name.local) {
      case 'solidFill':
        final c = colors.of(fill);
        return c == null ? null : SolidFill(c);
      case 'gradFill':
        final stops = [
          for (final gs in fill.ox(Ox.a, 'gsLst')?.oxAll(Ox.a, 'gs') ?? const <XmlElement>[])
            (_fraction(gs.getAttribute('pos')), colors.of(gs) ?? 0xFF000000),
        ]..sort((a, b) => a.$1.compareTo(b.$1));
        if (stops.isEmpty) return null;
        final path = fill.ox(Ox.a, 'path');
        final lin = fill.ox(Ox.a, 'lin');
        final angle = (double.tryParse(lin?.getAttribute('ang') ?? '') ?? 5400000) / 60000;
        final first = stops.first.$2, last = stops.last.$2;
        final symmetric = stops.length >= 3 && first == last;
        if (path != null) {
          final rect = path.ox(Ox.a, 'fillToRect');
          final l = _fraction(rect?.getAttribute('l')), t = _fraction(rect?.getAttribute('t'));
          final r = _fraction(rect?.getAttribute('r')), b = _fraction(rect?.getAttribute('b'));
          return GradientFill(
            style: path.getAttribute('path') == 'circle' ? GradientStyle.radial : GradientStyle.rectangular,
            start: last,
            end: first,
            center: Offset((l + 1 - r) / 2, (t + 1 - b) / 2),
          );
        }
        return GradientFill(
          style: symmetric ? GradientStyle.axial : GradientStyle.linear,
          start: symmetric ? stops[stops.length ~/ 2].$2 : first,
          end: last,
          angle: 90 - angle,
        );
      case 'blipFill':
        final bytes = _package.image(part, fill.ox(Ox.a, 'blip')?.oxAttr(Ox.r, 'embed'));
        if (bytes == null) return null;
        final tile = fill.ox(Ox.a, 'tile');
        if (tile == null) return ImageFill(bytes, stretch: true, repeat: false);
        final natural = naturalSize(bytes);
        final width = (natural?.width ?? 0) * _fraction(tile.getAttribute('sx'), 1);
        final height = (natural?.height ?? 0) * _fraction(tile.getAttribute('sy'), 1);
        final align = tile.getAttribute('algn') ?? 'tl';
        return ImageFill(
          bytes,
          natural: natural,
          width: width > 0 ? Extent.length(width) : null,
          height: height > 0 ? Extent.length(height) : null,
          anchor: Offset(
            switch (align) {
              'tl' || 'l' || 'bl' => 0,
              'tr' || 'r' || 'br' => 1,
              _ => 0.5,
            },
            switch (align) {
              'tl' || 't' || 'tr' => 0,
              'bl' || 'b' || 'br' => 1,
              _ => 0.5,
            },
          ),
          shift: Offset(
            width > 0 ? _emu(tile.getAttribute('tx')) / width : 0,
            height > 0 ? _emu(tile.getAttribute('ty')) / height : 0,
          ),
        );
      case 'pattFill':
        final c = colors.of(fill.ox(Ox.a, 'fgClr')) ?? colors.of(fill.ox(Ox.a, 'bgClr'));
        return c == null ? null : SolidFill(c);
    }
    return null;
  }

  Stroke? _stroke(XmlElement? own, XmlElement? ref, _Colors colors, String part) {
    final line = _Props();
    var refColors = colors;
    if (ref != null) {
      final idx = int.tryParse(ref.getAttribute('idx') ?? '') ?? 0;
      if (idx >= 1 && idx <= colors.theme.lines.length) {
        line.absorb(colors.theme.lines[idx - 1]);
        refColors = colors.withPlaceholder(colors.of(ref));
      }
    }
    final themeFill = line.fillOf();
    line.absorb(own);
    final fill = line.fillOf();
    if (fill == null || fill.name.local == 'noFill') return null;
    final color = identical(fill, themeFill) ? refColors.of(fill) : colors.of(fill);
    final gradient = fill.name.local == 'gradFill' ? fill.ox(Ox.a, 'gsLst')?.ox(Ox.a, 'gs') : null;
    final resolved = color ?? (gradient == null ? null : colors.of(gradient));
    if (resolved == null) return null;
    final width = line.attributes.containsKey('w') ? _emu(line.attributes['w']) : 0.75 * 4 / 3;
    final dash = line.children['prstDash']?.getAttribute('val');
    return Stroke(resolved, math.max(width, 0.5), dashed: dash != null && dash != 'solid');
  }

  Shadow? _shadow(XmlElement? effects, _Colors colors) {
    final outer = effects?.ox(Ox.a, 'outerShdw');
    if (outer == null) return null;
    final distance = _emu(outer.getAttribute('dist'));
    final direction = (double.tryParse(outer.getAttribute('dir') ?? '') ?? 0) / 60000 * math.pi / 180;
    return Shadow(
      Offset(distance * math.cos(direction), distance * math.sin(direction)),
      colors.of(outer) ?? 0x80000000,
      blur: _emu(outer.getAttribute('blurRad')),
    );
  }

  List<Block> _blocks(XmlElement body, _Text text) {
    final out = <Block>[];
    final shapeStyle = body.ox(Ox.a, 'lstStyle');
    final counters = <int, int>{};
    var first = true;
    for (final p in body.oxAll(Ox.a, 'p')) {
      final pPr = p.ox(Ox.a, 'pPr');
      final level = (int.tryParse(pPr?.getAttribute('lvl') ?? '') ?? 0).clamp(0, 8);
      final paragraph = _Props();
      final run = text.base.copy();
      for (final source in [...text.sources, shapeStyle]) {
        final lvl = source?.ox(Ox.a, 'lvl${level + 1}pPr');
        paragraph.absorb(lvl);
        run.absorb(lvl?.ox(Ox.a, 'defRPr'));
      }
      if (text.seed case final seed?) {
        run.attributes.addAll(seed.attributes);
        run.children.addAll(seed.children);
      }
      paragraph.absorb(pPr);
      final inlines = <Inline>[];
      TextFormat? firstFormat;
      for (final c in p.childElements) {
        final local = c.name.local;
        if (local != 'r' && local != 'br' && local != 'fld') continue;
        final props = run.copy()..absorb(c.ox(Ox.a, 'rPr'));
        final format = _format(props, text);
        firstFormat ??= format;
        if (local == 'br') {
          inlines.add(TextRun('\n', format));
          continue;
        }
        var content = c.ox(Ox.a, 't')?.innerText ?? '';
        if (local == 'fld' && c.getAttribute('type') == 'slidenum') content = '$_number';
        final link = _package.link(text.part, c.ox(Ox.a, 'rPr')?.ox(Ox.a, 'hlinkClick')?.oxAttr(Ox.r, 'id'));
        inlines.add(TextRun(content, format, link: link));
      }
      final endProps = run.copy()..absorb(p.ox(Ox.a, 'endParaRPr'));
      final base = firstFormat ?? _format(endProps, text);
      final sizePx = base.size * 4 / 3;
      final a = paragraph.attributes;
      double spacing(String kind) {
        final e = paragraph.children[kind];
        if (e?.ox(Ox.a, 'spcPts') case final pts?) return (double.tryParse(pts.getAttribute('val') ?? '') ?? 0) / 100 * 4 / 3;
        if (e?.ox(Ox.a, 'spcPct') case final pct?) return _fraction(pct.getAttribute('val')) * sizePx * _lineFactor;
        return 0;
      }

      double? lineHeight;
      final line = paragraph.children['lnSpc'];
      if (line?.ox(Ox.a, 'spcPct') case final pct?) {
        lineHeight = math.max(0.5, _fraction(pct.getAttribute('val'), 1) - text.spacingCut) * _lineFactor;
      } else if (line?.ox(Ox.a, 'spcPts') case final pts?) {
        lineHeight = (double.tryParse(pts.getAttribute('val') ?? '') ?? 0) / 100 * 4 / 3 / sizePx;
      }
      var format = ParagraphFormat(
        align: switch (a['algn']) {
          'ctr' => HorizontalAlign.center,
          'r' => HorizontalAlign.right,
          'just' || 'dist' || 'justLow' || 'thaiDist' => HorizontalAlign.justify,
          _ => HorizontalAlign.left,
        },
        marginLeft: _emu(a['marL']),
        indent: _emu(a['indent']),
        marginTop: first ? 0 : spacing('spcBef'),
        marginBottom: spacing('spcAft'),
        lineHeight: lineHeight,
        rtl: onOff(a['rtl'] ?? '0'),
      );
      first = false;
      counters.removeWhere((k, _) => k > level);
      final bullet = inlines.isEmpty ? null : paragraph.bullet();
      ListMarker? marker;
      if (bullet != null && bullet.name.local != 'buNone' && bullet.name.local != 'buBlip') {
        String label;
        if (bullet.name.local == 'buAutoNum') {
          final start = int.tryParse(bullet.getAttribute('startAt') ?? '') ?? 1;
          final n = counters[level] = (counters[level] ?? start - 1) + 1;
          label = _autoNumber(bullet.getAttribute('type') ?? 'arabicPeriod', n);
        } else {
          counters.remove(level);
          label = bullet.getAttribute('char') ?? '•';
          final font = paragraph.children['buFont']?.getAttribute('typeface')?.toLowerCase() ?? '';
          if (_symbolFonts.any(font.contains) && label.isNotEmpty && label.codeUnitAt(0) < 0x100) {
            label = symbol(String.fromCharCode(label.codeUnitAt(0) + 0xF000));
          } else {
            label = symbol(label);
          }
        }
        final sizeHolder = paragraph.children['buSzPct'];
        final points = paragraph.children['buSzPts'];
        final bulletSize = points != null
            ? (double.tryParse(points.getAttribute('val') ?? '') ?? 0) / 100
            : base.size * (sizeHolder == null ? 1 : _fraction(sizeHolder.getAttribute('val'), 1));
        final bulletColor = text.colors.of(paragraph.children['buClr']);
        final face = paragraph.children['buFont']?.getAttribute('typeface');
        final usable = face != null && !_symbolFonts.any(face.toLowerCase().contains);
        final markFormat = base.copyWith(
          size: bulletSize,
          color: bulletColor == null ? null : () => bulletColor,
          family: usable ? face : null,
          underline: false,
          strike: false,
        );
        final hanging = math.max(0.0, -format.indent);
        marker = ListMarker(
          label,
          markFormat,
          start: math.max(0, format.marginLeft - hanging),
          width: hanging,
        );
        format = format.copyWith(indent: 0);
      } else {
        counters.remove(level);
      }
      out.add(ParagraphBlock(inlines, format, base, marker: marker));
    }
    return out;
  }

  static String _autoNumber(String type, int n) {
    final m = RegExp(r'^(arabic|romanUc|romanLc|alphaUc|alphaLc)(Period|ParenR|ParenBoth|Plain|Minus)?')
        .firstMatch(type);
    final scheme = m?[1] ?? 'arabic';
    final text = formatNumber(n, switch (scheme) {
      'romanUc' => 'I',
      'romanLc' => 'i',
      'alphaUc' => 'A',
      'alphaLc' => 'a',
      _ => '1',
    });
    return switch (m?[2]) {
      'ParenR' => '$text)',
      'ParenBoth' => '($text)',
      'Plain' => text,
      'Minus' => '- $text -',
      _ => '$text.',
    };
  }

  TextFormat _format(_Props props, _Text text) {
    final a = props.attributes;
    final colors = text.colors;
    final typeface = props.children['latin']?.getAttribute('typeface');
    final family = switch (typeface) {
      null || '+mn-lt' => colors.theme.minor,
      '+mj-lt' => colors.theme.major,
      _ => typeface,
    };
    final fill = props.fillOf();
    int? color;
    if (fill?.name.local == 'solidFill') {
      color = colors.of(fill);
    } else if (fill?.name.local == 'gradFill') {
      color = colors.of(fill!.ox(Ox.a, 'gsLst')?.ox(Ox.a, 'gs'));
    }
    color ??= colors.text;
    final baseline = double.tryParse(a['baseline'] ?? '') ?? 0;
    final highlight = colors.of(props.children['highlight']);
    return TextFormat(
      family: family,
      kind: guessKind(family, null, null),
      size: (double.tryParse(a['sz'] ?? '') ?? 1800) / 100 * text.scale,
      bold: onOff(a['b'] ?? '0'),
      italic: onOff(a['i'] ?? '0'),
      underline: a['u'] != null && a['u'] != 'none',
      strike: a['strike'] != null && a['strike'] != 'noStrike',
      color: color,
      background: highlight,
      shift: baseline > 0 ? Shift.superscript : (baseline < 0 ? Shift.subscript : Shift.none),
      uppercase: a['cap'] == 'all',
    );
  }

  TableBlock _table(XmlElement table, String part, _Colors colors) {
    final properties = table.ox(Ox.a, 'tblPr');
    final styleId = properties?.ox(Ox.a, 'tableStyleId')?.innerText.trim();
    var style = styleId == null ? null : _tableStyles[styleId];
    if (style == null && styleId == _mediumStyle2Id) style = XmlDocument.parse(_mediumStyle2).rootElement;
    bool flag(String name) => onOff(properties?.getAttribute(name) ?? '0');
    final columns = [
      for (final c in table.ox(Ox.a, 'tblGrid')?.oxAll(Ox.a, 'gridCol') ?? const <XmlElement>[]) _emu(c.getAttribute('w')),
    ];
    final rows = table.oxAll(Ox.a, 'tr').toList();
    final out = <TableRowData>[];
    for (final (r, row) in rows.indexed) {
      final cells = <TableCellData>[];
      final tcs = row.oxAll(Ox.a, 'tc').toList();
      for (final (c, tc) in tcs.indexed) {
        if (onOff(tc.getAttribute('hMerge') ?? '0')) continue;
        final parts = <String>[
          'wholeTbl',
          if (flag('bandRow') && (r - (flag('firstRow') ? 1 : 0)).isEven && !(flag('firstRow') && r == 0)) 'band1H',
          if (flag('bandCol') && (c - (flag('firstCol') ? 1 : 0)).isEven) 'band1V',
          if (flag('firstCol') && c == 0) 'firstCol',
          if (flag('lastCol') && c == tcs.length - 1) 'lastCol',
          if (flag('lastRow') && r == rows.length - 1) 'lastRow',
          if (flag('firstRow') && r == 0) 'firstRow',
        ];
        int? background;
        var border = false;
        final seed = _Props();
        for (final name in parts) {
          final s = style?.ox(Ox.a, name);
          if (s == null) continue;
          final fill = s.ox(Ox.a, 'tcStyle')?.ox(Ox.a, 'fill')?.childElements.firstOrNull;
          if (fill?.name.local == 'solidFill') background = colors.of(fill);
          if (fill?.name.local == 'noFill') background = null;
          for (final ln in s.ox(Ox.a, 'tcStyle')?.ox(Ox.a, 'tcBdr')?.descendantsOx(Ox.a, 'ln') ?? const <XmlElement>[]) {
            final color = colors.of(ln.ox(Ox.a, 'solidFill'));
            if (color != null && _hsl(color & 0xFFFFFF).$3 < 0.85) border = true;
          }
          final txt = s.ox(Ox.a, 'tcTxStyle');
          if (txt != null) {
            if (txt.getAttribute('b') == 'on') seed.attributes['b'] = '1';
            if (txt.getAttribute('b') == 'off') seed.attributes['b'] = '0';
            if (txt.getAttribute('i') == 'on') seed.attributes['i'] = '1';
            if (txt.childElements.any((e) => _colorKinds.contains(e.name.local))) {
              seed.children
                ..removeWhere((k, _) => _fillKinds.contains(k))
                ..['solidFill'] = _solid(txt);
            }
          }
        }
        final tcPr = tc.ox(Ox.a, 'tcPr');
        final ownFill = tcPr?.childElements.where((e) => _fillKinds.contains(e.name.local)).firstOrNull;
        if (ownFill != null) background = ownFill.name.local == 'solidFill' ? colors.of(ownFill) : null;
        for (final side in ['lnL', 'lnR', 'lnT', 'lnB']) {
          final ln = tcPr?.ox(Ox.a, side);
          final color = colors.of(ln?.ox(Ox.a, 'solidFill'));
          if (color != null && _emu(ln?.getAttribute('w')) > 0) border = true;
        }
        final body = tc.ox(Ox.a, 'txBody');
        final blocks = body == null
            ? const <Block>[]
            : _blocks(body, _Text(sources: [_defaultText], base: _Props(), part: part, colors: colors, seed: seed));
        cells.add(
          TableCellData(
            blocks,
            span: int.tryParse(tc.getAttribute('gridSpan') ?? '') ?? 1,
            covered: onOff(tc.getAttribute('vMerge') ?? '0'),
            background: background,
            border: border,
            padding: tcPr?.getAttribute('marL') == null ? 9.6 : _emu(tcPr?.getAttribute('marL')),
            verticalPadding: tcPr?.getAttribute('marT') == null ? 4.8 : _emu(tcPr?.getAttribute('marT')),
          ),
        );
      }
      out.add(TableRowData(cells, height: _emu(row.getAttribute('h'))));
    }
    return TableBlock(columns, out, headerRows: flag('firstRow') ? 1 : 0);
  }

  static bool _hasText(List<Block> blocks) =>
      blocks.any((b) => b is! ParagraphBlock || !b.isEmpty || b.marker != null);
}

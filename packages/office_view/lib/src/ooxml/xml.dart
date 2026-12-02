// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:xml/xml.dart';

abstract final class Ox {
  static const w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
  static const r = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const a = 'http://schemas.openxmlformats.org/drawingml/2006/main';
  static const wp = 'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing';
  static const pic = 'http://schemas.openxmlformats.org/drawingml/2006/picture';
  static const s = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  static const p = 'http://schemas.openxmlformats.org/presentationml/2006/main';
  static const mc = 'http://schemas.openxmlformats.org/markup-compatibility/2006';
  static const v = 'urn:schemas-microsoft-com:vml';
  static const m = 'http://schemas.openxmlformats.org/officeDocument/2006/math';
}

const emuPerPixel = 9525.0;
const twipsPerPixel = 15.0;

extension OxElement on XmlElement {
  bool isOx(String ns, String local) => name.namespaceUri == ns && name.local == local;

  XmlElement? ox(String ns, String local) {
    for (final e in childElements) {
      if (e.isOx(ns, local)) return e;
    }
    return null;
  }

  Iterable<XmlElement> oxAll(String ns, String local) => childElements.where((e) => e.isOx(ns, local));

  XmlElement? path(String ns, List<String> locals) {
    XmlElement? at = this;
    for (final local in locals) {
      at = at?.ox(ns, local);
    }
    return at;
  }

  String? oxAttr(String ns, String local) => getAttribute(local, namespaceUri: ns);

  String? get wVal => oxAttr(Ox.w, 'val');

  Iterable<XmlElement> descendantsOx(String ns, String local) =>
      descendantElements.where((e) => e.isOx(ns, local));

  Iterable<XmlElement> get unwrapped sync* {
    for (final e in childElements) {
      if (e.isOx(Ox.mc, 'AlternateContent')) {
        final choice = e.ox(Ox.mc, 'Choice') ?? e.ox(Ox.mc, 'Fallback');
        if (choice != null) yield* choice.unwrapped;
      } else {
        yield e;
      }
    }
  }
}

int? hexColor(String? value) {
  if (value == null || value.length != 6) return null;
  final rgb = int.tryParse(value, radix: 16);
  return rgb == null ? null : 0xFF000000 | rgb;
}

bool onOff(String? value) => value == null || !(value == '0' || value == 'false' || value == 'off');

const _symbols = {
  0xB7: '•', 0xA7: '▪', 0x6E: '■', 0x71: '❑', 0x75: '◆', 0x76: '❖', 0xD8: '➢', 0xFC: '✓',
  0xA8: '◦', 0x6F: '○', 0x9F: '•', 0xE0: '→', 0xE8: '➔', 0x3E: '›',
};

String symbol(String text) => String.fromCharCodes([
  for (final c in text.runes) c >= 0xF000 && c <= 0xF0FF ? (_symbols[c - 0xF000] ?? '•').runes.first : c,
]);

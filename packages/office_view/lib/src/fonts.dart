// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'text/model.dart';

const _package = 'office_view';
const pointToPixel = 4 / 3;
const ink = Color(0xFF000000);
const _mono = ['Menlo', 'Courier New', 'Courier', 'monospace'];

typedef FontChoice = ({String family, String? package, List<String>? fallback});

FontChoice fontFor(String? family, FontKind kind) {
  final name = family?.toLowerCase() ?? '';
  if (name.startsWith('calibri') || name.startsWith('carlito')) {
    return (family: 'Carlito', package: _package, fallback: null);
  }
  if (name.startsWith('cambria') || name.startsWith('caladea')) {
    return (family: 'Caladea', package: _package, fallback: null);
  }
  return switch (kind) {
    FontKind.sans => (family: 'Carlito', package: _package, fallback: null),
    FontKind.serif => (family: 'Caladea', package: _package, fallback: null),
    FontKind.mono => (family: 'monospace', package: null, fallback: _mono),
  };
}

void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final font in ['Carlito', 'Caladea']) {
      final text = await rootBundle.loadString('packages/$_package/fonts/$font-OFL.txt');
      yield LicenseEntryWithLineBreaks([font], text);
    }
  });
}

TextStyle textStyleFor(TextFormat f, {double? height}) {
  final font = fontFor(f.family, f.kind);
  final color = f.color == null ? ink : Color(f.color!);
  return TextStyle(
    fontFamily: font.family,
    package: font.package,
    fontFamilyFallback: font.fallback,
    fontSize: f.size * pointToPixel * (f.shift == Shift.none ? 1 : 0.7),
    fontWeight: f.bold ? FontWeight.w700 : FontWeight.w400,
    fontStyle: f.italic ? FontStyle.italic : FontStyle.normal,
    color: color,
    backgroundColor: f.background == null ? null : Color(f.background!),
    decoration: TextDecoration.combine([
      if (f.underline) TextDecoration.underline,
      if (f.strike) TextDecoration.lineThrough,
    ]),
    decorationColor: color,
    height: height,
  );
}

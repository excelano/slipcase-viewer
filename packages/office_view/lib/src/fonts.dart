// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'text/model.dart';

const _package = 'office_view';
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

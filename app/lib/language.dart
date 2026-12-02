// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

import 'package:flutter/widgets.dart';

import 'l10n/app_localizations.dart';

final environmentLanguage = languageOverride(Platform.environment);

/// The language `POTEXT_LANG` in [environment] names, which takes the
/// platform's place as every app in the fleet does, or null when it names
/// none the viewer has.
Locale? languageOverride(Map<String, String> environment) {
  final code = (environment['POTEXT_LANG'] ?? '').split(RegExp('[-_.]')).first;
  return AppLocalizations.supportedLocales.where((l) => l.languageCode == code).firstOrNull;
}

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get appTitle => 'Slipcase Viewer';

  @override
  String get homeHeading => 'Einen Slipcase-Container öffnen';

  @override
  String get homeBody =>
      'Öffnen Sie eine .slpc-Datei aus Ihrer Mail- oder Dateien-App oder wählen Sie hier eine aus. Der Viewer zeigt das Dokument und sein Flyleaf und verändert nichts.';

  @override
  String get chooseFile => 'Datei auswählen';

  @override
  String get openIn => 'Öffnen in …';

  @override
  String get showMetadata => 'Metadaten anzeigen';

  @override
  String get hideMetadata => 'Metadaten ausblenden';

  @override
  String get flyleaf => 'Flyleaf';

  @override
  String get contentNotShownHere =>
      'Diese Datei kann hier noch nicht angezeigt werden. Öffnen Sie sie zum Lesen in einer anderen App.';

  @override
  String versionWarning(String version) {
    return 'Dieser Container gibt Slipcase $version an, das dieser Viewer nicht kennt. Er wird so gut wie möglich angezeigt.';
  }

  @override
  String get contentUnavailable =>
      'Die Inhaltsdatei kann nicht angezeigt werden.';

  @override
  String get notAContainer => 'Dies ist kein Slipcase-Container';

  @override
  String get inaccessible => 'Die Datei konnte nicht geöffnet werden';

  @override
  String get unreadable => 'Dieser Container kann nicht gelesen werden';

  @override
  String get overLimit => 'Diese Datei ist zu groß für eine sichere Prüfung';

  @override
  String get flyleafSource => 'Das Flyleaf, wie es geschrieben ist';

  @override
  String get otherMembers => 'Weitere Mitglieder';

  @override
  String get otherMembersNote =>
      'Diese Dateien liegen ohne festgelegte Bedeutung im Container. Der Viewer listet sie auf und öffnet sie nicht.';

  @override
  String get search => 'Schlüssel und Werte durchsuchen';

  @override
  String get tree => 'Baum';

  @override
  String get source => 'Quelltext';

  @override
  String get copyValue => 'Wert kopieren';

  @override
  String get copyPath => 'Schlüsselpfad kopieren';

  @override
  String get copyFlyleaf => 'Flyleaf kopieren';

  @override
  String get copied => 'Kopiert';

  @override
  String profileVersion(String version) {
    return 'Version $version';
  }

  @override
  String get noMatches => 'Keine Treffer.';

  @override
  String get onlyRequiredKeys =>
      'Das Flyleaf enthält nur die beiden Schlüssel, die jeder Container trägt.';

  @override
  String handoffFailed(String reason) {
    return 'Die Datei konnte nicht an eine andere App übergeben werden: $reason';
  }

  @override
  String bytes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString Bytes',
      one: '1 Byte',
    );
    return '$_temp0';
  }

  @override
  String get typeTable => 'Tabelle';

  @override
  String get typeArray => 'Array';

  @override
  String get typeString => 'Zeichenkette';

  @override
  String get typeInteger => 'Ganzzahl';

  @override
  String get typeFloat => 'Gleitkommazahl';

  @override
  String get typeBoolean => 'Wahrheitswert';

  @override
  String get typeDateTime => 'Datum und Uhrzeit';

  @override
  String get typeDate => 'Datum';

  @override
  String get typeTime => 'Uhrzeit';
}

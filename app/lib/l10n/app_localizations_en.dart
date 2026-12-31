// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Slipcase Viewer';

  @override
  String get homeHeading => 'Open a Slipcase container or OpenDocument file';

  @override
  String get homeBody =>
      'Open a .slpc, .odt, .ods, .odp or .toml file from your mail or files app, or choose one here. The viewer shows the document and its metadata, and changes nothing.';

  @override
  String get chooseFile => 'Choose a file';

  @override
  String get openIn => 'Open in…';

  @override
  String get showMetadata => 'Show metadata';

  @override
  String get hideMetadata => 'Hide metadata';

  @override
  String get flyleaf => 'Flyleaf';

  @override
  String get contentNotShownHere =>
      'This file can\'t be shown here yet. Open it in another app to read it.';

  @override
  String versionWarning(String version) {
    return 'This container declares Slipcase $version, which this viewer doesn\'t know. It is shown as well as it can be.';
  }

  @override
  String get contentUnavailable => 'The content file can\'t be shown.';

  @override
  String get notAContainer =>
      'This isn\'t a Slipcase container, an OpenDocument file or a TOML file';

  @override
  String get inaccessible => 'The file couldn\'t be opened';

  @override
  String get unreadable => 'This container can\'t be read';

  @override
  String get overLimit => 'This file is too large to check safely';

  @override
  String get flyleafSource => 'The flyleaf as written';

  @override
  String get otherMembers => 'Other members';

  @override
  String get otherMembersNote =>
      'These files travel in the container with no defined meaning. The viewer lists them and doesn\'t open them.';

  @override
  String get search => 'Search keys and values';

  @override
  String get tree => 'Tree';

  @override
  String get source => 'Source';

  @override
  String get copyValue => 'Copy value';

  @override
  String get copyPath => 'Copy key path';

  @override
  String get copyFlyleaf => 'Copy flyleaf';

  @override
  String get copySource => 'Copy source';

  @override
  String get emptyToml => 'This file holds no keys.';

  @override
  String get malformedToml => 'This isn\'t valid TOML';

  @override
  String get tomlSource => 'The file as written';

  @override
  String get copied => 'Copied';

  @override
  String profileVersion(String version) {
    return 'version $version';
  }

  @override
  String get noMatches => 'Nothing matches.';

  @override
  String get onlyRequiredKeys =>
      'The flyleaf holds only the two keys every container carries.';

  @override
  String handoffFailed(String reason) {
    return 'The file couldn\'t be handed to another app: $reason';
  }

  @override
  String bytes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString bytes',
      one: '1 byte',
    );
    return '$_temp0';
  }

  @override
  String get typeTable => 'table';

  @override
  String get typeArray => 'array';

  @override
  String get typeString => 'string';

  @override
  String get typeInteger => 'integer';

  @override
  String get typeFloat => 'float';

  @override
  String get typeBoolean => 'boolean';

  @override
  String get typeDateTime => 'date-time';

  @override
  String get typeDate => 'date';

  @override
  String get typeTime => 'time';

  @override
  String get unreadableDocument => 'This document can\'t be read';

  @override
  String get readingView => 'Reading view';

  @override
  String get passwordProtected =>
      'Password-protected documents aren\'t supported yet';

  @override
  String get renderFailed => 'Couldn\'t render this document';

  @override
  String get noOdfMetadata => 'This document carries no metadata.';

  @override
  String metaUnreadable(String reason) {
    return 'The document\'s metadata couldn\'t be read: $reason';
  }

  @override
  String get customProperties => 'Custom properties';

  @override
  String get copyMetaXml => 'Copy meta.xml';

  @override
  String get odfText => 'OpenDocument text';

  @override
  String get odfSpreadsheet => 'OpenDocument spreadsheet';

  @override
  String get odfPresentation => 'OpenDocument presentation';

  @override
  String get notes => 'Notes';

  @override
  String get typeDuration => 'duration';

  @override
  String get emptySheet => 'This sheet is empty';

  @override
  String sheetTruncated(int rows) {
    final intl.NumberFormat rowsNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String rowsString = rowsNumberFormat.format(rows);

    return 'Only the first $rowsString rows are shown';
  }

  @override
  String get noSlides => 'This presentation has no slides';

  @override
  String slideOf(int number, int count) {
    return 'Slide $number of $count';
  }

  @override
  String get hiddenSlide => 'hidden in the slide show';

  @override
  String get previousSlide => 'Previous slide';

  @override
  String get nextSlide => 'Next slide';

  @override
  String get speakerNotes => 'Speaker notes';

  @override
  String get textTruncated => 'Only the beginning of this file is shown';

  @override
  String get play => 'Play';

  @override
  String get pause => 'Pause';
}

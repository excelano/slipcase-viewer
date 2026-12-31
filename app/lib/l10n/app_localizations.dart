import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Slipcase Viewer'**
  String get appTitle;

  /// No description provided for @homeHeading.
  ///
  /// In en, this message translates to:
  /// **'Open a Slipcase container or OpenDocument file'**
  String get homeHeading;

  /// No description provided for @homeBody.
  ///
  /// In en, this message translates to:
  /// **'Open a .slpc, .odt, .ods, .odp or .toml file from your mail or files app, or choose one here. The viewer shows the document and its metadata, and changes nothing.'**
  String get homeBody;

  /// No description provided for @chooseFile.
  ///
  /// In en, this message translates to:
  /// **'Choose a file'**
  String get chooseFile;

  /// No description provided for @openIn.
  ///
  /// In en, this message translates to:
  /// **'Open in…'**
  String get openIn;

  /// No description provided for @showMetadata.
  ///
  /// In en, this message translates to:
  /// **'Show metadata'**
  String get showMetadata;

  /// No description provided for @hideMetadata.
  ///
  /// In en, this message translates to:
  /// **'Hide metadata'**
  String get hideMetadata;

  /// No description provided for @flyleaf.
  ///
  /// In en, this message translates to:
  /// **'Flyleaf'**
  String get flyleaf;

  /// No description provided for @contentNotShownHere.
  ///
  /// In en, this message translates to:
  /// **'This file can\'t be shown here yet. Open it in another app to read it.'**
  String get contentNotShownHere;

  /// No description provided for @versionWarning.
  ///
  /// In en, this message translates to:
  /// **'This container declares Slipcase {version}, which this viewer doesn\'t know. It is shown as well as it can be.'**
  String versionWarning(String version);

  /// No description provided for @contentUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The content file can\'t be shown.'**
  String get contentUnavailable;

  /// No description provided for @notAContainer.
  ///
  /// In en, this message translates to:
  /// **'This isn\'t a Slipcase container, an OpenDocument file or a TOML file'**
  String get notAContainer;

  /// No description provided for @inaccessible.
  ///
  /// In en, this message translates to:
  /// **'The file couldn\'t be opened'**
  String get inaccessible;

  /// No description provided for @unreadable.
  ///
  /// In en, this message translates to:
  /// **'This container can\'t be read'**
  String get unreadable;

  /// No description provided for @overLimit.
  ///
  /// In en, this message translates to:
  /// **'This file is too large to check safely'**
  String get overLimit;

  /// No description provided for @flyleafSource.
  ///
  /// In en, this message translates to:
  /// **'The flyleaf as written'**
  String get flyleafSource;

  /// No description provided for @otherMembers.
  ///
  /// In en, this message translates to:
  /// **'Other members'**
  String get otherMembers;

  /// No description provided for @otherMembersNote.
  ///
  /// In en, this message translates to:
  /// **'These files travel in the container with no defined meaning. The viewer lists them and doesn\'t open them.'**
  String get otherMembersNote;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search keys and values'**
  String get search;

  /// No description provided for @tree.
  ///
  /// In en, this message translates to:
  /// **'Tree'**
  String get tree;

  /// No description provided for @source.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get source;

  /// No description provided for @copyValue.
  ///
  /// In en, this message translates to:
  /// **'Copy value'**
  String get copyValue;

  /// No description provided for @copyPath.
  ///
  /// In en, this message translates to:
  /// **'Copy key path'**
  String get copyPath;

  /// No description provided for @copyFlyleaf.
  ///
  /// In en, this message translates to:
  /// **'Copy flyleaf'**
  String get copyFlyleaf;

  /// No description provided for @copySource.
  ///
  /// In en, this message translates to:
  /// **'Copy source'**
  String get copySource;

  /// No description provided for @emptyToml.
  ///
  /// In en, this message translates to:
  /// **'This file holds no keys.'**
  String get emptyToml;

  /// No description provided for @malformedToml.
  ///
  /// In en, this message translates to:
  /// **'This isn\'t valid TOML'**
  String get malformedToml;

  /// No description provided for @tomlSource.
  ///
  /// In en, this message translates to:
  /// **'The file as written'**
  String get tomlSource;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @profileVersion.
  ///
  /// In en, this message translates to:
  /// **'version {version}'**
  String profileVersion(String version);

  /// No description provided for @noMatches.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches.'**
  String get noMatches;

  /// No description provided for @onlyRequiredKeys.
  ///
  /// In en, this message translates to:
  /// **'The flyleaf holds only the two keys every container carries.'**
  String get onlyRequiredKeys;

  /// No description provided for @handoffFailed.
  ///
  /// In en, this message translates to:
  /// **'The file couldn\'t be handed to another app: {reason}'**
  String handoffFailed(String reason);

  /// No description provided for @bytes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 byte} other{{count} bytes}}'**
  String bytes(int count);

  /// No description provided for @typeTable.
  ///
  /// In en, this message translates to:
  /// **'table'**
  String get typeTable;

  /// No description provided for @typeArray.
  ///
  /// In en, this message translates to:
  /// **'array'**
  String get typeArray;

  /// No description provided for @typeString.
  ///
  /// In en, this message translates to:
  /// **'string'**
  String get typeString;

  /// No description provided for @typeInteger.
  ///
  /// In en, this message translates to:
  /// **'integer'**
  String get typeInteger;

  /// No description provided for @typeFloat.
  ///
  /// In en, this message translates to:
  /// **'float'**
  String get typeFloat;

  /// No description provided for @typeBoolean.
  ///
  /// In en, this message translates to:
  /// **'boolean'**
  String get typeBoolean;

  /// No description provided for @typeDateTime.
  ///
  /// In en, this message translates to:
  /// **'date-time'**
  String get typeDateTime;

  /// No description provided for @typeDate.
  ///
  /// In en, this message translates to:
  /// **'date'**
  String get typeDate;

  /// No description provided for @typeTime.
  ///
  /// In en, this message translates to:
  /// **'time'**
  String get typeTime;

  /// No description provided for @unreadableDocument.
  ///
  /// In en, this message translates to:
  /// **'This document can\'t be read'**
  String get unreadableDocument;

  /// No description provided for @readingView.
  ///
  /// In en, this message translates to:
  /// **'Reading view'**
  String get readingView;

  /// No description provided for @passwordProtected.
  ///
  /// In en, this message translates to:
  /// **'Password-protected documents aren\'t supported yet'**
  String get passwordProtected;

  /// No description provided for @renderFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t render this document'**
  String get renderFailed;

  /// No description provided for @noOdfMetadata.
  ///
  /// In en, this message translates to:
  /// **'This document carries no metadata.'**
  String get noOdfMetadata;

  /// No description provided for @metaUnreadable.
  ///
  /// In en, this message translates to:
  /// **'The document\'s metadata couldn\'t be read: {reason}'**
  String metaUnreadable(String reason);

  /// No description provided for @customProperties.
  ///
  /// In en, this message translates to:
  /// **'Custom properties'**
  String get customProperties;

  /// No description provided for @copyMetaXml.
  ///
  /// In en, this message translates to:
  /// **'Copy meta.xml'**
  String get copyMetaXml;

  /// No description provided for @odfText.
  ///
  /// In en, this message translates to:
  /// **'OpenDocument text'**
  String get odfText;

  /// No description provided for @odfSpreadsheet.
  ///
  /// In en, this message translates to:
  /// **'OpenDocument spreadsheet'**
  String get odfSpreadsheet;

  /// No description provided for @odfPresentation.
  ///
  /// In en, this message translates to:
  /// **'OpenDocument presentation'**
  String get odfPresentation;

  /// No description provided for @notes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notes;

  /// No description provided for @typeDuration.
  ///
  /// In en, this message translates to:
  /// **'duration'**
  String get typeDuration;

  /// No description provided for @emptySheet.
  ///
  /// In en, this message translates to:
  /// **'This sheet is empty'**
  String get emptySheet;

  /// No description provided for @sheetTruncated.
  ///
  /// In en, this message translates to:
  /// **'Only the first {rows} rows are shown'**
  String sheetTruncated(int rows);

  /// No description provided for @noSlides.
  ///
  /// In en, this message translates to:
  /// **'This presentation has no slides'**
  String get noSlides;

  /// No description provided for @slideOf.
  ///
  /// In en, this message translates to:
  /// **'Slide {number} of {count}'**
  String slideOf(int number, int count);

  /// No description provided for @hiddenSlide.
  ///
  /// In en, this message translates to:
  /// **'hidden in the slide show'**
  String get hiddenSlide;

  /// No description provided for @previousSlide.
  ///
  /// In en, this message translates to:
  /// **'Previous slide'**
  String get previousSlide;

  /// No description provided for @nextSlide.
  ///
  /// In en, this message translates to:
  /// **'Next slide'**
  String get nextSlide;

  /// No description provided for @speakerNotes.
  ///
  /// In en, this message translates to:
  /// **'Speaker notes'**
  String get speakerNotes;

  /// No description provided for @textTruncated.
  ///
  /// In en, this message translates to:
  /// **'Only the beginning of this file is shown'**
  String get textTruncated;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

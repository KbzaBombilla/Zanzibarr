import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_fa.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_hi.dart';
import 'app_localizations_it.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_ko.dart';
import 'app_localizations_pt.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_tr.dart';
import 'app_localizations_zh.dart';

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
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('de'),
    Locale('en'),
    Locale('es'),
    Locale('fa'),
    Locale('fr'),
    Locale('hi'),
    Locale('it'),
    Locale('ja'),
    Locale('ko'),
    Locale('pt'),
    Locale('ru'),
    Locale('tr'),
    Locale('zh'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Zanzibarr'**
  String get appTitle;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @appSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Application'**
  String get appSectionTitle;

  /// No description provided for @appSectionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Language and appearance preferences are stored on this device.'**
  String get appSectionSubtitle;

  /// No description provided for @playbackSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get playbackSectionTitle;

  /// No description provided for @playbackSectionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'App-wide defaults for new titles. A title\'s own settings take priority. On TV, text fields open the keyboard only with OK.'**
  String get playbackSectionSubtitle;

  /// No description provided for @playbackLowMemoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Low memory mode'**
  String get playbackLowMemoryTitle;

  /// No description provided for @playbackLowMemorySubtitle.
  ///
  /// In en, this message translates to:
  /// **'For 2 GB devices: caps streaming at 2 connections, shrinks segment caches and buffers, and disables thumbnails.'**
  String get playbackLowMemorySubtitle;

  /// No description provided for @languageLabel.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageLabel;

  /// No description provided for @themeLabel.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get themeLabel;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @advancedSettings.
  ///
  /// In en, this message translates to:
  /// **'Advanced settings'**
  String get advancedSettings;

  /// No description provided for @openInNewTab.
  ///
  /// In en, this message translates to:
  /// **'Open in new tab'**
  String get openInNewTab;

  /// No description provided for @closeTabTooltip.
  ///
  /// In en, this message translates to:
  /// **'Close tab'**
  String get closeTabTooltip;

  /// No description provided for @openInBrowser.
  ///
  /// In en, this message translates to:
  /// **'Open in browser'**
  String get openInBrowser;

  /// No description provided for @browserOpened.
  ///
  /// In en, this message translates to:
  /// **'Opened in browser. Local playback is paused; codec support depends on the browser.'**
  String get browserOpened;

  /// No description provided for @browserOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the browser: {error}'**
  String browserOpenFailed(String error);

  /// No description provided for @openExternalPlayer.
  ///
  /// In en, this message translates to:
  /// **'Open in external player'**
  String get openExternalPlayer;

  /// No description provided for @externalPlayerOpened.
  ///
  /// In en, this message translates to:
  /// **'Opened in external player. Local playback is paused.'**
  String get externalPlayerOpened;

  /// No description provided for @externalPlayerOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open external player: {error}'**
  String externalPlayerOpenFailed(String error);

  /// No description provided for @sharpeningLabel.
  ///
  /// In en, this message translates to:
  /// **'Sharpening'**
  String get sharpeningLabel;

  /// No description provided for @frameInterpolationLabel.
  ///
  /// In en, this message translates to:
  /// **'Frame interpolation'**
  String get frameInterpolationLabel;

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

  /// No description provided for @selectNzbAndPlay.
  ///
  /// In en, this message translates to:
  /// **'Select NZB and play'**
  String get selectNzbAndPlay;

  /// No description provided for @selectNzbHint.
  ///
  /// In en, this message translates to:
  /// **'Open a .nzb from the file system'**
  String get selectNzbHint;

  /// No description provided for @searchIndexerCard.
  ///
  /// In en, this message translates to:
  /// **'Search the indexer'**
  String get searchIndexerCard;

  /// No description provided for @searchIndexerCardHint.
  ///
  /// In en, this message translates to:
  /// **'Find releases on a Newznab indexer'**
  String get searchIndexerCardHint;

  /// No description provided for @searchTitle.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchTitle;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Release name…'**
  String get searchHint;

  /// No description provided for @searchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchTooltip;

  /// No description provided for @searchClearTooltip.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get searchClearTooltip;

  /// No description provided for @searchNoResults.
  ///
  /// In en, this message translates to:
  /// **'No results found'**
  String get searchNoResults;

  /// No description provided for @searchEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Type a release name to search your indexer.'**
  String get searchEmptyHint;

  /// No description provided for @searchResultsTotal.
  ///
  /// In en, this message translates to:
  /// **'{count} results'**
  String searchResultsTotal(int count);

  /// No description provided for @searchDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not download the NZB: {error}'**
  String searchDownloadFailed(String error);

  /// No description provided for @indexerMissingHint.
  ///
  /// In en, this message translates to:
  /// **'Set up the indexer URL and API key in settings first.'**
  String get indexerMissingHint;

  /// No description provided for @goToIndexerSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get goToIndexerSettings;

  /// No description provided for @engineStarting.
  ///
  /// In en, this message translates to:
  /// **'Preparing the local playback engine…'**
  String get engineStarting;

  /// No description provided for @engineStartFailed.
  ///
  /// In en, this message translates to:
  /// **'The local playback engine could not be started'**
  String get engineStartFailed;

  /// No description provided for @engineStartFailedHint.
  ///
  /// In en, this message translates to:
  /// **'Check the engine files and the app installation, then try again.'**
  String get engineStartFailedHint;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retry;

  /// No description provided for @errorOpenNzb.
  ///
  /// In en, this message translates to:
  /// **'Could not open the NZB file: {error}'**
  String errorOpenNzb(String error);

  /// No description provided for @providerSettingsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Provider settings'**
  String get providerSettingsTooltip;

  /// No description provided for @backTooltip.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get backTooltip;

  /// No description provided for @providerTitle.
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get providerTitle;

  /// No description provided for @nntpSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'NNTP connection'**
  String get nntpSectionTitle;

  /// No description provided for @nntpSectionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Details are stored only in this device\'s secure keychain.'**
  String get nntpSectionSubtitle;

  /// No description provided for @serverAddressLabel.
  ///
  /// In en, this message translates to:
  /// **'Server address'**
  String get serverAddressLabel;

  /// No description provided for @portLabel.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get portLabel;

  /// No description provided for @connectionLimitLabel.
  ///
  /// In en, this message translates to:
  /// **'Connection limit'**
  String get connectionLimitLabel;

  /// No description provided for @connectionLimitHint.
  ///
  /// In en, this message translates to:
  /// **'Plan limit'**
  String get connectionLimitHint;

  /// No description provided for @usernameLabel.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get usernameLabel;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @passwordShowTooltip.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get passwordShowTooltip;

  /// No description provided for @passwordHideTooltip.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get passwordHideTooltip;

  /// No description provided for @saveSecurelyLabel.
  ///
  /// In en, this message translates to:
  /// **'Save securely'**
  String get saveSecurelyLabel;

  /// No description provided for @savingLabel.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get savingLabel;

  /// No description provided for @settingsSaved.
  ///
  /// In en, this message translates to:
  /// **'Settings saved to secure storage.'**
  String get settingsSaved;

  /// No description provided for @settingsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save: {error}'**
  String settingsSaveFailed(String error);

  /// No description provided for @secureStorageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Secure storage could not be accessed'**
  String get secureStorageUnavailable;

  /// No description provided for @connectionLimitWarning.
  ///
  /// In en, this message translates to:
  /// **'Setting the connection limit above your provider\'s plan may cause a “too many connections” error.'**
  String get connectionLimitWarning;

  /// No description provided for @indexerSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Indexer (Newznab)'**
  String get indexerSectionTitle;

  /// No description provided for @indexerSectionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Search a Newznab-compatible indexer; the API key is stored in this device\'s secure keychain. Leave the URL empty to disable the indexer.'**
  String get indexerSectionSubtitle;

  /// No description provided for @indexerUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'Indexer URL'**
  String get indexerUrlLabel;

  /// No description provided for @indexerUrlInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid URL starting with http:// or https://'**
  String get indexerUrlInvalid;

  /// No description provided for @indexerApiKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get indexerApiKeyLabel;

  /// No description provided for @indexerSaveLabel.
  ///
  /// In en, this message translates to:
  /// **'Save indexer'**
  String get indexerSaveLabel;

  /// No description provided for @indexerTestButton.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get indexerTestButton;

  /// No description provided for @indexerTestSuccess.
  ///
  /// In en, this message translates to:
  /// **'Connected: {name}'**
  String indexerTestSuccess(String name);

  /// No description provided for @indexerTestFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed: {error}'**
  String indexerTestFailed(String error);

  /// No description provided for @validationRequired.
  ///
  /// In en, this message translates to:
  /// **'{field} is required'**
  String validationRequired(String field);

  /// No description provided for @validationIntegerRange.
  ///
  /// In en, this message translates to:
  /// **'{field} must be between {min} and {max}'**
  String validationIntegerRange(String field, int min, int max);

  /// No description provided for @validationHostNoProtocol.
  ///
  /// In en, this message translates to:
  /// **'Enter only the server name, without protocol or port'**
  String get validationHostNoProtocol;

  /// No description provided for @validationHostInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid server name'**
  String get validationHostInvalid;

  /// No description provided for @closePlayer.
  ///
  /// In en, this message translates to:
  /// **'Close player'**
  String get closePlayer;

  /// No description provided for @fullscreen.
  ///
  /// In en, this message translates to:
  /// **'Fullscreen'**
  String get fullscreen;

  /// No description provided for @subtitleControlsTooltip.
  ///
  /// In en, this message translates to:
  /// **'On-screen subtitle controls'**
  String get subtitleControlsTooltip;

  /// No description provided for @miniPlayer.
  ///
  /// In en, this message translates to:
  /// **'Mini player'**
  String get miniPlayer;

  /// No description provided for @exitMiniPlayer.
  ///
  /// In en, this message translates to:
  /// **'Exit mini player'**
  String get exitMiniPlayer;

  /// No description provided for @previousFrame.
  ///
  /// In en, this message translates to:
  /// **'Previous frame'**
  String get previousFrame;

  /// No description provided for @nextFrame.
  ///
  /// In en, this message translates to:
  /// **'Next frame'**
  String get nextFrame;

  /// No description provided for @playbackSpeedTooltip.
  ///
  /// In en, this message translates to:
  /// **'Playback speed'**
  String get playbackSpeedTooltip;

  /// No description provided for @audioTrack.
  ///
  /// In en, this message translates to:
  /// **'Audio track'**
  String get audioTrack;

  /// No description provided for @subtitleTrack.
  ///
  /// In en, this message translates to:
  /// **'Subtitle track'**
  String get subtitleTrack;

  /// No description provided for @muteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get muteTooltip;

  /// No description provided for @unmuteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get unmuteTooltip;

  /// No description provided for @loadFromFile.
  ///
  /// In en, this message translates to:
  /// **'Load from file…'**
  String get loadFromFile;

  /// No description provided for @auto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get auto;

  /// No description provided for @off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get off;

  /// No description provided for @subtitleDecreaseTooltip.
  ///
  /// In en, this message translates to:
  /// **'Decrease subtitle size'**
  String get subtitleDecreaseTooltip;

  /// No description provided for @continueWatching.
  ///
  /// In en, this message translates to:
  /// **'Continue watching'**
  String get continueWatching;

  /// No description provided for @videoFitCover.
  ///
  /// In en, this message translates to:
  /// **'Fill screen'**
  String get videoFitCover;

  /// No description provided for @videoFitContain.
  ///
  /// In en, this message translates to:
  /// **'Fit to screen'**
  String get videoFitContain;

  /// No description provided for @updateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get updateAvailable;

  /// No description provided for @updateNow.
  ///
  /// In en, this message translates to:
  /// **'Update now'**
  String get updateNow;

  /// No description provided for @updateLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get updateLater;

  /// No description provided for @updateSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip this version'**
  String get updateSkip;

  /// No description provided for @updateDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading update…'**
  String get updateDownloading;

  /// No description provided for @updateOpenPage.
  ///
  /// In en, this message translates to:
  /// **'Open download page'**
  String get updateOpenPage;

  /// No description provided for @updateFailed.
  ///
  /// In en, this message translates to:
  /// **'Update failed: {error}'**
  String updateFailed(String error);

  /// No description provided for @historyRemoveTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove from history'**
  String get historyRemoveTooltip;

  /// No description provided for @historyRemaining.
  ///
  /// In en, this message translates to:
  /// **'{time} left'**
  String historyRemaining(String time);

  /// No description provided for @subtitleColor.
  ///
  /// In en, this message translates to:
  /// **'Subtitle color'**
  String get subtitleColor;

  /// No description provided for @subtitleIncreaseTooltip.
  ///
  /// In en, this message translates to:
  /// **'Increase subtitle size'**
  String get subtitleIncreaseTooltip;

  /// No description provided for @subtitleMoveUpTooltip.
  ///
  /// In en, this message translates to:
  /// **'Move subtitle up'**
  String get subtitleMoveUpTooltip;

  /// No description provided for @subtitleMoveDownTooltip.
  ///
  /// In en, this message translates to:
  /// **'Move subtitle down'**
  String get subtitleMoveDownTooltip;

  /// No description provided for @subtitleEarlierTooltip.
  ///
  /// In en, this message translates to:
  /// **'Move subtitle 0.1 seconds earlier'**
  String get subtitleEarlierTooltip;

  /// No description provided for @subtitleLaterTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delay subtitle by 0.1 seconds'**
  String get subtitleLaterTooltip;

  /// No description provided for @closeSubtitleControlsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Close subtitle controls'**
  String get closeSubtitleControlsTooltip;

  /// No description provided for @smartCanvasAreaLabel.
  ///
  /// In en, this message translates to:
  /// **'Smart Canvas crop area'**
  String get smartCanvasAreaLabel;

  /// No description provided for @smartCanvasSemanticsHint.
  ///
  /// In en, this message translates to:
  /// **'Double-tap to apply. Press Escape to cancel.'**
  String get smartCanvasSemanticsHint;

  /// No description provided for @smartCanvasHintText.
  ///
  /// In en, this message translates to:
  /// **'Double-tap: apply · Esc: cancel'**
  String get smartCanvasHintText;

  /// No description provided for @cropHandleTopLeft.
  ///
  /// In en, this message translates to:
  /// **'Top-left crop handle'**
  String get cropHandleTopLeft;

  /// No description provided for @cropHandleTopRight.
  ///
  /// In en, this message translates to:
  /// **'Top-right crop handle'**
  String get cropHandleTopRight;

  /// No description provided for @cropHandleBottomLeft.
  ///
  /// In en, this message translates to:
  /// **'Bottom-left crop handle'**
  String get cropHandleBottomLeft;

  /// No description provided for @cropHandleBottomRight.
  ///
  /// In en, this message translates to:
  /// **'Bottom-right crop handle'**
  String get cropHandleBottomRight;

  /// No description provided for @statusPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing…'**
  String get statusPreparing;

  /// No description provided for @engineBadgePreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing native libmpv…'**
  String get engineBadgePreparing;

  /// No description provided for @errorProviderSettingsMissing.
  ///
  /// In en, this message translates to:
  /// **'Provider settings are incomplete. Enter your details on the settings screen first.'**
  String get errorProviderSettingsMissing;

  /// No description provided for @statusConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting and fetching the first segment (learning layout)…'**
  String get statusConnecting;

  /// No description provided for @statusReadingVideoStructure.
  ///
  /// In en, this message translates to:
  /// **'Reading video structure: {filename}'**
  String statusReadingVideoStructure(String filename);

  /// No description provided for @statusPreparingCompressed.
  ///
  /// In en, this message translates to:
  /// **'Compressed archive — decoding sequentially, the first open may take a while…'**
  String get statusPreparingCompressed;

  /// No description provided for @repairButton.
  ///
  /// In en, this message translates to:
  /// **'Repair with PAR2'**
  String get repairButton;

  /// No description provided for @repairCancelButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel repair'**
  String get repairCancelButton;

  /// No description provided for @repairPhaseLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading PAR2 index…'**
  String get repairPhaseLoading;

  /// No description provided for @repairPhaseVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying slices (full pass over the set)…'**
  String get repairPhaseVerifying;

  /// No description provided for @repairPhaseSolving.
  ///
  /// In en, this message translates to:
  /// **'Solving the recovery matrix…'**
  String get repairPhaseSolving;

  /// No description provided for @repairPhaseRepairing.
  ///
  /// In en, this message translates to:
  /// **'Rebuilding damaged slices…'**
  String get repairPhaseRepairing;

  /// No description provided for @repairPhaseWriting.
  ///
  /// In en, this message translates to:
  /// **'Writing the repair overlay…'**
  String get repairPhaseWriting;

  /// No description provided for @repairPhaseDone.
  ///
  /// In en, this message translates to:
  /// **'Repair complete'**
  String get repairPhaseDone;

  /// No description provided for @repairSuccess.
  ///
  /// In en, this message translates to:
  /// **'Repair complete: {count} slices rebuilt. Reopening…'**
  String repairSuccess(int count);

  /// No description provided for @repairClean.
  ///
  /// In en, this message translates to:
  /// **'Verification finished — no damage found in this release.'**
  String get repairClean;

  /// No description provided for @repairFailed.
  ///
  /// In en, this message translates to:
  /// **'Repair failed: {error}'**
  String repairFailed(String error);

  /// No description provided for @statusBuffering.
  ///
  /// In en, this message translates to:
  /// **'Buffering: {filename}'**
  String statusBuffering(String filename);

  /// No description provided for @statusPlaying.
  ///
  /// In en, this message translates to:
  /// **'Playing: {filename}'**
  String statusPlaying(String filename);

  /// No description provided for @statusWaitingTracks.
  ///
  /// In en, this message translates to:
  /// **'Waiting for video tracks: {filename}'**
  String statusWaitingTracks(String filename);

  /// No description provided for @bufferingPercent.
  ///
  /// In en, this message translates to:
  /// **' {percent}%'**
  String bufferingPercent(String percent);

  /// No description provided for @statusStartingVideo.
  ///
  /// In en, this message translates to:
  /// **'Starting video{progress}: {filename}'**
  String statusStartingVideo(String progress, String filename);

  /// No description provided for @errorStreamStartTimeout.
  ///
  /// In en, this message translates to:
  /// **'The Usenet stream could not start within {seconds} seconds. The provider connection, the first segment, or the NZB content may not be responding.'**
  String errorStreamStartTimeout(int seconds);

  /// No description provided for @errorVideoDetectTimeout.
  ///
  /// In en, this message translates to:
  /// **'The video could not be recognized within {seconds} seconds. The NZB may contain a multi-part archive/PAR2 instead of a direct video, a segment may be missing, or the stream may be unreadable.'**
  String errorVideoDetectTimeout(int seconds);

  /// No description provided for @engineBadgeDiskCacheOff.
  ///
  /// In en, this message translates to:
  /// **'disk cache off'**
  String get engineBadgeDiskCacheOff;

  /// No description provided for @engineBadgeSdrSafePath.
  ///
  /// In en, this message translates to:
  /// **'SDR safe path'**
  String get engineBadgeSdrSafePath;

  /// No description provided for @errorControlFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not apply the control: {error}'**
  String errorControlFailed(String error);

  /// No description provided for @errorZoomFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not apply zoom: {error}'**
  String errorZoomFailed(String error);

  /// No description provided for @errorPipUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Picture-in-Picture is not available on this platform.'**
  String get errorPipUnavailable;

  /// No description provided for @fileTypeSubtitles.
  ///
  /// In en, this message translates to:
  /// **'Subtitles'**
  String get fileTypeSubtitles;

  /// No description provided for @fileTypeAudioFiles.
  ///
  /// In en, this message translates to:
  /// **'Audio files'**
  String get fileTypeAudioFiles;

  /// No description provided for @seekBackSeconds.
  ///
  /// In en, this message translates to:
  /// **'Back {seconds} seconds'**
  String seekBackSeconds(int seconds);

  /// No description provided for @seekForwardSeconds.
  ///
  /// In en, this message translates to:
  /// **'Forward {seconds} seconds'**
  String seekForwardSeconds(int seconds);

  /// No description provided for @cancelCanvasEditing.
  ///
  /// In en, this message translates to:
  /// **'Cancel canvas editing'**
  String get cancelCanvasEditing;

  /// No description provided for @resetCanvas.
  ///
  /// In en, this message translates to:
  /// **'Reset canvas'**
  String get resetCanvas;

  /// No description provided for @subtitleControls.
  ///
  /// In en, this message translates to:
  /// **'Subtitle controls'**
  String get subtitleControls;

  /// No description provided for @loopSetA.
  ///
  /// In en, this message translates to:
  /// **'Set point A'**
  String get loopSetA;

  /// No description provided for @loopSetB.
  ///
  /// In en, this message translates to:
  /// **'Set point B'**
  String get loopSetB;

  /// No description provided for @loopClear.
  ///
  /// In en, this message translates to:
  /// **'Clear A–B loop'**
  String get loopClear;

  /// No description provided for @tuningMenuItem.
  ///
  /// In en, this message translates to:
  /// **'Video and audio settings…'**
  String get tuningMenuItem;

  /// No description provided for @tuningDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Video and audio'**
  String get tuningDialogTitle;

  /// No description provided for @closeTooltip.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeTooltip;

  /// No description provided for @videoPresetLabel.
  ///
  /// In en, this message translates to:
  /// **'Video preset'**
  String get videoPresetLabel;

  /// No description provided for @presetNatural.
  ///
  /// In en, this message translates to:
  /// **'Natural'**
  String get presetNatural;

  /// No description provided for @presetCinema.
  ///
  /// In en, this message translates to:
  /// **'Cinema'**
  String get presetCinema;

  /// No description provided for @presetVivid.
  ///
  /// In en, this message translates to:
  /// **'Vivid'**
  String get presetVivid;

  /// No description provided for @gpuScalingLabel.
  ///
  /// In en, this message translates to:
  /// **'GPU scaling'**
  String get gpuScalingLabel;

  /// No description provided for @presetLowPower.
  ///
  /// In en, this message translates to:
  /// **'Low power'**
  String get presetLowPower;

  /// No description provided for @presetBalanced.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get presetBalanced;

  /// No description provided for @presetQuality.
  ///
  /// In en, this message translates to:
  /// **'Quality'**
  String get presetQuality;

  /// No description provided for @audioPresetLabel.
  ///
  /// In en, this message translates to:
  /// **'Audio preset'**
  String get audioPresetLabel;

  /// No description provided for @presetDialogue.
  ///
  /// In en, this message translates to:
  /// **'Dialogue'**
  String get presetDialogue;

  /// No description provided for @presetNight.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get presetNight;

  /// No description provided for @seekStepLabel.
  ///
  /// In en, this message translates to:
  /// **'Seek step'**
  String get seekStepLabel;

  /// No description provided for @periodicInfoLabel.
  ///
  /// In en, this message translates to:
  /// **'Periodic info'**
  String get periodicInfoLabel;

  /// No description provided for @secondsUnitShort.
  ///
  /// In en, this message translates to:
  /// **'s'**
  String get secondsUnitShort;

  /// No description provided for @audioSyncLabel.
  ///
  /// In en, this message translates to:
  /// **'Audio sync'**
  String get audioSyncLabel;

  /// No description provided for @audioEarlierTooltip.
  ///
  /// In en, this message translates to:
  /// **'Move audio 0.1 s earlier'**
  String get audioEarlierTooltip;

  /// No description provided for @audioLaterTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delay audio by 0.1 s'**
  String get audioLaterTooltip;

  /// No description provided for @decodingLabel.
  ///
  /// In en, this message translates to:
  /// **'Decoding'**
  String get decodingLabel;

  /// No description provided for @decodingHardware.
  ///
  /// In en, this message translates to:
  /// **'Hardware'**
  String get decodingHardware;

  /// No description provided for @decodingSoftware.
  ///
  /// In en, this message translates to:
  /// **'Software'**
  String get decodingSoftware;

  /// No description provided for @compatibilityPlaybackLabel.
  ///
  /// In en, this message translates to:
  /// **'Compatibility playback'**
  String get compatibilityPlaybackLabel;

  /// No description provided for @compatibilityPlaybackHint.
  ///
  /// In en, this message translates to:
  /// **'For black or incorrect video. Uses software decoding and SDR, and disables HDR/Dolby Vision output and video/DV filters. CPU use may increase; Dolby Vision colors may be inaccurate.'**
  String get compatibilityPlaybackHint;

  /// No description provided for @dynamicRangeLabel.
  ///
  /// In en, this message translates to:
  /// **'Dynamic range'**
  String get dynamicRangeLabel;

  /// No description provided for @hdrInfoText.
  ///
  /// In en, this message translates to:
  /// **'Only the formats carried by the content can be selected; the others are disabled. When SDR is selected, HDR content is tone-mapped to bt.709 (BT.2390 + peak detect). HDR10+ is disabled because libmpv cannot detect its dynamic metadata; Dolby Vision is supported on profiles that include an HDR10 base layer.'**
  String get hdrInfoText;

  /// No description provided for @doneLabel.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get doneLabel;

  /// No description provided for @videoPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing video…'**
  String get videoPreparing;

  /// No description provided for @dvReshapeApplying.
  ///
  /// In en, this message translates to:
  /// **'Applying Dolby Vision color correction…'**
  String get dvReshapeApplying;

  /// No description provided for @dvReshapeActiveHw.
  ///
  /// In en, this message translates to:
  /// **'Dolby Vision color correction active (hardware decoding)'**
  String get dvReshapeActiveHw;

  /// No description provided for @dvReshapeActiveSw.
  ///
  /// In en, this message translates to:
  /// **'Dolby Vision color correction active (software decoding)'**
  String get dvReshapeActiveSw;

  /// No description provided for @dvReshapeFailed.
  ///
  /// In en, this message translates to:
  /// **'Dolby Vision color correction could not be started on this device. Tap for details.'**
  String get dvReshapeFailed;

  /// No description provided for @dvReshapeFailedShort.
  ///
  /// In en, this message translates to:
  /// **'Dolby Vision color correction could not be started — details in advanced settings.'**
  String get dvReshapeFailedShort;

  /// No description provided for @dvReshapeDiagnosticsTitle.
  ///
  /// In en, this message translates to:
  /// **'DV correction diagnostics'**
  String get dvReshapeDiagnosticsTitle;

  /// No description provided for @dvReshapeDiagnosticsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No engine log lines were captured for the filter.'**
  String get dvReshapeDiagnosticsEmpty;

  /// No description provided for @errFormatNotRecognized.
  ///
  /// In en, this message translates to:
  /// **'The media format could not be recognized. The NZB may contain an archive or PAR2 recovery data instead of a direct video.'**
  String get errFormatNotRecognized;

  /// No description provided for @errLocalStreamUnreadable.
  ///
  /// In en, this message translates to:
  /// **'The local video stream could not be read. A Usenet segment may be missing or the connection dropped.'**
  String get errLocalStreamUnreadable;

  /// No description provided for @errDecoderFailed.
  ///
  /// In en, this message translates to:
  /// **'The video or audio decoder could not open the stream.'**
  String get errDecoderFailed;

  /// No description provided for @errPlayerGeneric.
  ///
  /// In en, this message translates to:
  /// **'The player could not open the stream.'**
  String get errPlayerGeneric;

  /// No description provided for @errNoMpvDetail.
  ///
  /// In en, this message translates to:
  /// **'libmpv gave no details.'**
  String get errNoMpvDetail;

  /// No description provided for @errNoEngineDetail.
  ///
  /// In en, this message translates to:
  /// **'The streaming engine gave no details.'**
  String get errNoEngineDetail;

  /// No description provided for @technicalDetail.
  ///
  /// In en, this message translates to:
  /// **'Technical detail: {detail}'**
  String technicalDetail(String detail);

  /// No description provided for @errProviderConnectionLimit.
  ///
  /// In en, this message translates to:
  /// **'The Usenet provider\'s simultaneous connection limit was reached. Close other active sessions or wait a moment and try again. If it persists, lower the connection count in the app to your plan\'s limit.'**
  String get errProviderConnectionLimit;

  /// No description provided for @errAuthFailed.
  ///
  /// In en, this message translates to:
  /// **'Usenet authentication failed. Check the username and password in the provider settings.'**
  String get errAuthFailed;

  /// No description provided for @errRarEncrypted.
  ///
  /// In en, this message translates to:
  /// **'The RAR archive is encrypted. Password-protected RAR releases are not supported; choose a release packed unencrypted (STORE).'**
  String get errRarEncrypted;

  /// No description provided for @err7zPassword.
  ///
  /// In en, this message translates to:
  /// **'The 7z archive\'s password is missing or invalid. Choose the NZB that carries the password in its metadata.'**
  String get err7zPassword;

  /// No description provided for @errArchiveCompressed.
  ///
  /// In en, this message translates to:
  /// **'This archive is compressed. Instant playback requires a release packed uncompressed (COPY/STORE, 7z/RAR).'**
  String get errArchiveCompressed;

  /// No description provided for @errArchiveSolid.
  ///
  /// In en, this message translates to:
  /// **'This archive is solid. Random seeking requires a release packed as non-solid STORE.'**
  String get errArchiveSolid;

  /// No description provided for @errRar4.
  ///
  /// In en, this message translates to:
  /// **'This RAR archive uses the legacy RAR4 (or older) format. Only RAR5 STORE releases are playable.'**
  String get errRar4;

  /// No description provided for @errSplitArchiveBroken.
  ///
  /// In en, this message translates to:
  /// **'The multi-part archive (7z/RAR) is incomplete or corrupt. Choose a complete NZB that includes all volumes and segments.'**
  String get errSplitArchiveBroken;

  /// No description provided for @errMissingSegments.
  ///
  /// In en, this message translates to:
  /// **'The NZB is incomplete or corrupt: not all required Usenet segments can be found. Choose another, complete NZB for this release.'**
  String get errMissingSegments;

  /// No description provided for @errConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not connect to the Usenet provider. Check your internet connection, the server address, the port and the provider\'s reachability.'**
  String get errConnectionFailed;

  /// No description provided for @errNzbUnreadable.
  ///
  /// In en, this message translates to:
  /// **'The NZB file could not be read or is corrupt. Choose a valid, complete NZB file.'**
  String get errNzbUnreadable;

  /// No description provided for @errArchiveNotPlayable.
  ///
  /// In en, this message translates to:
  /// **'The archive (7z/RAR) inside the NZB is not playable or its structure is corrupt. Choose a complete STORE release.'**
  String get errArchiveNotPlayable;

  /// No description provided for @errNoPlayableMedia.
  ///
  /// In en, this message translates to:
  /// **'No supported video stream was found in the NZB. Choose a release with direct media or a supported STORE archive.'**
  String get errNoPlayableMedia;

  /// No description provided for @errStreamStartupGeneric.
  ///
  /// In en, this message translates to:
  /// **'The stream could not be started. Check the NZB content and the provider connection.'**
  String get errStreamStartupGeneric;

  /// No description provided for @castTooltip.
  ///
  /// In en, this message translates to:
  /// **'Cast to TV'**
  String get castTooltip;

  /// No description provided for @castDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Cast to device'**
  String get castDialogTitle;

  /// No description provided for @castSearching.
  ///
  /// In en, this message translates to:
  /// **'Searching for devices…'**
  String get castSearching;

  /// No description provided for @castNoDevices.
  ///
  /// In en, this message translates to:
  /// **'No cast devices found on your network.'**
  String get castNoDevices;

  /// No description provided for @castUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Casting is unavailable for this stream'**
  String get castUnavailable;

  /// No description provided for @castConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get castConnecting;

  /// No description provided for @castPlayingOn.
  ///
  /// In en, this message translates to:
  /// **'Playing on {device}'**
  String castPlayingOn(String device);

  /// No description provided for @castDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get castDisconnect;

  /// No description provided for @castFailed.
  ///
  /// In en, this message translates to:
  /// **'Casting failed: {error}'**
  String castFailed(String error);

  /// No description provided for @subtitleFont.
  ///
  /// In en, this message translates to:
  /// **'Subtitle font'**
  String get subtitleFont;

  /// No description provided for @entryPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose what to play'**
  String get entryPickerTitle;

  /// No description provided for @entryPickerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'This NZB contains multiple videos — pick one to start streaming.'**
  String get entryPickerSubtitle;

  /// No description provided for @entryKindDirect.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get entryKindDirect;

  /// No description provided for @entryKindArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get entryKindArchive;

  /// No description provided for @entryParts.
  ///
  /// In en, this message translates to:
  /// **'{count} parts'**
  String entryParts(int count);

  /// No description provided for @upNextTitle.
  ///
  /// In en, this message translates to:
  /// **'Up next'**
  String get upNextTitle;

  /// No description provided for @upNextStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting in {seconds}s'**
  String upNextStarting(Object seconds);

  /// No description provided for @upNextPlayNow.
  ///
  /// In en, this message translates to:
  /// **'Play now'**
  String get upNextPlayNow;

  /// No description provided for @upNextFinish.
  ///
  /// In en, this message translates to:
  /// **'Finish episode'**
  String get upNextFinish;

  /// No description provided for @upNextClearQueue.
  ///
  /// In en, this message translates to:
  /// **'Clear queue'**
  String get upNextClearQueue;

  /// No description provided for @entryWatchedTooltip.
  ///
  /// In en, this message translates to:
  /// **'Watched'**
  String get entryWatchedTooltip;

  /// No description provided for @searchHealthGood.
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get searchHealthGood;

  /// No description provided for @searchHealthRepairable.
  ///
  /// In en, this message translates to:
  /// **'Repairable'**
  String get searchHealthRepairable;

  /// No description provided for @searchHealthRisky.
  ///
  /// In en, this message translates to:
  /// **'Risky'**
  String get searchHealthRisky;

  /// No description provided for @searchHealthMissing.
  ///
  /// In en, this message translates to:
  /// **'Incomplete'**
  String get searchHealthMissing;

  /// No description provided for @searchHealthSampled.
  ///
  /// In en, this message translates to:
  /// **'{missing} of {sampled} sampled articles missing'**
  String searchHealthSampled(int missing, int sampled);

  /// No description provided for @searchHealthPar2Blocks.
  ///
  /// In en, this message translates to:
  /// **'{count} PAR2 recovery blocks available'**
  String searchHealthPar2Blocks(int count);

  /// No description provided for @searchHealthNoPar2.
  ///
  /// In en, this message translates to:
  /// **'No PAR2 repair data in this post'**
  String get searchHealthNoPar2;

  /// No description provided for @searchHealthMissingVolumes.
  ///
  /// In en, this message translates to:
  /// **'Some archive volumes are missing from the NZB'**
  String get searchHealthMissingVolumes;

  /// No description provided for @subtitleSearchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Search subtitles online'**
  String get subtitleSearchTooltip;

  /// No description provided for @subtitleSearchTitle.
  ///
  /// In en, this message translates to:
  /// **'OpenSubtitles'**
  String get subtitleSearchTitle;

  /// No description provided for @subtitleSearching.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get subtitleSearching;

  /// No description provided for @subtitleSearchNoResults.
  ///
  /// In en, this message translates to:
  /// **'No subtitles found for this release.'**
  String get subtitleSearchNoResults;

  /// No description provided for @subtitleSearchPickLanguage.
  ///
  /// In en, this message translates to:
  /// **'Pick at least one language.'**
  String get subtitleSearchPickLanguage;

  /// No description provided for @subtitleSearchFailed.
  ///
  /// In en, this message translates to:
  /// **'Subtitle search failed.'**
  String get subtitleSearchFailed;

  /// No description provided for @subtitleSearchMatch.
  ///
  /// In en, this message translates to:
  /// **'Exact file match'**
  String get subtitleSearchMatch;

  /// No description provided for @subtitleSearchDownloads.
  ///
  /// In en, this message translates to:
  /// **'{count} downloads'**
  String subtitleSearchDownloads(int count);

  /// No description provided for @subtitleSearchMissingSettings.
  ///
  /// In en, this message translates to:
  /// **'Add your OpenSubtitles API key in Settings to search subtitles.'**
  String get subtitleSearchMissingSettings;

  /// No description provided for @subtitleSearchClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get subtitleSearchClose;

  /// No description provided for @settingsOsSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'OpenSubtitles'**
  String get settingsOsSectionTitle;

  /// No description provided for @settingsOsSectionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Optional — brings automatic online subtitle search (OpenSubtitles) to the player. Create a free account and an API key under Profile → API consumers on opensubtitles.com. Signing in raises the daily download limit.'**
  String get settingsOsSectionSubtitle;

  /// No description provided for @settingsOsUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'API base URL'**
  String get settingsOsUrlLabel;

  /// No description provided for @settingsOsApiKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'OpenSubtitles API key'**
  String get settingsOsApiKeyLabel;

  /// No description provided for @settingsOsUsernameLabel.
  ///
  /// In en, this message translates to:
  /// **'Username (optional)'**
  String get settingsOsUsernameLabel;

  /// No description provided for @settingsOsPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password (optional)'**
  String get settingsOsPasswordLabel;

  /// No description provided for @settingsOsSaveLabel.
  ///
  /// In en, this message translates to:
  /// **'Save subtitle settings'**
  String get settingsOsSaveLabel;

  /// No description provided for @saveSearchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Save search'**
  String get saveSearchTooltip;

  /// No description provided for @removeSavedSearchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove saved search'**
  String get removeSavedSearchTooltip;

  /// No description provided for @searchClearRecentTooltip.
  ///
  /// In en, this message translates to:
  /// **'Clear recent searches'**
  String get searchClearRecentTooltip;

  /// No description provided for @searchRecentTitle.
  ///
  /// In en, this message translates to:
  /// **'Recent searches'**
  String get searchRecentTitle;

  /// No description provided for @searchSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved searches'**
  String get searchSavedTitle;

  /// No description provided for @settingsAccountLabel.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get settingsAccountLabel;

  /// No description provided for @settingsAccountNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Account name'**
  String get settingsAccountNameLabel;

  /// No description provided for @settingsAccountNew.
  ///
  /// In en, this message translates to:
  /// **'＋ New account…'**
  String get settingsAccountNew;

  /// No description provided for @settingsAccountSaveHint.
  ///
  /// In en, this message translates to:
  /// **'The account you save becomes the account used for streaming.'**
  String get settingsAccountSaveHint;

  /// No description provided for @settingsAccountDeleteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get settingsAccountDeleteTooltip;

  /// No description provided for @settingsAccountDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete account?'**
  String get settingsAccountDeleteTitle;

  /// No description provided for @settingsAccountDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'This account will be removed from the list. Other accounts are not affected.'**
  String get settingsAccountDeleteBody;

  /// No description provided for @settingsAccountDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get settingsAccountDeleteConfirm;

  /// No description provided for @settingsAccountDeleteCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get settingsAccountDeleteCancel;

  /// No description provided for @settingsIndexerAccountLabel.
  ///
  /// In en, this message translates to:
  /// **'Indexer'**
  String get settingsIndexerAccountLabel;

  /// No description provided for @settingsIndexerNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Indexer name'**
  String get settingsIndexerNameLabel;

  /// No description provided for @settingsIndexerNew.
  ///
  /// In en, this message translates to:
  /// **'＋ New indexer…'**
  String get settingsIndexerNew;

  /// No description provided for @settingsIndexerJoinLabel.
  ///
  /// In en, this message translates to:
  /// **'Join searches'**
  String get settingsIndexerJoinLabel;

  /// No description provided for @settingsIndexerJoinHint.
  ///
  /// In en, this message translates to:
  /// **'Searches query every enabled indexer in parallel and merge the results.'**
  String get settingsIndexerJoinHint;

  /// No description provided for @settingsIndexerProxyHint.
  ///
  /// In en, this message translates to:
  /// **'Prowlarr / NZBHydra2: add their Newznab-compatible API URL (e.g. http://prowlarr:9696/prowlarr/1/api or http://hydra:5075/api) with the app API key.'**
  String get settingsIndexerProxyHint;

  /// Settings from web (phone / PC)
  String get settingsWebSectionTitle;

  /// Start the server only when needed, then open this address in a browser on the same trusted network to edit provider, indexer, subtitle, metadata and HTTP settings without using the TV keyboard. The server stays off until you start it from Settings.
  String get settingsWebSectionSubtitle;

  /// This address contains its own 130-bit access token and changes only when secure storage is cleared. The connection uses unencrypted HTTP: use it only on a trusted local network, and stop the server when finished.
  String get settingsWebHint;

  /// The web settings server is not running on this device.
  String get settingsWebUnavailable;

  /// Start server
  String get settingsWebRetry;

  /// Stop server
  String get settingsWebStop;

  /// HTTP requests
  String get settingsHttpSectionTitle;

  /// Set an optional custom User-Agent for indexers, Easynews, metadata and updates. OpenSubtitles keeps its required identifier; NNTP is unaffected.
  String get settingsHttpSectionSubtitle;

  /// Custom User-Agent
  String get settingsHttpUserAgentLabel;

  /// Blank = default · visible ASCII only · maximum 200 characters
  String get settingsHttpUserAgentHint;

  /// Save User-Agent
  String get settingsHttpSaveLabel;

  /// No description provided for @settingsMetadataSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Metadata (TMDB + OMDb)'**
  String get settingsMetadataSectionTitle;

  /// No description provided for @settingsMetadataSectionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show posters, ratings and genres on search results. Keys are stored only in this device\'s secure storage.'**
  String get settingsMetadataSectionSubtitle;

  /// No description provided for @settingsMetadataTmdbLabel.
  ///
  /// In en, this message translates to:
  /// **'TMDB API key'**
  String get settingsMetadataTmdbLabel;

  /// No description provided for @settingsMetadataOmdbLabel.
  ///
  /// In en, this message translates to:
  /// **'OMDb API key (optional)'**
  String get settingsMetadataOmdbLabel;

  /// No description provided for @settingsMetadataEnabledLabel.
  ///
  /// In en, this message translates to:
  /// **'Enable metadata'**
  String get settingsMetadataEnabledLabel;

  /// No description provided for @settingsMetadataSaveLabel.
  ///
  /// In en, this message translates to:
  /// **'Save metadata settings'**
  String get settingsMetadataSaveLabel;

  /// No description provided for @metadataDetailsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get metadataDetailsTooltip;

  /// No description provided for @metadataOverviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get metadataOverviewTitle;

  /// No description provided for @metadataDirectorLabel.
  ///
  /// In en, this message translates to:
  /// **'Director'**
  String get metadataDirectorLabel;

  /// No description provided for @metadataCastLabel.
  ///
  /// In en, this message translates to:
  /// **'Cast'**
  String get metadataCastLabel;

  /// No description provided for @metadataRuntimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Runtime'**
  String get metadataRuntimeLabel;

  /// No description provided for @metadataMinutesShort.
  ///
  /// In en, this message translates to:
  /// **'min'**
  String get metadataMinutesShort;

  /// No description provided for @catalogTitle.
  ///
  /// In en, this message translates to:
  /// **'Catalog'**
  String get catalogTitle;

  /// No description provided for @catalogCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Catalog'**
  String get catalogCardTitle;

  /// No description provided for @catalogCardHint.
  ///
  /// In en, this message translates to:
  /// **'Browse TMDB, track movies and series, and jump straight into an indexer search.'**
  String get catalogCardHint;

  /// No description provided for @catalogMoviesTab.
  ///
  /// In en, this message translates to:
  /// **'Movies'**
  String get catalogMoviesTab;

  /// No description provided for @catalogSeriesTab.
  ///
  /// In en, this message translates to:
  /// **'Series'**
  String get catalogSeriesTab;

  /// No description provided for @catalogLibraryTab.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get catalogLibraryTab;

  /// No description provided for @catalogSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search TMDB…'**
  String get catalogSearchHint;

  /// No description provided for @catalogNeedsKey.
  ///
  /// In en, this message translates to:
  /// **'Add a TMDB API key in Settings to browse the catalog.'**
  String get catalogNeedsKey;

  /// No description provided for @catalogOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get catalogOpenSettings;

  /// No description provided for @catalogEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing to show here.'**
  String get catalogEmpty;

  /// No description provided for @catalogShelfTrending.
  ///
  /// In en, this message translates to:
  /// **'Trending this week'**
  String get catalogShelfTrending;

  /// No description provided for @catalogShelfPopular.
  ///
  /// In en, this message translates to:
  /// **'Popular'**
  String get catalogShelfPopular;

  /// No description provided for @catalogShelfTopRated.
  ///
  /// In en, this message translates to:
  /// **'Top rated'**
  String get catalogShelfTopRated;

  /// No description provided for @catalogShelfNowPlaying.
  ///
  /// In en, this message translates to:
  /// **'In theatres'**
  String get catalogShelfNowPlaying;

  /// No description provided for @catalogShelfUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get catalogShelfUpcoming;

  /// No description provided for @catalogShelfAiringToday.
  ///
  /// In en, this message translates to:
  /// **'Airing today'**
  String get catalogShelfAiringToday;

  /// No description provided for @catalogShelfOnTheAir.
  ///
  /// In en, this message translates to:
  /// **'On the air'**
  String get catalogShelfOnTheAir;

  /// No description provided for @catalogSearchIndexerTooltip.
  ///
  /// In en, this message translates to:
  /// **'Search the indexer'**
  String get catalogSearchIndexerTooltip;

  /// No description provided for @catalogTrackLabel.
  ///
  /// In en, this message translates to:
  /// **'Track'**
  String get catalogTrackLabel;

  /// No description provided for @catalogUntrackLabel.
  ///
  /// In en, this message translates to:
  /// **'Untrack'**
  String get catalogUntrackLabel;

  /// No description provided for @catalogWatchedLabel.
  ///
  /// In en, this message translates to:
  /// **'Watched'**
  String get catalogWatchedLabel;

  /// No description provided for @catalogUnwatchedLabel.
  ///
  /// In en, this message translates to:
  /// **'Not watched'**
  String get catalogUnwatchedLabel;

  /// No description provided for @catalogSeasonsTitle.
  ///
  /// In en, this message translates to:
  /// **'Seasons'**
  String get catalogSeasonsTitle;

  /// No description provided for @catalogOriginalTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Original title'**
  String get catalogOriginalTitleLabel;

  /// No description provided for @catalogLibraryEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing tracked yet. Open a movie or series and tap Track.'**
  String get catalogLibraryEmpty;

  /// No description provided for @catalogRemoveTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove from library'**
  String get catalogRemoveTooltip;

  /// No description provided for @catalogWatchedEpisodesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} episodes watched'**
  String catalogWatchedEpisodesCount(int count);

  /// No description provided for @catalogEpisodesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} episodes'**
  String catalogEpisodesCount(int count);

  /// No description provided for @catalogTrailerLabel.
  ///
  /// In en, this message translates to:
  /// **'Trailer'**
  String get catalogTrailerLabel;

  /// No description provided for @catalogCastTitle.
  ///
  /// In en, this message translates to:
  /// **'Cast'**
  String get catalogCastTitle;

  /// No description provided for @catalogTrailerLoading.
  ///
  /// In en, this message translates to:
  /// **'Preparing trailer…'**
  String get catalogTrailerLoading;

  /// No description provided for @catalogTrailerUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Trailer could not be played here.'**
  String get catalogTrailerUnavailable;

  /// No description provided for @catalogOpenInBrowser.
  ///
  /// In en, this message translates to:
  /// **'Open in browser'**
  String get catalogOpenInBrowser;

  /// No description provided for @libraryCardTitle.
  ///
  /// In en, this message translates to:
  /// **'My NZB library'**
  String get libraryCardTitle;

  /// No description provided for @libraryCardHint.
  ///
  /// In en, this message translates to:
  /// **'Your NZBs with posters'**
  String get libraryCardHint;

  /// No description provided for @libraryImport.
  ///
  /// In en, this message translates to:
  /// **'Import NZBs'**
  String get libraryImport;

  /// No description provided for @libraryAddFolder.
  ///
  /// In en, this message translates to:
  /// **'Add folder'**
  String get libraryAddFolder;

  /// No description provided for @libraryRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get libraryRefresh;

  /// No description provided for @libraryEmpty.
  ///
  /// In en, this message translates to:
  /// **'Your NZB library is empty'**
  String get libraryEmpty;

  /// No description provided for @libraryEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Import .nzb files (with their .manifest.json if you have them) to see them here.'**
  String get libraryEmptyHint;

  /// No description provided for @libraryPostersHint.
  ///
  /// In en, this message translates to:
  /// **'Add a TMDB API key in Settings to show posters.'**
  String get libraryPostersHint;

  /// No description provided for @libraryRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get libraryRemove;

  /// No description provided for @libraryRemoveFolder.
  ///
  /// In en, this message translates to:
  /// **'Stop scanning this folder'**
  String get libraryRemoveFolder;

  /// No description provided for @libraryImported.
  ///
  /// In en, this message translates to:
  /// **'NZBs imported: {count}'**
  String libraryImported(String count);

  /// No description provided for @libraryMovies.
  ///
  /// In en, this message translates to:
  /// **'Movies'**
  String get libraryMovies;

  /// No description provided for @librarySeries.
  ///
  /// In en, this message translates to:
  /// **'Series'**
  String get librarySeries;

  /// No description provided for @libraryTabEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get libraryTabEmpty;

  /// No description provided for @libraryEpisodes.
  ///
  /// In en, this message translates to:
  /// **'{count} episodes'**
  String libraryEpisodes(String count);

  /// No description provided for @librarySeason.
  ///
  /// In en, this message translates to:
  /// **'Season {season}'**
  String librarySeason(String season);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>[
    'ar',
    'de',
    'en',
    'es',
    'fa',
    'fr',
    'hi',
    'it',
    'ja',
    'ko',
    'pt',
    'ru',
    'tr',
    'zh',
  ].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'fa':
      return AppLocalizationsFa();
    case 'fr':
      return AppLocalizationsFr();
    case 'hi':
      return AppLocalizationsHi();
    case 'it':
      return AppLocalizationsIt();
    case 'ja':
      return AppLocalizationsJa();
    case 'ko':
      return AppLocalizationsKo();
    case 'pt':
      return AppLocalizationsPt();
    case 'ru':
      return AppLocalizationsRu();
    case 'tr':
      return AppLocalizationsTr();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

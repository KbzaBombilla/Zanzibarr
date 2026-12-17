// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Zanzibarr';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get appSectionTitle => 'Application';

  @override
  String get appSectionSubtitle =>
      'Language and appearance preferences are stored on this device.';

  @override
  String get playbackSectionTitle => 'Playback';

  @override
  String get playbackSectionSubtitle =>
      'App-wide defaults for new titles. A title\'s own settings take priority. On TV, text fields open the keyboard only with OK.';

  @override
  String get playbackLowMemoryTitle => 'Low memory mode';

  @override
  String get playbackLowMemorySubtitle =>
      'For 2 GB devices: caps streaming at 2 connections, shrinks segment caches and buffers, and disables thumbnails.';

  @override
  String get languageLabel => 'Language';

  @override
  String get themeLabel => 'Appearance';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeLight => 'Light';

  @override
  String get advancedSettings => 'Advanced settings';

  @override
  String get openInNewTab => 'Open in new tab';

  @override
  String get closeTabTooltip => 'Close tab';

  @override
  String get openInBrowser => 'Open in browser';

  @override
  String get browserOpened =>
      'Opened in browser. Local playback is paused; codec support depends on the browser.';

  @override
  String browserOpenFailed(String error) {
    return 'Could not open the browser: $error';
  }

  @override
  String get openExternalPlayer => 'Open in external player';

  @override
  String get externalPlayerOpened =>
      'Opened in external player. Local playback is paused.';

  @override
  String externalPlayerOpenFailed(String error) {
    return 'Could not open external player: $error';
  }

  @override
  String get sharpeningLabel => 'Sharpening';

  @override
  String get frameInterpolationLabel => 'Frame interpolation';

  @override
  String get play => 'Play';

  @override
  String get pause => 'Pause';

  @override
  String get selectNzbAndPlay => 'Select NZB and play';

  @override
  String get selectNzbHint => 'Open a .nzb from the file system';

  @override
  String get searchIndexerCard => 'Search the indexer';

  @override
  String get searchIndexerCardHint => 'Find releases on a Newznab indexer';

  @override
  String get searchTitle => 'Search';

  @override
  String get searchHint => 'Release name…';

  @override
  String get searchTooltip => 'Search';

  @override
  String get searchClearTooltip => 'Clear';

  @override
  String get searchNoResults => 'No results found';

  @override
  String get searchEmptyHint => 'Type a release name to search your indexer.';

  @override
  String searchResultsTotal(int count) {
    return '$count results';
  }

  @override
  String searchDownloadFailed(String error) {
    return 'Could not download the NZB: $error';
  }

  @override
  String get indexerMissingHint =>
      'Set up the indexer URL and API key in settings first.';

  @override
  String get goToIndexerSettings => 'Open settings';

  @override
  String get engineStarting => 'Preparing the local playback engine…';

  @override
  String get engineStartFailed =>
      'The local playback engine could not be started';

  @override
  String get engineStartFailedHint =>
      'Check the engine files and the app installation, then try again.';

  @override
  String get retry => 'Try again';

  @override
  String errorOpenNzb(String error) {
    return 'Could not open the NZB file: $error';
  }

  @override
  String get providerSettingsTooltip => 'Provider settings';

  @override
  String get backTooltip => 'Back';

  @override
  String get providerTitle => 'Provider';

  @override
  String get nntpSectionTitle => 'NNTP connection';

  @override
  String get nntpSectionSubtitle =>
      'Details are stored only in this device\'s secure keychain.';

  @override
  String get serverAddressLabel => 'Server address';

  @override
  String get portLabel => 'Port';

  @override
  String get connectionLimitLabel => 'Connection limit';

  @override
  String get connectionLimitHint => 'Plan limit';

  @override
  String get usernameLabel => 'Username';

  @override
  String get passwordLabel => 'Password';

  @override
  String get passwordShowTooltip => 'Show password';

  @override
  String get passwordHideTooltip => 'Hide password';

  @override
  String get saveSecurelyLabel => 'Save securely';

  @override
  String get savingLabel => 'Saving…';

  @override
  String get settingsSaved => 'Settings saved to secure storage.';

  @override
  String settingsSaveFailed(String error) {
    return 'Could not save: $error';
  }

  @override
  String get secureStorageUnavailable => 'Secure storage could not be accessed';

  @override
  String get connectionLimitWarning =>
      'Setting the connection limit above your provider\'s plan may cause a “too many connections” error.';

  @override
  String get indexerSectionTitle => 'Indexer (Newznab)';

  @override
  String get indexerSectionSubtitle =>
      'Search a Newznab-compatible indexer; the API key is stored in this device\'s secure keychain. Leave the URL empty to disable the indexer.';

  @override
  String get indexerUrlLabel => 'Indexer URL';

  @override
  String get indexerUrlInvalid =>
      'Enter a valid URL starting with http:// or https://';

  @override
  String get indexerApiKeyLabel => 'API key';

  @override
  String get indexerSaveLabel => 'Save indexer';

  @override
  String get indexerTestButton => 'Test connection';

  @override
  String indexerTestSuccess(String name) {
    return 'Connected: $name';
  }

  @override
  String indexerTestFailed(String error) {
    return 'Connection failed: $error';
  }

  @override
  String validationRequired(String field) {
    return '$field is required';
  }

  @override
  String validationIntegerRange(String field, int min, int max) {
    return '$field must be between $min and $max';
  }

  @override
  String get validationHostNoProtocol =>
      'Enter only the server name, without protocol or port';

  @override
  String get validationHostInvalid => 'Enter a valid server name';

  @override
  String get closePlayer => 'Close player';

  @override
  String get fullscreen => 'Fullscreen';

  @override
  String get subtitleControlsTooltip => 'On-screen subtitle controls';

  @override
  String get miniPlayer => 'Mini player';

  @override
  String get exitMiniPlayer => 'Exit mini player';

  @override
  String get previousFrame => 'Previous frame';

  @override
  String get nextFrame => 'Next frame';

  @override
  String get playbackSpeedTooltip => 'Playback speed';

  @override
  String get audioTrack => 'Audio track';

  @override
  String get subtitleTrack => 'Subtitle track';

  @override
  String get muteTooltip => 'Mute';

  @override
  String get unmuteTooltip => 'Unmute';

  @override
  String get loadFromFile => 'Load from file…';

  @override
  String get auto => 'Auto';

  @override
  String get off => 'Off';

  @override
  String get subtitleDecreaseTooltip => 'Decrease subtitle size';

  @override
  String get continueWatching => 'Continue watching';

  @override
  String get videoFitCover => 'Fill screen';

  @override
  String get videoFitContain => 'Fit to screen';

  @override
  String get updateAvailable => 'Update available';

  @override
  String get updateNow => 'Update now';

  @override
  String get updateLater => 'Later';

  @override
  String get updateSkip => 'Skip this version';

  @override
  String get updateDownloading => 'Downloading update…';

  @override
  String get updateOpenPage => 'Open download page';

  @override
  String updateFailed(String error) {
    return 'Update failed: $error';
  }

  @override
  String get historyRemoveTooltip => 'Remove from history';

  @override
  String historyRemaining(String time) {
    return '$time left';
  }

  @override
  String get subtitleColor => 'Subtitle color';

  @override
  String get subtitleIncreaseTooltip => 'Increase subtitle size';

  @override
  String get subtitleMoveUpTooltip => 'Move subtitle up';

  @override
  String get subtitleMoveDownTooltip => 'Move subtitle down';

  @override
  String get subtitleEarlierTooltip => 'Move subtitle 0.1 seconds earlier';

  @override
  String get subtitleLaterTooltip => 'Delay subtitle by 0.1 seconds';

  @override
  String get closeSubtitleControlsTooltip => 'Close subtitle controls';

  @override
  String get smartCanvasAreaLabel => 'Smart Canvas crop area';

  @override
  String get smartCanvasSemanticsHint =>
      'Double-tap to apply. Press Escape to cancel.';

  @override
  String get smartCanvasHintText => 'Double-tap: apply · Esc: cancel';

  @override
  String get cropHandleTopLeft => 'Top-left crop handle';

  @override
  String get cropHandleTopRight => 'Top-right crop handle';

  @override
  String get cropHandleBottomLeft => 'Bottom-left crop handle';

  @override
  String get cropHandleBottomRight => 'Bottom-right crop handle';

  @override
  String get statusPreparing => 'Preparing…';

  @override
  String get engineBadgePreparing => 'Preparing native libmpv…';

  @override
  String get errorProviderSettingsMissing =>
      'Provider settings are incomplete. Enter your details on the settings screen first.';

  @override
  String get statusConnecting =>
      'Connecting and fetching the first segment (learning layout)…';

  @override
  String statusReadingVideoStructure(String filename) {
    return 'Reading video structure: $filename';
  }

  @override
  String get statusPreparingCompressed =>
      'Compressed archive — decoding sequentially, the first open may take a while…';

  @override
  String get repairButton => 'Repair with PAR2';

  @override
  String get repairCancelButton => 'Cancel repair';

  @override
  String get repairPhaseLoading => 'Loading PAR2 index…';

  @override
  String get repairPhaseVerifying =>
      'Verifying slices (full pass over the set)…';

  @override
  String get repairPhaseSolving => 'Solving the recovery matrix…';

  @override
  String get repairPhaseRepairing => 'Rebuilding damaged slices…';

  @override
  String get repairPhaseWriting => 'Writing the repair overlay…';

  @override
  String get repairPhaseDone => 'Repair complete';

  @override
  String repairSuccess(int count) {
    return 'Repair complete: $count slices rebuilt. Reopening…';
  }

  @override
  String get repairClean =>
      'Verification finished — no damage found in this release.';

  @override
  String repairFailed(String error) {
    return 'Repair failed: $error';
  }

  @override
  String statusBuffering(String filename) {
    return 'Buffering: $filename';
  }

  @override
  String statusPlaying(String filename) {
    return 'Playing: $filename';
  }

  @override
  String statusWaitingTracks(String filename) {
    return 'Waiting for video tracks: $filename';
  }

  @override
  String bufferingPercent(String percent) {
    return ' $percent%';
  }

  @override
  String statusStartingVideo(String progress, String filename) {
    return 'Starting video$progress: $filename';
  }

  @override
  String errorStreamStartTimeout(int seconds) {
    return 'The Usenet stream could not start within $seconds seconds. The provider connection, the first segment, or the NZB content may not be responding.';
  }

  @override
  String errorVideoDetectTimeout(int seconds) {
    return 'The video could not be recognized within $seconds seconds. The NZB may contain a multi-part archive/PAR2 instead of a direct video, a segment may be missing, or the stream may be unreadable.';
  }

  @override
  String get engineBadgeDiskCacheOff => 'disk cache off';

  @override
  String get engineBadgeSdrSafePath => 'SDR safe path';

  @override
  String errorControlFailed(String error) {
    return 'Could not apply the control: $error';
  }

  @override
  String errorZoomFailed(String error) {
    return 'Could not apply zoom: $error';
  }

  @override
  String get errorPipUnavailable =>
      'Picture-in-Picture is not available on this platform.';

  @override
  String get fileTypeSubtitles => 'Subtitles';

  @override
  String get fileTypeAudioFiles => 'Audio files';

  @override
  String seekBackSeconds(int seconds) {
    return 'Back $seconds seconds';
  }

  @override
  String seekForwardSeconds(int seconds) {
    return 'Forward $seconds seconds';
  }

  @override
  String get cancelCanvasEditing => 'Cancel canvas editing';

  @override
  String get resetCanvas => 'Reset canvas';

  @override
  String get subtitleControls => 'Subtitle controls';

  @override
  String get loopSetA => 'Set point A';

  @override
  String get loopSetB => 'Set point B';

  @override
  String get loopClear => 'Clear A–B loop';

  @override
  String get tuningMenuItem => 'Video and audio settings…';

  @override
  String get tuningDialogTitle => 'Video and audio';

  @override
  String get closeTooltip => 'Close';

  @override
  String get videoPresetLabel => 'Video preset';

  @override
  String get presetNatural => 'Natural';

  @override
  String get presetCinema => 'Cinema';

  @override
  String get presetVivid => 'Vivid';

  @override
  String get gpuScalingLabel => 'GPU scaling';

  @override
  String get presetLowPower => 'Low power';

  @override
  String get presetBalanced => 'Balanced';

  @override
  String get presetQuality => 'Quality';

  @override
  String get audioPresetLabel => 'Audio preset';

  @override
  String get presetDialogue => 'Dialogue';

  @override
  String get presetNight => 'Night';

  @override
  String get seekStepLabel => 'Seek step';

  @override
  String get periodicInfoLabel => 'Periodic info';

  @override
  String get secondsUnitShort => 's';

  @override
  String get audioSyncLabel => 'Audio sync';

  @override
  String get audioEarlierTooltip => 'Move audio 0.1 s earlier';

  @override
  String get audioLaterTooltip => 'Delay audio by 0.1 s';

  @override
  String get decodingLabel => 'Decoding';

  @override
  String get decodingHardware => 'Hardware';

  @override
  String get decodingSoftware => 'Software';

  @override
  String get compatibilityPlaybackLabel => 'Compatibility playback';

  @override
  String get compatibilityPlaybackHint =>
      'For black or incorrect video. Uses software decoding and SDR, and disables HDR/Dolby Vision output and video/DV filters. CPU use may increase; Dolby Vision colors may be inaccurate.';

  @override
  String get dynamicRangeLabel => 'Dynamic range';

  @override
  String get hdrInfoText =>
      'Only the formats carried by the content can be selected; the others are disabled. When SDR is selected, HDR content is tone-mapped to bt.709 (BT.2390 + peak detect). HDR10+ is disabled because libmpv cannot detect its dynamic metadata; Dolby Vision is supported on profiles that include an HDR10 base layer.';

  @override
  String get doneLabel => 'Done';

  @override
  String get videoPreparing => 'Preparing video…';

  @override
  String get dvReshapeApplying => 'Applying Dolby Vision color correction…';

  @override
  String get dvReshapeActiveHw =>
      'Dolby Vision color correction active (hardware decoding)';

  @override
  String get dvReshapeActiveSw =>
      'Dolby Vision color correction active (software decoding)';

  @override
  String get dvReshapeFailed =>
      'Dolby Vision color correction could not be started on this device. Tap for details.';

  @override
  String get dvReshapeFailedShort =>
      'Dolby Vision color correction could not be started — details in advanced settings.';

  @override
  String get dvReshapeDiagnosticsTitle => 'DV correction diagnostics';

  @override
  String get dvReshapeDiagnosticsEmpty =>
      'No engine log lines were captured for the filter.';

  @override
  String get errFormatNotRecognized =>
      'The media format could not be recognized. The NZB may contain an archive or PAR2 recovery data instead of a direct video.';

  @override
  String get errLocalStreamUnreadable =>
      'The local video stream could not be read. A Usenet segment may be missing or the connection dropped.';

  @override
  String get errDecoderFailed =>
      'The video or audio decoder could not open the stream.';

  @override
  String get errPlayerGeneric => 'The player could not open the stream.';

  @override
  String get errNoMpvDetail => 'libmpv gave no details.';

  @override
  String get errNoEngineDetail => 'The streaming engine gave no details.';

  @override
  String technicalDetail(String detail) {
    return 'Technical detail: $detail';
  }

  @override
  String get errProviderConnectionLimit =>
      'The Usenet provider\'s simultaneous connection limit was reached. Close other active sessions or wait a moment and try again. If it persists, lower the connection count in the app to your plan\'s limit.';

  @override
  String get errAuthFailed =>
      'Usenet authentication failed. Check the username and password in the provider settings.';

  @override
  String get errRarEncrypted =>
      'The RAR archive is encrypted. Password-protected RAR releases are not supported; choose a release packed unencrypted (STORE).';

  @override
  String get err7zPassword =>
      'The 7z archive\'s password is missing or invalid. Choose the NZB that carries the password in its metadata.';

  @override
  String get errArchiveCompressed =>
      'This archive is compressed. Instant playback requires a release packed uncompressed (COPY/STORE, 7z/RAR).';

  @override
  String get errArchiveSolid =>
      'This archive is solid. Random seeking requires a release packed as non-solid STORE.';

  @override
  String get errRar4 =>
      'This RAR archive uses the legacy RAR4 (or older) format. Only RAR5 STORE releases are playable.';

  @override
  String get errSplitArchiveBroken =>
      'The multi-part archive (7z/RAR) is incomplete or corrupt. Choose a complete NZB that includes all volumes and segments.';

  @override
  String get errMissingSegments =>
      'The NZB is incomplete or corrupt: not all required Usenet segments can be found. Choose another, complete NZB for this release.';

  @override
  String get errConnectionFailed =>
      'Could not connect to the Usenet provider. Check your internet connection, the server address, the port and the provider\'s reachability.';

  @override
  String get errNzbUnreadable =>
      'The NZB file could not be read or is corrupt. Choose a valid, complete NZB file.';

  @override
  String get errArchiveNotPlayable =>
      'The archive (7z/RAR) inside the NZB is not playable or its structure is corrupt. Choose a complete STORE release.';

  @override
  String get errNoPlayableMedia =>
      'No supported video stream was found in the NZB. Choose a release with direct media or a supported STORE archive.';

  @override
  String get errStreamStartupGeneric =>
      'The stream could not be started. Check the NZB content and the provider connection.';

  @override
  String get castTooltip => 'Cast to TV';

  @override
  String get castDialogTitle => 'Cast to device';

  @override
  String get castSearching => 'Searching for devices…';

  @override
  String get castNoDevices => 'No cast devices found on your network.';

  @override
  String get castUnavailable => 'Casting is unavailable for this stream';

  @override
  String get castConnecting => 'Connecting…';

  @override
  String castPlayingOn(String device) {
    return 'Playing on $device';
  }

  @override
  String get castDisconnect => 'Disconnect';

  @override
  String castFailed(String error) {
    return 'Casting failed: $error';
  }

  @override
  String get subtitleFont => 'Subtitle font';

  @override
  String get entryPickerTitle => 'Choose what to play';

  @override
  String get entryPickerSubtitle =>
      'This NZB contains multiple videos — pick one to start streaming.';

  @override
  String get entryKindDirect => 'Video';

  @override
  String get entryKindArchive => 'Archive';

  @override
  String entryParts(int count) {
    return '$count parts';
  }

  @override
  String get upNextTitle => 'Up next';

  @override
  String upNextStarting(Object seconds) {
    return 'Starting in ${seconds}s';
  }

  @override
  String get upNextPlayNow => 'Play now';

  @override
  String get upNextFinish => 'Finish episode';

  @override
  String get upNextClearQueue => 'Clear queue';

  @override
  String get entryWatchedTooltip => 'Watched';

  @override
  String get searchHealthGood => 'Good';

  @override
  String get searchHealthRepairable => 'Repairable';

  @override
  String get searchHealthRisky => 'Risky';

  @override
  String get searchHealthMissing => 'Incomplete';

  @override
  String searchHealthSampled(int missing, int sampled) {
    return '$missing of $sampled sampled articles missing';
  }

  @override
  String searchHealthPar2Blocks(int count) {
    return '$count PAR2 recovery blocks available';
  }

  @override
  String get searchHealthNoPar2 => 'No PAR2 repair data in this post';

  @override
  String get searchHealthMissingVolumes =>
      'Some archive volumes are missing from the NZB';

  @override
  String get subtitleSearchTooltip => 'Search subtitles online';

  @override
  String get subtitleSearchTitle => 'OpenSubtitles';

  @override
  String get subtitleSearching => 'Searching…';

  @override
  String get subtitleSearchNoResults => 'No subtitles found for this release.';

  @override
  String get subtitleSearchPickLanguage => 'Pick at least one language.';

  @override
  String get subtitleSearchFailed => 'Subtitle search failed.';

  @override
  String get subtitleSearchMatch => 'Exact file match';

  @override
  String subtitleSearchDownloads(int count) {
    return '$count downloads';
  }

  @override
  String get subtitleSearchMissingSettings =>
      'Add your OpenSubtitles API key in Settings to search subtitles.';

  @override
  String get subtitleSearchClose => 'Close';

  @override
  String get settingsOsSectionTitle => 'OpenSubtitles';

  @override
  String get settingsOsSectionSubtitle =>
      'Optional — brings automatic online subtitle search (OpenSubtitles) to the player. Create a free account and an API key under Profile → API consumers on opensubtitles.com. Signing in raises the daily download limit.';

  @override
  String get settingsOsUrlLabel => 'API base URL';

  @override
  String get settingsOsApiKeyLabel => 'OpenSubtitles API key';

  @override
  String get settingsOsUsernameLabel => 'Username (optional)';

  @override
  String get settingsOsPasswordLabel => 'Password (optional)';

  @override
  String get settingsOsSaveLabel => 'Save subtitle settings';

  @override
  String get saveSearchTooltip => 'Save search';

  @override
  String get removeSavedSearchTooltip => 'Remove saved search';

  @override
  String get searchClearRecentTooltip => 'Clear recent searches';

  @override
  String get searchRecentTitle => 'Recent searches';

  @override
  String get searchSavedTitle => 'Saved searches';

  @override
  String get settingsAccountLabel => 'Account';

  @override
  String get settingsAccountNameLabel => 'Account name';

  @override
  String get settingsAccountNew => '＋ New account…';

  @override
  String get settingsAccountSaveHint =>
      'The account you save becomes the account used for streaming.';

  @override
  String get settingsAccountDeleteTooltip => 'Delete account';

  @override
  String get settingsAccountDeleteTitle => 'Delete account?';

  @override
  String get settingsAccountDeleteBody =>
      'This account will be removed from the list. Other accounts are not affected.';

  @override
  String get settingsAccountDeleteConfirm => 'Delete';

  @override
  String get settingsAccountDeleteCancel => 'Cancel';

  @override
  String get settingsIndexerAccountLabel => 'Indexer';

  @override
  String get settingsIndexerNameLabel => 'Indexer name';

  @override
  String get settingsIndexerNew => '＋ New indexer…';

  @override
  String get settingsIndexerJoinLabel => 'Join searches';

  @override
  String get settingsIndexerJoinHint =>
      'Searches query every enabled indexer in parallel and merge the results.';

  @override
  String get settingsIndexerProxyHint =>
      'Prowlarr / NZBHydra2: add their Newznab-compatible API URL (e.g. http://prowlarr:9696/prowlarr/1/api or http://hydra:5075/api) with the app API key.';

  @override
  String get settingsWebSectionTitle => 'Settings from web (phone / PC)';

  @override
  String get settingsWebSectionSubtitle => 'Start the server only when needed, then open this address in a browser on the same trusted network to edit provider, indexer, subtitle, metadata and HTTP settings without using the TV keyboard. The server stays off until you start it from Settings.';

  @override
  String get settingsWebHint => 'This address contains its own 130-bit access token and changes only when secure storage is cleared. The connection uses unencrypted HTTP: use it only on a trusted local network, and stop the server when finished.';

  @override
  String get settingsWebUnavailable => 'The web settings server is not running on this device.';

  @override
  String get settingsWebRetry => 'Start server';

  @override
  String get settingsWebStop => 'Stop server';

  @override
  String get settingsHttpSectionTitle => 'HTTP requests';

  @override
  String get settingsHttpSectionSubtitle => 'Set an optional custom User-Agent for indexers, Easynews, metadata and updates. OpenSubtitles keeps its required identifier; NNTP is unaffected.';

  @override
  String get settingsHttpUserAgentLabel => 'Custom User-Agent';

  @override
  String get settingsHttpUserAgentHint => 'Blank = default · visible ASCII only · maximum 200 characters';

  @override
  String get settingsHttpSaveLabel => 'Save User-Agent';

  @override
  String get settingsMetadataSectionTitle => 'Metadata (TMDB + OMDb)';

  @override
  String get settingsMetadataSectionSubtitle =>
      'Show posters, ratings and genres on search results. Keys are stored only in this device\'s secure storage.';

  @override
  String get settingsMetadataTmdbLabel => 'TMDB API key';

  @override
  String get settingsMetadataOmdbLabel => 'OMDb API key (optional)';

  @override
  String get settingsMetadataEnabledLabel => 'Enable metadata';

  @override
  String get settingsMetadataSaveLabel => 'Save metadata settings';

  @override
  String get metadataDetailsTooltip => 'Details';

  @override
  String get metadataOverviewTitle => 'Overview';

  @override
  String get metadataDirectorLabel => 'Director';

  @override
  String get metadataCastLabel => 'Cast';

  @override
  String get metadataRuntimeLabel => 'Runtime';

  @override
  String get metadataMinutesShort => 'min';

  @override
  String get catalogTitle => 'Catalog';

  @override
  String get catalogCardTitle => 'Catalog';

  @override
  String get catalogCardHint =>
      'Browse TMDB, track movies and series, and jump straight into an indexer search.';

  @override
  String get catalogMoviesTab => 'Movies';

  @override
  String get catalogSeriesTab => 'Series';

  @override
  String get catalogLibraryTab => 'Library';

  @override
  String get catalogSearchHint => 'Search TMDB…';

  @override
  String get catalogNeedsKey =>
      'Add a TMDB API key in Settings to browse the catalog.';

  @override
  String get catalogOpenSettings => 'Open settings';

  @override
  String get catalogEmpty => 'Nothing to show here.';

  @override
  String get catalogShelfTrending => 'Trending this week';

  @override
  String get catalogShelfPopular => 'Popular';

  @override
  String get catalogShelfTopRated => 'Top rated';

  @override
  String get catalogShelfNowPlaying => 'In theatres';

  @override
  String get catalogShelfUpcoming => 'Upcoming';

  @override
  String get catalogShelfAiringToday => 'Airing today';

  @override
  String get catalogShelfOnTheAir => 'On the air';

  @override
  String get catalogSearchIndexerTooltip => 'Search the indexer';

  @override
  String get catalogTrackLabel => 'Track';

  @override
  String get catalogUntrackLabel => 'Untrack';

  @override
  String get catalogWatchedLabel => 'Watched';

  @override
  String get catalogUnwatchedLabel => 'Not watched';

  @override
  String get catalogSeasonsTitle => 'Seasons';

  @override
  String get catalogOriginalTitleLabel => 'Original title';

  @override
  String get catalogLibraryEmpty =>
      'Nothing tracked yet. Open a movie or series and tap Track.';

  @override
  String get catalogRemoveTooltip => 'Remove from library';

  @override
  String catalogWatchedEpisodesCount(int count) {
    return '$count episodes watched';
  }

  @override
  String catalogEpisodesCount(int count) {
    return '$count episodes';
  }

  @override
  String get catalogTrailerLabel => 'Trailer';

  @override
  String get catalogCastTitle => 'Cast';

  @override
  String get catalogTrailerLoading => 'Preparing trailer…';

  @override
  String get catalogTrailerUnavailable => 'Trailer could not be played here.';

  @override
  String get catalogOpenInBrowser => 'Open in browser';

  @override
  String get libraryCardTitle => 'My NZB library';

  @override
  String get libraryCardHint => 'Your NZBs with posters';

  @override
  String get libraryImport => 'Import NZBs';

  @override
  String get libraryAddFolder => 'Add folder';

  @override
  String get libraryRefresh => 'Refresh';

  @override
  String get libraryEmpty => 'Your NZB library is empty';

  @override
  String get libraryEmptyHint =>
      'Import .nzb files (with their .manifest.json if you have them) to see them here.';

  @override
  String get libraryPostersHint =>
      'Add a TMDB API key in Settings to show posters.';

  @override
  String get libraryRemove => 'Remove';

  @override
  String get libraryRemoveFolder => 'Stop scanning this folder';

  @override
  String libraryImported(String count) {
    return 'NZBs imported: $count';
  }

  @override
  String get libraryMovies => 'Movies';

  @override
  String get librarySeries => 'Series';

  @override
  String get libraryTabEmpty => 'Nothing here yet';

  @override
  String libraryEpisodes(String count) {
    return '$count episodes';
  }

  @override
  String librarySeason(String season) {
    return 'Season $season';
  }
}

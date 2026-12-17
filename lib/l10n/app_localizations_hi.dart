// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

  @override
  String get appTitle => 'Zanzibarr';

  @override
  String get settingsTitle => 'सेटिंग्स';

  @override
  String get appSectionTitle => 'ऐप्लिकेशन';

  @override
  String get appSectionSubtitle =>
      'भाषा और रूप-रंग की प्राथमिकताएँ इस डिवाइस पर सहेजी जाती हैं।';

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
  String get languageLabel => 'भाषा';

  @override
  String get themeLabel => 'थीम';

  @override
  String get themeDark => 'डार्क';

  @override
  String get themeLight => 'लाइट';

  @override
  String get advancedSettings => 'उन्नत सेटिंग्स';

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
  String get play => 'चलाएँ';

  @override
  String get pause => 'रोकें';

  @override
  String get selectNzbAndPlay => 'NZB चुनें और चलाएँ';

  @override
  String get selectNzbHint => 'फ़ाइल सिस्टम से .nzb खोलें';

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
  String get engineStarting => 'लोकल प्लेबैक इंजन तैयार हो रहा है…';

  @override
  String get engineStartFailed => 'लोकल प्लेबैक इंजन शुरू नहीं हो सका';

  @override
  String get engineStartFailedHint =>
      'इंजन फ़ाइलें और ऐप इंस्टॉलेशन जाँचें, फिर दोबारा कोशिश करें।';

  @override
  String get retry => 'फिर कोशिश करें';

  @override
  String errorOpenNzb(String error) {
    return 'NZB फ़ाइल नहीं खोली जा सकी: $error';
  }

  @override
  String get providerSettingsTooltip => 'प्रोवाइडर सेटिंग्स';

  @override
  String get backTooltip => 'वापस';

  @override
  String get providerTitle => 'प्रोवाइडर';

  @override
  String get nntpSectionTitle => 'NNTP कनेक्शन';

  @override
  String get nntpSectionSubtitle =>
      'विवरण केवल इस डिवाइस के सुरक्षित कीचेन में सहेजे जाते हैं।';

  @override
  String get serverAddressLabel => 'सर्वर का पता';

  @override
  String get portLabel => 'पोर्ट';

  @override
  String get connectionLimitLabel => 'कनेक्शन सीमा';

  @override
  String get connectionLimitHint => 'प्लान सीमा';

  @override
  String get usernameLabel => 'उपयोगकर्ता नाम';

  @override
  String get passwordLabel => 'पासवर्ड';

  @override
  String get passwordShowTooltip => 'पासवर्ड दिखाएँ';

  @override
  String get passwordHideTooltip => 'पासवर्ड छिपाएँ';

  @override
  String get saveSecurelyLabel => 'सुरक्षित रूप से सहेजें';

  @override
  String get savingLabel => 'सहेजा जा रहा है…';

  @override
  String get settingsSaved => 'सेटिंग्स सुरक्षित स्टोरेज में सहेजी गईं।';

  @override
  String settingsSaveFailed(String error) {
    return 'सहेजा नहीं जा सका: $error';
  }

  @override
  String get secureStorageUnavailable =>
      'सुरक्षित स्टोरेज तक पहुँचा नहीं जा सका';

  @override
  String get connectionLimitWarning =>
      'कनेक्शन सीमा को प्रोवाइडर के प्लान से अधिक रखने पर “बहुत अधिक कनेक्शन” त्रुटि हो सकती है।';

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
    return '$field आवश्यक है';
  }

  @override
  String validationIntegerRange(String field, int min, int max) {
    return '$field, $min और $max के बीच होना चाहिए';
  }

  @override
  String get validationHostNoProtocol =>
      'केवल सर्वर का नाम दर्ज करें, प्रोटोकॉल या पोर्ट के बिना';

  @override
  String get validationHostInvalid => 'मान्य सर्वर नाम दर्ज करें';

  @override
  String get closePlayer => 'प्लेयर बंद करें';

  @override
  String get fullscreen => 'फ़ुल स्क्रीन';

  @override
  String get subtitleControlsTooltip => 'स्क्रीन पर सबटाइटल नियंत्रण';

  @override
  String get miniPlayer => 'मिनी प्लेयर';

  @override
  String get exitMiniPlayer => 'मिनी प्लेयर से बाहर निकलें';

  @override
  String get previousFrame => 'पिछला फ़्रेम';

  @override
  String get nextFrame => 'अगला फ़्रेम';

  @override
  String get playbackSpeedTooltip => 'प्लेबैक गति';

  @override
  String get audioTrack => 'ऑडियो ट्रैक';

  @override
  String get subtitleTrack => 'सबटाइटल ट्रैक';

  @override
  String get muteTooltip => 'म्यूट';

  @override
  String get unmuteTooltip => 'अनम्यूट';

  @override
  String get loadFromFile => 'फ़ाइल से लोड करें…';

  @override
  String get auto => 'ऑटो';

  @override
  String get off => 'बंद';

  @override
  String get subtitleDecreaseTooltip => 'सबटाइटल आकार घटाएँ';

  @override
  String get continueWatching => 'देखना जारी रखें';

  @override
  String get videoFitCover => 'स्क्रीन भरें';

  @override
  String get videoFitContain => 'स्क्रीन में समायोजित करें';

  @override
  String get updateAvailable => 'अपडेट उपलब्ध है';

  @override
  String get updateNow => 'अभी अपडेट करें';

  @override
  String get updateLater => 'बाद में';

  @override
  String get updateSkip => 'इस संस्करण को छोड़ें';

  @override
  String get updateDownloading => 'अपडेट डाउनलोड हो रहा है…';

  @override
  String get updateOpenPage => 'डाउनलोड पृष्ठ खोलें';

  @override
  String updateFailed(String error) {
    return 'अपडेट विफल: $error';
  }

  @override
  String get historyRemoveTooltip => 'इतिहास से हटाएँ';

  @override
  String historyRemaining(String time) {
    return '$time शेष';
  }

  @override
  String get subtitleColor => 'उपशीर्षक रंग';

  @override
  String get subtitleIncreaseTooltip => 'सबटाइटल आकार बढ़ाएँ';

  @override
  String get subtitleMoveUpTooltip => 'सबटाइटल ऊपर ले जाएँ';

  @override
  String get subtitleMoveDownTooltip => 'सबटाइटल नीचे ले जाएँ';

  @override
  String get subtitleEarlierTooltip => 'सबटाइटल को 0.1 सेकंड पहले करें';

  @override
  String get subtitleLaterTooltip => 'सबटाइटल को 0.1 सेकंड देर से करें';

  @override
  String get closeSubtitleControlsTooltip => 'सबटाइटल नियंत्रण बंद करें';

  @override
  String get smartCanvasAreaLabel => 'Smart Canvas क्रॉप क्षेत्र';

  @override
  String get smartCanvasSemanticsHint =>
      'लागू करने के लिए डबल-टैप करें। रद्द करने के लिए Escape दबाएँ।';

  @override
  String get smartCanvasHintText => 'डबल-टैप: लागू करें · Esc: रद्द करें';

  @override
  String get cropHandleTopLeft => 'ऊपर-बायाँ क्रॉप हैंडल';

  @override
  String get cropHandleTopRight => 'ऊपर-दायाँ क्रॉप हैंडल';

  @override
  String get cropHandleBottomLeft => 'नीचे-बायाँ क्रॉप हैंडल';

  @override
  String get cropHandleBottomRight => 'नीचे-दायाँ क्रॉप हैंडल';

  @override
  String get statusPreparing => 'तैयार हो रहा है…';

  @override
  String get engineBadgePreparing => 'नेटिव libmpv तैयार हो रहा है…';

  @override
  String get errorProviderSettingsMissing =>
      'प्रोवाइडर सेटिंग्स अधूरी हैं। पहले सेटिंग स्क्रीन पर अपना विवरण दर्ज करें।';

  @override
  String get statusConnecting =>
      'कनेक्ट हो रहा है और पहला सेगमेंट लाया जा रहा है (लेआउट सीखा जा रहा है)…';

  @override
  String statusReadingVideoStructure(String filename) {
    return 'वीडियो संरचना पढ़ी जा रही है: $filename';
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
    return 'बफ़र हो रहा है: $filename';
  }

  @override
  String statusPlaying(String filename) {
    return 'चल रहा है: $filename';
  }

  @override
  String statusWaitingTracks(String filename) {
    return 'वीडियो ट्रैक की प्रतीक्षा: $filename';
  }

  @override
  String bufferingPercent(String percent) {
    return ' $percent%';
  }

  @override
  String statusStartingVideo(String progress, String filename) {
    return 'वीडियो शुरू हो रहा है$progress: $filename';
  }

  @override
  String errorStreamStartTimeout(int seconds) {
    return 'Usenet स्ट्रीम $seconds सेकंड में शुरू नहीं हो सकी। प्रोवाइडर कनेक्शन, पहला सेगमेंट या NZB सामग्री जवाब नहीं दे रही हो सकती है।';
  }

  @override
  String errorVideoDetectTimeout(int seconds) {
    return 'वीडियो $seconds सेकंड में पहचाना नहीं जा सका। NZB में सीधे वीडियो के बजाय मल्टी-पार्ट आर्काइव/PAR2 हो सकता है, कोई सेगमेंट गायब हो सकता है, या स्ट्रीम पठनीय नहीं हो सकती है।';
  }

  @override
  String get engineBadgeDiskCacheOff => 'डिस्क कैश बंद';

  @override
  String get engineBadgeSdrSafePath => 'SDR सुरक्षित पथ';

  @override
  String errorControlFailed(String error) {
    return 'नियंत्रण लागू नहीं किया जा सका: $error';
  }

  @override
  String errorZoomFailed(String error) {
    return 'ज़ूम लागू नहीं किया जा सका: $error';
  }

  @override
  String get errorPipUnavailable =>
      'इस प्लेटफ़ॉर्म पर Picture-in-Picture उपलब्ध नहीं है।';

  @override
  String get fileTypeSubtitles => 'सबटाइटल';

  @override
  String get fileTypeAudioFiles => 'ऑडियो फ़ाइलें';

  @override
  String seekBackSeconds(int seconds) {
    return '$seconds सेकंड पीछे';
  }

  @override
  String seekForwardSeconds(int seconds) {
    return '$seconds सेकंड आगे';
  }

  @override
  String get cancelCanvasEditing => 'कैनवास एडिटिंग रद्द करें';

  @override
  String get resetCanvas => 'कैनवास रीसेट करें';

  @override
  String get subtitleControls => 'सबटाइटल नियंत्रण';

  @override
  String get loopSetA => 'बिंदु A सेट करें';

  @override
  String get loopSetB => 'बिंदु B सेट करें';

  @override
  String get loopClear => 'A–B लूप हटाएँ';

  @override
  String get tuningMenuItem => 'वीडियो और ऑडियो सेटिंग्स…';

  @override
  String get tuningDialogTitle => 'वीडियो और ऑडियो';

  @override
  String get closeTooltip => 'बंद करें';

  @override
  String get videoPresetLabel => 'वीडियो प्रीसेट';

  @override
  String get presetNatural => 'प्राकृतिक';

  @override
  String get presetCinema => 'सिनेमा';

  @override
  String get presetVivid => 'विविड';

  @override
  String get gpuScalingLabel => 'GPU स्केलिंग';

  @override
  String get presetLowPower => 'कम पावर';

  @override
  String get presetBalanced => 'संतुलित';

  @override
  String get presetQuality => 'क्वालिटी';

  @override
  String get audioPresetLabel => 'ऑडियो प्रीसेट';

  @override
  String get presetDialogue => 'संवाद';

  @override
  String get presetNight => 'नाइट';

  @override
  String get seekStepLabel => 'सीक स्टेप';

  @override
  String get periodicInfoLabel => 'आवधिक जानकारी';

  @override
  String get secondsUnitShort => 'सेकंड';

  @override
  String get audioSyncLabel => 'ऑडियो सिंक';

  @override
  String get audioEarlierTooltip => 'ऑडियो को 0.1 सेकंड पहले करें';

  @override
  String get audioLaterTooltip => 'ऑडियो को 0.1 सेकंड देर से करें';

  @override
  String get decodingLabel => 'डिकोडिंग';

  @override
  String get decodingHardware => 'हार्डवेयर';

  @override
  String get decodingSoftware => 'सॉफ़्टवेयर';

  @override
  String get compatibilityPlaybackLabel => 'Compatibility playback';

  @override
  String get compatibilityPlaybackHint =>
      'For black or incorrect video. Uses software decoding and SDR, and disables HDR/Dolby Vision output and video/DV filters. CPU use may increase; Dolby Vision colors may be inaccurate.';

  @override
  String get dynamicRangeLabel => 'डायनामिक रेंज';

  @override
  String get hdrInfoText =>
      'केवल वही फ़ॉर्मैट चुने जा सकते हैं जो कंटेंट में मौजूद हैं; बाकी अक्षम रहते हैं। SDR चुनने पर HDR कंटेंट को bt.709 पर टोन-मैप किया जाता है (BT.2390 + पीक डिटेक्ट)। HDR10+ अक्षम है क्योंकि libmpv उसका डायनामिक मेटाडेटा पहचान नहीं सकता; Dolby Vision उन प्रोफ़ाइलों पर समर्थित है जिनमें HDR10 बेस लेयर होती है।';

  @override
  String get doneLabel => 'हो गया';

  @override
  String get videoPreparing => 'वीडियो तैयार हो रहा है…';

  @override
  String get dvReshapeApplying => 'Dolby Vision रंग सुधार लागू किया जा रहा है…';

  @override
  String get dvReshapeActiveHw =>
      'Dolby Vision रंग सुधार सक्रिय (हार्डवेयर डिकोडिंग)';

  @override
  String get dvReshapeActiveSw =>
      'Dolby Vision रंग सुधार सक्रिय (सॉफ़्टवेयर डिकोडिंग)';

  @override
  String get dvReshapeFailed =>
      'इस डिवाइस पर Dolby Vision रंग सुधार शुरू नहीं हो सका। विवरण के लिए टैप करें।';

  @override
  String get dvReshapeFailedShort =>
      'Dolby Vision रंग सुधार शुरू नहीं हो सका — विवरण उन्नत सेटिंग्स में है।';

  @override
  String get dvReshapeDiagnosticsTitle => 'DV सुधार निदान';

  @override
  String get dvReshapeDiagnosticsEmpty =>
      'फ़िल्टर के लिए कोई इंजन लॉग पंक्ति कैप्चर नहीं हुई।';

  @override
  String get errFormatNotRecognized =>
      'मीडिया फ़ॉर्मैट पहचाना नहीं जा सका। हो सकता है NZB में सीधा वीडियो के बजाय कोई आर्काइव या PAR2 रिकवरी डेटा हो।';

  @override
  String get errLocalStreamUnreadable =>
      'लोकल वीडियो स्ट्रीम नहीं पढ़ी जा सकी। हो सकता है कोई Usenet सेगमेंट गायब हो या कनेक्शन टूट गया हो।';

  @override
  String get errDecoderFailed => 'वीडियो या ऑडियो डिकोडर स्ट्रीम नहीं खोल सका।';

  @override
  String get errPlayerGeneric => 'प्लेयर स्ट्रीम नहीं खोल सका।';

  @override
  String get errNoMpvDetail => 'libmpv ने कोई विवरण नहीं दिया।';

  @override
  String get errNoEngineDetail => 'स्ट्रीमिंग इंजन ने कोई विवरण नहीं दिया।';

  @override
  String technicalDetail(String detail) {
    return 'तकनीकी विवरण: $detail';
  }

  @override
  String get errProviderConnectionLimit =>
      'Usenet प्रदाता की एक साथ कनेक्शन सीमा पहुँच गई। अन्य सक्रिय सत्र बंद करें या थोड़ी देर बाद फिर कोशिश करें। समस्या बनी रहे तो ऐप में कनेक्शन संख्या अपने प्लान की सीमा तक घटाएँ।';

  @override
  String get errAuthFailed =>
      'Usenet प्रमाणीकरण असफल। प्रदाता सेटिंग्स में उपयोगकर्ता नाम और पासवर्ड जाँचें।';

  @override
  String get errRarEncrypted =>
      'RAR आर्काइव एन्क्रिप्टेड है। पासवर्ड-संरक्षित RAR रिलीज़ समर्थित नहीं हैं; बिना एन्क्रिप्शन पैक किया गया रिलीज़ (STORE) चुनें।';

  @override
  String get err7zPassword =>
      '7z आर्काइव का पासवर्ड गायब है या अमान्य है। वह NZB चुनें जो अपने मेटाडेटा में पासवर्ड रखता है।';

  @override
  String get errArchiveCompressed =>
      'यह आर्काइव संपीड़ित है। तुरंत चलाने के लिए बिना संपीड़न (COPY/STORE, 7z/RAR) पैक किया गया रिलीज़ चाहिए।';

  @override
  String get errArchiveSolid =>
      'यह आर्काइव सॉलिड संरचना का है। यादृच्छिक सीक के लिए non-solid STORE में पैक किया गया रिलीज़ चाहिए।';

  @override
  String get errRar4 =>
      'यह RAR आर्काइव पुराना (RAR4 या पहले) फ़ॉर्मैट है। केवल RAR5 STORE रिलीज़ ही चलाए जा सकते हैं।';

  @override
  String get errSplitArchiveBroken =>
      'मल्टी-पार्ट आर्काइव (7z/RAR) अधूरा या दूषित है। सभी वॉल्यूम और सेगमेंट वाला पूरा NZB चुनें।';

  @override
  String get errMissingSegments =>
      'NZB अधूरा या दूषित है: ज़रूरी Usenet सेगमेंट नहीं मिल पा रहे। इस रिलीज़ के लिए कोई और पूरा NZB चुनें।';

  @override
  String get errConnectionFailed =>
      'Usenet प्रदाता से कनेक्ट नहीं हो सका। अपना इंटरनेट कनेक्शन, सर्वर पता, पोर्ट और प्रदाता की पहुँच जाँचें।';

  @override
  String get errNzbUnreadable =>
      'NZB फ़ाइल नहीं पढ़ी जा सकी या दूषित है। कोई मान्य, पूरी NZB फ़ाइल चुनें।';

  @override
  String get errArchiveNotPlayable =>
      'NZB के अंदर का आर्काइव (7z/RAR) चलाने योग्य नहीं है या उसकी संरचना दूषित है। कोई पूरा STORE रिलीज़ चुनें।';

  @override
  String get errNoPlayableMedia =>
      'NZB में कोई समर्थित वीडियो स्ट्रीम नहीं मिली। सीधे मीडिया या समर्थित STORE आर्काइव वाला रिलीज़ चुनें।';

  @override
  String get errStreamStartupGeneric =>
      'स्ट्रीम शुरू नहीं हो सकी। NZB सामग्री और प्रदाता कनेक्शन जाँचें।';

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

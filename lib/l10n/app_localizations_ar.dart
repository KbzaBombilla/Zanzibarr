// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'Zanzibarr';

  @override
  String get settingsTitle => 'الإعدادات';

  @override
  String get appSectionTitle => 'التطبيق';

  @override
  String get appSectionSubtitle =>
      'تُحفَظ تفضيلات اللغة والمظهر على هذا الجهاز.';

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
  String get languageLabel => 'اللغة';

  @override
  String get themeLabel => 'المظهر';

  @override
  String get themeDark => 'داكن';

  @override
  String get themeLight => 'فاتح';

  @override
  String get advancedSettings => 'إعدادات متقدمة';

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
  String get play => 'تشغيل';

  @override
  String get pause => 'إيقاف مؤقت';

  @override
  String get selectNzbAndPlay => 'اختر NZB وشغّل';

  @override
  String get selectNzbHint => 'افتح ملف .nzb من نظام الملفات';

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
  String get engineStarting => 'جارٍ تجهيز محرك التشغيل المحلي…';

  @override
  String get engineStartFailed => 'تعذّر تشغيل محرك التشغيل المحلي';

  @override
  String get engineStartFailedHint =>
      'تحقّق من ملفات المحرك وتثبيت التطبيق، ثم حاول مرة أخرى.';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String errorOpenNzb(String error) {
    return 'تعذّر فتح ملف NZB: $error';
  }

  @override
  String get providerSettingsTooltip => 'إعدادات المزوّد';

  @override
  String get backTooltip => 'رجوع';

  @override
  String get providerTitle => 'المزوّد';

  @override
  String get nntpSectionTitle => 'اتصال NNTP';

  @override
  String get nntpSectionSubtitle =>
      'تُحفَظ التفاصيل فقط في سلسلة المفاتيح الآمنة لهذا الجهاز.';

  @override
  String get serverAddressLabel => 'عنوان الخادم';

  @override
  String get portLabel => 'المنفذ';

  @override
  String get connectionLimitLabel => 'حد الاتصالات';

  @override
  String get connectionLimitHint => 'حد الخطة';

  @override
  String get usernameLabel => 'اسم المستخدم';

  @override
  String get passwordLabel => 'كلمة المرور';

  @override
  String get passwordShowTooltip => 'إظهار كلمة المرور';

  @override
  String get passwordHideTooltip => 'إخفاء كلمة المرور';

  @override
  String get saveSecurelyLabel => 'حفظ بأمان';

  @override
  String get savingLabel => 'جارٍ الحفظ…';

  @override
  String get settingsSaved => 'تم حفظ الإعدادات في التخزين الآمن.';

  @override
  String settingsSaveFailed(String error) {
    return 'تعذّر الحفظ: $error';
  }

  @override
  String get secureStorageUnavailable => 'تعذّر الوصول إلى التخزين الآمن';

  @override
  String get connectionLimitWarning =>
      'قد يؤدي ضبط حد الاتصالات فوق خطة مزوّدك إلى خطأ «عدد كبير جدًا من الاتصالات».';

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
    return '$field مطلوب';
  }

  @override
  String validationIntegerRange(String field, int min, int max) {
    return 'يجب أن يكون $field بين $min و$max';
  }

  @override
  String get validationHostNoProtocol =>
      'أدخل اسم الخادم فقط، دون بروتوكول أو منفذ';

  @override
  String get validationHostInvalid => 'أدخل اسم خادم صالحًا';

  @override
  String get closePlayer => 'إغلاق المشغّل';

  @override
  String get fullscreen => 'ملء الشاشة';

  @override
  String get subtitleControlsTooltip => 'أدوات الترجمة على الشاشة';

  @override
  String get miniPlayer => 'المشغّل المصغّر';

  @override
  String get exitMiniPlayer => 'الخروج من المشغّل المصغّر';

  @override
  String get previousFrame => 'الإطار السابق';

  @override
  String get nextFrame => 'الإطار التالي';

  @override
  String get playbackSpeedTooltip => 'سرعة التشغيل';

  @override
  String get audioTrack => 'المسار الصوتي';

  @override
  String get subtitleTrack => 'مسار الترجمة';

  @override
  String get muteTooltip => 'كتم الصوت';

  @override
  String get unmuteTooltip => 'إلغاء كتم الصوت';

  @override
  String get loadFromFile => 'تحميل من ملف…';

  @override
  String get auto => 'تلقائي';

  @override
  String get off => 'إيقاف';

  @override
  String get subtitleDecreaseTooltip => 'تصغير حجم الترجمة';

  @override
  String get continueWatching => 'متابعة المشاهدة';

  @override
  String get videoFitCover => 'ملء الشاشة';

  @override
  String get videoFitContain => 'ملاءمة الشاشة';

  @override
  String get updateAvailable => 'تحديث متاح';

  @override
  String get updateNow => 'حدّث الآن';

  @override
  String get updateLater => 'لاحقاً';

  @override
  String get updateSkip => 'تخطى هذا الإصدار';

  @override
  String get updateDownloading => 'جارٍ تنزيل التحديث…';

  @override
  String get updateOpenPage => 'فتح صفحة التنزيل';

  @override
  String updateFailed(String error) {
    return 'فشل التحديث: $error';
  }

  @override
  String get historyRemoveTooltip => 'إزالة من السجل';

  @override
  String historyRemaining(String time) {
    return 'متبقٍ $time';
  }

  @override
  String get subtitleColor => 'لون الترجمة';

  @override
  String get subtitleIncreaseTooltip => 'تكبير حجم الترجمة';

  @override
  String get subtitleMoveUpTooltip => 'تحريك الترجمة لأعلى';

  @override
  String get subtitleMoveDownTooltip => 'تحريك الترجمة لأسفل';

  @override
  String get subtitleEarlierTooltip => 'تقديم الترجمة 0.1 ثانية';

  @override
  String get subtitleLaterTooltip => 'تأخير الترجمة 0.1 ثانية';

  @override
  String get closeSubtitleControlsTooltip => 'إغلاق أدوات الترجمة';

  @override
  String get smartCanvasAreaLabel => 'منطقة اقتصاص Smart Canvas';

  @override
  String get smartCanvasSemanticsHint =>
      'انقر نقرًا مزدوجًا للتطبيق. اضغط Escape للإلغاء.';

  @override
  String get smartCanvasHintText => 'نقر مزدوج: تطبيق · Esc: إلغاء';

  @override
  String get cropHandleTopLeft => 'مقبض الاقتصاص العلوي الأيسر';

  @override
  String get cropHandleTopRight => 'مقبض الاقتصاص العلوي الأيمن';

  @override
  String get cropHandleBottomLeft => 'مقبض الاقتصاص السفلي الأيسر';

  @override
  String get cropHandleBottomRight => 'مقبض الاقتصاص السفلي الأيمن';

  @override
  String get statusPreparing => 'جارٍ التجهيز…';

  @override
  String get engineBadgePreparing => 'جارٍ تجهيز libmpv الأصلي…';

  @override
  String get errorProviderSettingsMissing =>
      'إعدادات المزوّد غير مكتملة. أدخل بياناتك في شاشة الإعدادات أولًا.';

  @override
  String get statusConnecting =>
      'جارٍ الاتصال وجلب المقطع الأول (تعلّم البنية)…';

  @override
  String statusReadingVideoStructure(String filename) {
    return 'جارٍ قراءة بنية الفيديو: $filename';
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
    return 'جارٍ التخزين المؤقت: $filename';
  }

  @override
  String statusPlaying(String filename) {
    return 'قيد التشغيل: $filename';
  }

  @override
  String statusWaitingTracks(String filename) {
    return 'في انتظار مسارات الفيديو: $filename';
  }

  @override
  String bufferingPercent(String percent) {
    return ' $percent%';
  }

  @override
  String statusStartingVideo(String progress, String filename) {
    return 'جارٍ بدء الفيديو$progress: $filename';
  }

  @override
  String errorStreamStartTimeout(int seconds) {
    return 'تعذّر بدء بث Usenet خلال $seconds ثانية. قد لا يستجيب اتصال المزوّد أو المقطع الأول أو محتوى NZB.';
  }

  @override
  String errorVideoDetectTimeout(int seconds) {
    return 'تعذّر التعرّف على الفيديو خلال $seconds ثانية. قد يحتوي NZB على أرشيف متعدد الأجزاء/PAR2 بدلًا من فيديو مباشر، أو قد يكون أحد المقاطع مفقودًا، أو قد يكون البث غير قابل للقراءة.';
  }

  @override
  String get engineBadgeDiskCacheOff => 'ذاكرة التخزين المؤقت للقرص متوقفة';

  @override
  String get engineBadgeSdrSafePath => 'مسار SDR الآمن';

  @override
  String errorControlFailed(String error) {
    return 'تعذّر تطبيق عنصر التحكم: $error';
  }

  @override
  String errorZoomFailed(String error) {
    return 'تعذّر تطبيق التكبير: $error';
  }

  @override
  String get errorPipUnavailable => 'ميزة PiP غير متوفرة على هذه المنصة.';

  @override
  String get fileTypeSubtitles => 'ترجمات';

  @override
  String get fileTypeAudioFiles => 'ملفات صوتية';

  @override
  String seekBackSeconds(int seconds) {
    return 'رجوع $seconds ثانية';
  }

  @override
  String seekForwardSeconds(int seconds) {
    return 'تقديم $seconds ثانية';
  }

  @override
  String get cancelCanvasEditing => 'إلغاء تحرير اللوحة';

  @override
  String get resetCanvas => 'إعادة تعيين اللوحة';

  @override
  String get subtitleControls => 'أدوات الترجمة';

  @override
  String get loopSetA => 'تعيين النقطة A';

  @override
  String get loopSetB => 'تعيين النقطة B';

  @override
  String get loopClear => 'مسح حلقة A–B';

  @override
  String get tuningMenuItem => 'إعدادات الفيديو والصوت…';

  @override
  String get tuningDialogTitle => 'الفيديو والصوت';

  @override
  String get closeTooltip => 'إغلاق';

  @override
  String get videoPresetLabel => 'إعداد الفيديو المسبق';

  @override
  String get presetNatural => 'طبيعي';

  @override
  String get presetCinema => 'سينمائي';

  @override
  String get presetVivid => 'نابض';

  @override
  String get gpuScalingLabel => 'تحجيم GPU';

  @override
  String get presetLowPower => 'طاقة منخفضة';

  @override
  String get presetBalanced => 'متوازن';

  @override
  String get presetQuality => 'جودة';

  @override
  String get audioPresetLabel => 'إعداد الصوت المسبق';

  @override
  String get presetDialogue => 'حوار';

  @override
  String get presetNight => 'ليلي';

  @override
  String get seekStepLabel => 'خطوة التنقل';

  @override
  String get periodicInfoLabel => 'معلومات دورية';

  @override
  String get secondsUnitShort => 'ث';

  @override
  String get audioSyncLabel => 'مزامنة الصوت';

  @override
  String get audioEarlierTooltip => 'تقديم الصوت 0.1 ثانية';

  @override
  String get audioLaterTooltip => 'تأخير الصوت 0.1 ثانية';

  @override
  String get decodingLabel => 'فك الترميز';

  @override
  String get decodingHardware => 'عتاد';

  @override
  String get decodingSoftware => 'برمجي';

  @override
  String get compatibilityPlaybackLabel => 'Compatibility playback';

  @override
  String get compatibilityPlaybackHint =>
      'For black or incorrect video. Uses software decoding and SDR, and disables HDR/Dolby Vision output and video/DV filters. CPU use may increase; Dolby Vision colors may be inaccurate.';

  @override
  String get dynamicRangeLabel => 'النطاق الديناميكي';

  @override
  String get hdrInfoText =>
      'يمكن اختيار الصيغ التي يحملها المحتوى فقط؛ أما الأخرى فهي معطّلة. عند اختيار SDR، يُعاد تعيين ألوان محتوى HDR إلى bt.709 (BT.2390 + كشف الذروة). HDR10+ معطّل لأن libmpv لا يستطيع اكتشاف بياناته الوصفية الديناميكية؛ أما Dolby Vision فمدعوم على الملفات التعريفية التي تتضمن طبقة أساس HDR10.';

  @override
  String get doneLabel => 'تم';

  @override
  String get videoPreparing => 'جارٍ تجهيز الفيديو…';

  @override
  String get dvReshapeApplying => 'جارٍ تطبيق تصحيح ألوان Dolby Vision…';

  @override
  String get dvReshapeActiveHw =>
      'تصحيح ألوان Dolby Vision مفعّل (فك ترميز بالأجهزة)';

  @override
  String get dvReshapeActiveSw =>
      'تصحيح ألوان Dolby Vision مفعّل (فك ترميز بالبرمجيات)';

  @override
  String get dvReshapeFailed =>
      'تعذّر بدء تصحيح ألوان Dolby Vision على هذا الجهاز. اضغط للاطلاع على التفاصيل.';

  @override
  String get dvReshapeFailedShort =>
      'تعذّر بدء تصحيح ألوان Dolby Vision — التفاصيل في الإعدادات المتقدمة.';

  @override
  String get dvReshapeDiagnosticsTitle => 'تشخيص تصحيح DV';

  @override
  String get dvReshapeDiagnosticsEmpty =>
      'لم يتم التقاط أي سطور من سجل المحرك للمرشح.';

  @override
  String get errFormatNotRecognized =>
      'تعذّر التعرف على تنسيق الوسائط. قد يحتوي ملف NZB على أرشيف أو بيانات استرداد PAR2 بدلاً من فيديو مباشر.';

  @override
  String get errLocalStreamUnreadable =>
      'تعذّرت قراءة بث الفيديو المحلي. ربما يكون أحد مقاطع Usenet مفقودًا أو انقطع الاتصال.';

  @override
  String get errDecoderFailed =>
      'تعذّر على مفكّك ترميز الفيديو أو الصوت فتح البث.';

  @override
  String get errPlayerGeneric => 'تعذّر على المشغّل فتح البث.';

  @override
  String get errNoMpvDetail => 'لم يقدّم libmpv أي تفاصيل.';

  @override
  String get errNoEngineDetail => 'لم يقدّم محرك البث أي تفاصيل.';

  @override
  String technicalDetail(String detail) {
    return 'تفصيل تقني: $detail';
  }

  @override
  String get errProviderConnectionLimit =>
      'تم بلوغ حد الاتصالات المتزامنة لمزوّد Usenet. أغلق الجلسات النشطة الأخرى أو انتظر قليلاً وأعد المحاولة. إن استمرت المشكلة، فخفّض عدد الاتصالات في التطبيق إلى حد باقتك.';

  @override
  String get errAuthFailed =>
      'فشلت مصادقة Usenet. تحقق من اسم المستخدم وكلمة المرور في إعدادات المزوّد.';

  @override
  String get errRarEncrypted =>
      'أرشيف RAR مشفّر. الإصدارات المحمية بكلمة مرور غير مدعومة؛ اختر إصدارًا مُحزمًا بدون تشفير (STORE).';

  @override
  String get err7zPassword =>
      'كلمة مرور أرشيف 7z مفقودة أو غير صالحة. اختر ملف NZB الذي يحمل كلمة المرور في بياناته الوصفية.';

  @override
  String get errArchiveCompressed =>
      'هذا الأرشيف مضغوط. التشغيل الفوري يتطلب إصدارًا مُحزمًا بدون ضغط (COPY/STORE، 7z/RAR).';

  @override
  String get errArchiveSolid =>
      'هذا الأرشيف ذو بنية صلبة (solid). التنقل العشوائي يتطلب إصدارًا مُحزمًا بصيغة STORE غير صلبة.';

  @override
  String get errRar4 =>
      'يستخدم أرشيف RAR هذا التنسيق القديم (RAR4 أو أقدم). لا يمكن تشغيل سوى إصدارات RAR5 STORE.';

  @override
  String get errSplitArchiveBroken =>
      'الأرشيف متعدد الأجزاء (7z/RAR) غير مكتمل أو تالف. اختر ملف NZB كاملًا يتضمن جميع المجلدات والمقاطع.';

  @override
  String get errMissingSegments =>
      'ملف NZB غير مكتمل أو تالف: لا يمكن العثور على جميع مقاطع Usenet المطلوبة. اختر ملف NZB كاملًا آخر لهذا الإصدار.';

  @override
  String get errConnectionFailed =>
      'تعذّر الاتصال بمزوّد Usenet. تحقق من اتصال الإنترنت وعنوان الخادم والمنفذ وإمكانية الوصول إلى المزوّد.';

  @override
  String get errNzbUnreadable =>
      'تعذّرت قراءة ملف NZB أو أنه تالف. اختر ملف NZB صالحًا وكاملًا.';

  @override
  String get errArchiveNotPlayable =>
      'الأرشيف (7z/RAR) داخل NZB غير قابل للتشغيل أو بنيته تالفة. اختر إصدار STORE كاملًا.';

  @override
  String get errNoPlayableMedia =>
      'لم يُعثر على بث فيديو مدعوم في NZB. اختر إصدارًا يتضمن وسائط مباشرة أو أرشيف STORE مدعومًا.';

  @override
  String get errStreamStartupGeneric =>
      'تعذّر بدء البث. تحقق من محتوى NZB واتصال المزوّد.';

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

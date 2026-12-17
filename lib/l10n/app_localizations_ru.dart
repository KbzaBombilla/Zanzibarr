// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'Zanzibarr';

  @override
  String get settingsTitle => 'Настройки';

  @override
  String get appSectionTitle => 'Приложение';

  @override
  String get appSectionSubtitle =>
      'Настройки языка и внешнего вида хранятся на этом устройстве.';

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
  String get languageLabel => 'Язык';

  @override
  String get themeLabel => 'Внешний вид';

  @override
  String get themeDark => 'Тёмная';

  @override
  String get themeLight => 'Светлая';

  @override
  String get advancedSettings => 'Расширенные настройки';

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
  String get play => 'Воспроизвести';

  @override
  String get pause => 'Пауза';

  @override
  String get selectNzbAndPlay => 'Выбрать NZB и воспроизвести';

  @override
  String get selectNzbHint => 'Откройте файл .nzb из файловой системы';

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
  String get engineStarting => 'Подготовка локального движка воспроизведения…';

  @override
  String get engineStartFailed =>
      'Не удалось запустить локальный движок воспроизведения';

  @override
  String get engineStartFailedHint =>
      'Проверьте файлы движка и установку приложения, затем повторите попытку.';

  @override
  String get retry => 'Повторить';

  @override
  String errorOpenNzb(String error) {
    return 'Не удалось открыть файл NZB: $error';
  }

  @override
  String get providerSettingsTooltip => 'Настройки провайдера';

  @override
  String get backTooltip => 'Назад';

  @override
  String get providerTitle => 'Провайдер';

  @override
  String get nntpSectionTitle => 'Подключение NNTP';

  @override
  String get nntpSectionSubtitle =>
      'Данные хранятся только в защищённой связке ключей этого устройства.';

  @override
  String get serverAddressLabel => 'Адрес сервера';

  @override
  String get portLabel => 'Порт';

  @override
  String get connectionLimitLabel => 'Лимит соединений';

  @override
  String get connectionLimitHint => 'Лимит тарифа';

  @override
  String get usernameLabel => 'Имя пользователя';

  @override
  String get passwordLabel => 'Пароль';

  @override
  String get passwordShowTooltip => 'Показать пароль';

  @override
  String get passwordHideTooltip => 'Скрыть пароль';

  @override
  String get saveSecurelyLabel => 'Сохранить безопасно';

  @override
  String get savingLabel => 'Сохранение…';

  @override
  String get settingsSaved => 'Настройки сохранены в защищённом хранилище.';

  @override
  String settingsSaveFailed(String error) {
    return 'Не удалось сохранить: $error';
  }

  @override
  String get secureStorageUnavailable => 'Нет доступа к защищённому хранилищу';

  @override
  String get connectionLimitWarning =>
      'Установка лимита соединений выше тарифа вашего провайдера может вызвать ошибку «слишком много соединений».';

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
    return 'Заполните поле «$field»';
  }

  @override
  String validationIntegerRange(String field, int min, int max) {
    return '«$field»: введите целое число от $min до $max';
  }

  @override
  String get validationHostNoProtocol =>
      'Укажите только имя сервера, без протокола и порта';

  @override
  String get validationHostInvalid => 'Введите допустимое имя сервера';

  @override
  String get closePlayer => 'Закрыть плеер';

  @override
  String get fullscreen => 'Во весь экран';

  @override
  String get subtitleControlsTooltip =>
      'Экранные элементы управления субтитрами';

  @override
  String get miniPlayer => 'Мини-плеер';

  @override
  String get exitMiniPlayer => 'Выйти из мини-плеера';

  @override
  String get previousFrame => 'Предыдущий кадр';

  @override
  String get nextFrame => 'Следующий кадр';

  @override
  String get playbackSpeedTooltip => 'Скорость воспроизведения';

  @override
  String get audioTrack => 'Аудиодорожка';

  @override
  String get subtitleTrack => 'Дорожка субтитров';

  @override
  String get muteTooltip => 'Выключить звук';

  @override
  String get unmuteTooltip => 'Включить звук';

  @override
  String get loadFromFile => 'Загрузить из файла…';

  @override
  String get auto => 'Авто';

  @override
  String get off => 'Выкл.';

  @override
  String get subtitleDecreaseTooltip => 'Уменьшить размер субтитров';

  @override
  String get continueWatching => 'Продолжить просмотр';

  @override
  String get videoFitCover => 'Заполнить экран';

  @override
  String get videoFitContain => 'Вписать в экран';

  @override
  String get updateAvailable => 'Доступно обновление';

  @override
  String get updateNow => 'Обновить сейчас';

  @override
  String get updateLater => 'Позже';

  @override
  String get updateSkip => 'Пропустить эту версию';

  @override
  String get updateDownloading => 'Загрузка обновления…';

  @override
  String get updateOpenPage => 'Открыть страницу загрузки';

  @override
  String updateFailed(String error) {
    return 'Ошибка обновления: $error';
  }

  @override
  String get historyRemoveTooltip => 'Удалить из истории';

  @override
  String historyRemaining(String time) {
    return 'Осталось $time';
  }

  @override
  String get subtitleColor => 'Цвет субтитров';

  @override
  String get subtitleIncreaseTooltip => 'Увеличить размер субтитров';

  @override
  String get subtitleMoveUpTooltip => 'Поднять субтитры выше';

  @override
  String get subtitleMoveDownTooltip => 'Опустить субтитры ниже';

  @override
  String get subtitleEarlierTooltip => 'Сдвинуть субтитры на 0,1 с раньше';

  @override
  String get subtitleLaterTooltip => 'Задержать субтитры на 0,1 с';

  @override
  String get closeSubtitleControlsTooltip =>
      'Закрыть элементы управления субтитрами';

  @override
  String get smartCanvasAreaLabel => 'Область кадрирования Smart Canvas';

  @override
  String get smartCanvasSemanticsHint =>
      'Дважды коснитесь, чтобы применить. Нажмите Escape для отмены.';

  @override
  String get smartCanvasHintText => 'Двойное касание: применить · Esc: отмена';

  @override
  String get cropHandleTopLeft => 'Верхний левый маркер кадрирования';

  @override
  String get cropHandleTopRight => 'Верхний правый маркер кадрирования';

  @override
  String get cropHandleBottomLeft => 'Нижний левый маркер кадрирования';

  @override
  String get cropHandleBottomRight => 'Нижний правый маркер кадрирования';

  @override
  String get statusPreparing => 'Подготовка…';

  @override
  String get engineBadgePreparing => 'Подготовка нативного libmpv…';

  @override
  String get errorProviderSettingsMissing =>
      'Настройки провайдера не заполнены. Сначала введите данные на экране настроек.';

  @override
  String get statusConnecting =>
      'Подключение и получение первого сегмента (изучение структуры)…';

  @override
  String statusReadingVideoStructure(String filename) {
    return 'Чтение структуры видео: $filename';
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
    return 'Буферизация: $filename';
  }

  @override
  String statusPlaying(String filename) {
    return 'Воспроизведение: $filename';
  }

  @override
  String statusWaitingTracks(String filename) {
    return 'Ожидание видеодорожек: $filename';
  }

  @override
  String bufferingPercent(String percent) {
    return ' $percent%';
  }

  @override
  String statusStartingVideo(String progress, String filename) {
    return 'Запуск видео$progress: $filename';
  }

  @override
  String errorStreamStartTimeout(int seconds) {
    return 'Поток Usenet не удалось запустить за $seconds сек. Соединение с провайдером, первый сегмент или содержимое NZB могут не отвечать.';
  }

  @override
  String errorVideoDetectTimeout(int seconds) {
    return 'Не удалось распознать видео за $seconds сек. Возможно, NZB содержит многотомный архив/PAR2 вместо видео, отсутствует сегмент или поток не читается.';
  }

  @override
  String get engineBadgeDiskCacheOff => 'кэш на диске выкл.';

  @override
  String get engineBadgeSdrSafePath => 'безопасный путь SDR';

  @override
  String errorControlFailed(String error) {
    return 'Не удалось применить действие: $error';
  }

  @override
  String errorZoomFailed(String error) {
    return 'Не удалось применить масштабирование: $error';
  }

  @override
  String get errorPipUnavailable =>
      'Picture-in-Picture недоступен на этой платформе.';

  @override
  String get fileTypeSubtitles => 'Субтитры';

  @override
  String get fileTypeAudioFiles => 'Аудиофайлы';

  @override
  String seekBackSeconds(int seconds) {
    return 'Назад на $seconds с';
  }

  @override
  String seekForwardSeconds(int seconds) {
    return 'Вперёд на $seconds с';
  }

  @override
  String get cancelCanvasEditing => 'Отменить редактирование холста';

  @override
  String get resetCanvas => 'Сбросить холст';

  @override
  String get subtitleControls => 'Управление субтитрами';

  @override
  String get loopSetA => 'Установить точку A';

  @override
  String get loopSetB => 'Установить точку B';

  @override
  String get loopClear => 'Сбросить цикл A–B';

  @override
  String get tuningMenuItem => 'Настройки видео и аудио…';

  @override
  String get tuningDialogTitle => 'Видео и аудио';

  @override
  String get closeTooltip => 'Закрыть';

  @override
  String get videoPresetLabel => 'Пресет видео';

  @override
  String get presetNatural => 'Естественный';

  @override
  String get presetCinema => 'Кино';

  @override
  String get presetVivid => 'Яркий';

  @override
  String get gpuScalingLabel => 'Масштабирование GPU';

  @override
  String get presetLowPower => 'Энергосбережение';

  @override
  String get presetBalanced => 'Сбалансированный';

  @override
  String get presetQuality => 'Качество';

  @override
  String get audioPresetLabel => 'Пресет аудио';

  @override
  String get presetDialogue => 'Диалоги';

  @override
  String get presetNight => 'Ночной';

  @override
  String get seekStepLabel => 'Шаг перемотки';

  @override
  String get periodicInfoLabel => 'Периодическая информация';

  @override
  String get secondsUnitShort => 'с';

  @override
  String get audioSyncLabel => 'Синхронизация аудио';

  @override
  String get audioEarlierTooltip => 'Сдвинуть аудио на 0,1 с раньше';

  @override
  String get audioLaterTooltip => 'Задержать аудио на 0,1 с';

  @override
  String get decodingLabel => 'Декодирование';

  @override
  String get decodingHardware => 'Аппаратное';

  @override
  String get decodingSoftware => 'Программное';

  @override
  String get compatibilityPlaybackLabel => 'Compatibility playback';

  @override
  String get compatibilityPlaybackHint =>
      'For black or incorrect video. Uses software decoding and SDR, and disables HDR/Dolby Vision output and video/DV filters. CPU use may increase; Dolby Vision colors may be inaccurate.';

  @override
  String get dynamicRangeLabel => 'Динамический диапазон';

  @override
  String get hdrInfoText =>
      'Можно выбрать только форматы, присутствующие в контенте; остальные недоступны. При выборе SDR HDR-контент тонально отображается в bt.709 (BT.2390 + peak detect). HDR10+ отключён, так как libmpv не может определить его динамические метаданные; Dolby Vision поддерживается в профилях с базовым слоем HDR10.';

  @override
  String get doneLabel => 'Готово';

  @override
  String get videoPreparing => 'Подготовка видео…';

  @override
  String get dvReshapeApplying => 'Применяется цветокоррекция Dolby Vision…';

  @override
  String get dvReshapeActiveHw =>
      'Цветокоррекция Dolby Vision активна (аппаратное декодирование)';

  @override
  String get dvReshapeActiveSw =>
      'Цветокоррекция Dolby Vision активна (программное декодирование)';

  @override
  String get dvReshapeFailed =>
      'Не удалось запустить цветокоррекцию Dolby Vision на этом устройстве. Нажмите для подробностей.';

  @override
  String get dvReshapeFailedShort =>
      'Не удалось запустить цветокоррекцию Dolby Vision — подробности в расширенных настройках.';

  @override
  String get dvReshapeDiagnosticsTitle => 'Диагностика коррекции DV';

  @override
  String get dvReshapeDiagnosticsEmpty =>
      'Строки журнала движка для фильтра не зафиксированы.';

  @override
  String get errFormatNotRecognized =>
      'Не удалось распознать формат медиа. Возможно, NZB содержит архив или данные восстановления PAR2 вместо прямого видео.';

  @override
  String get errLocalStreamUnreadable =>
      'Не удалось прочитать локальный видеопоток. Возможно, отсутствует сегмент Usenet или соединение прервалось.';

  @override
  String get errDecoderFailed =>
      'Видео- или аудиодекодер не смог открыть поток.';

  @override
  String get errPlayerGeneric => 'Плеер не смог открыть поток.';

  @override
  String get errNoMpvDetail => 'libmpv не дал подробностей.';

  @override
  String get errNoEngineDetail => 'Потоковый движок не дал подробностей.';

  @override
  String technicalDetail(String detail) {
    return 'Техническая деталь: $detail';
  }

  @override
  String get errProviderConnectionLimit =>
      'Достигнут лимит одновременных подключений провайдера Usenet. Закройте другие активные сессии или подождите и повторите. Если не поможет, уменьшите число подключений в приложении до лимита вашего тарифа.';

  @override
  String get errAuthFailed =>
      'Ошибка аутентификации Usenet. Проверьте имя пользователя и пароль в настройках провайдера.';

  @override
  String get errRarEncrypted =>
      'RAR-архив зашифрован. Защищённые паролем RAR-релизы не поддерживаются; выберите релиз, упакованный без шифрования (STORE).';

  @override
  String get err7zPassword =>
      'Пароль 7z-архива отсутствует или неверен. Выберите NZB, который несёт пароль в своих метаданных.';

  @override
  String get errArchiveCompressed =>
      'Этот архив сжат. Для мгновенного воспроизведения нужен релиз, упакованный без сжатия (COPY/STORE, 7z/RAR).';

  @override
  String get errArchiveSolid =>
      'Этот архив сплошной (solid). Для произвольного перематывания нужен релиз, упакованный как non-solid STORE.';

  @override
  String get errRar4 =>
      'Этот RAR-архив использует устаревший формат RAR4 (или старше). Воспроизводятся только релизы RAR5 STORE.';

  @override
  String get errSplitArchiveBroken =>
      'Многотомный архив (7z/RAR) неполный или повреждён. Выберите полный NZB, включающий все тома и сегменты.';

  @override
  String get errMissingSegments =>
      'NZB неполный или повреждён: не удаётся найти все нужные сегменты Usenet. Выберите другой, полный NZB для этого релиза.';

  @override
  String get errConnectionFailed =>
      'Не удалось подключиться к провайдеру Usenet. Проверьте интернет-соединение, адрес сервера, порт и доступность провайдера.';

  @override
  String get errNzbUnreadable =>
      'Файл NZB не удалось прочитать или он повреждён. Выберите действительный, полный файл NZB.';

  @override
  String get errArchiveNotPlayable =>
      'Архив (7z/RAR) в NZB не воспроизводится или его структура повреждена. Выберите полный STORE-релиз.';

  @override
  String get errNoPlayableMedia =>
      'В NZB не найден поддерживаемый видеопоток. Выберите релиз с прямым видео или поддерживаемым STORE-архивом.';

  @override
  String get errStreamStartupGeneric =>
      'Не удалось запустить поток. Проверьте содержимое NZB и подключение провайдера.';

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

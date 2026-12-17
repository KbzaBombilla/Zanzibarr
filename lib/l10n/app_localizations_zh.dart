// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'Zanzibarr';

  @override
  String get settingsTitle => '设置';

  @override
  String get appSectionTitle => '应用';

  @override
  String get appSectionSubtitle => '语言和外观偏好仅存储在此设备上。';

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
  String get languageLabel => '语言';

  @override
  String get themeLabel => '外观';

  @override
  String get themeDark => '深色';

  @override
  String get themeLight => '浅色';

  @override
  String get advancedSettings => '高级设置';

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
  String get play => '播放';

  @override
  String get pause => '暂停';

  @override
  String get selectNzbAndPlay => '选择 NZB 并播放';

  @override
  String get selectNzbHint => '从文件系统打开 .nzb 文件';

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
  String get engineStarting => '正在准备本地播放引擎…';

  @override
  String get engineStartFailed => '无法启动本地播放引擎';

  @override
  String get engineStartFailedHint => '请检查引擎文件和应用安装，然后重试。';

  @override
  String get retry => '重试';

  @override
  String errorOpenNzb(String error) {
    return '无法打开 NZB 文件：$error';
  }

  @override
  String get providerSettingsTooltip => '提供商设置';

  @override
  String get backTooltip => '返回';

  @override
  String get providerTitle => '提供商';

  @override
  String get nntpSectionTitle => 'NNTP 连接';

  @override
  String get nntpSectionSubtitle => '详细信息仅存储在此设备的安全钥匙串中。';

  @override
  String get serverAddressLabel => '服务器地址';

  @override
  String get portLabel => '端口';

  @override
  String get connectionLimitLabel => '连接数限制';

  @override
  String get connectionLimitHint => '套餐限制';

  @override
  String get usernameLabel => '用户名';

  @override
  String get passwordLabel => '密码';

  @override
  String get passwordShowTooltip => '显示密码';

  @override
  String get passwordHideTooltip => '隐藏密码';

  @override
  String get saveSecurelyLabel => '安全保存';

  @override
  String get savingLabel => '正在保存…';

  @override
  String get settingsSaved => '设置已保存到安全存储。';

  @override
  String settingsSaveFailed(String error) {
    return '无法保存：$error';
  }

  @override
  String get secureStorageUnavailable => '无法访问安全存储';

  @override
  String get connectionLimitWarning => '将连接数限制设置为高于提供商套餐上限可能会导致“连接过多”错误。';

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
    return '$field为必填项';
  }

  @override
  String validationIntegerRange(String field, int min, int max) {
    return '$field必须在 $min 到 $max 之间';
  }

  @override
  String get validationHostNoProtocol => '请仅输入服务器名称，不要包含协议或端口';

  @override
  String get validationHostInvalid => '请输入有效的服务器名称';

  @override
  String get closePlayer => '关闭播放器';

  @override
  String get fullscreen => '全屏';

  @override
  String get subtitleControlsTooltip => '屏幕字幕控制';

  @override
  String get miniPlayer => '迷你播放器';

  @override
  String get exitMiniPlayer => '退出迷你播放器';

  @override
  String get previousFrame => '上一帧';

  @override
  String get nextFrame => '下一帧';

  @override
  String get playbackSpeedTooltip => '播放速度';

  @override
  String get audioTrack => '音轨';

  @override
  String get subtitleTrack => '字幕轨道';

  @override
  String get muteTooltip => '静音';

  @override
  String get unmuteTooltip => '取消静音';

  @override
  String get loadFromFile => '从文件加载…';

  @override
  String get auto => '自动';

  @override
  String get off => '关闭';

  @override
  String get subtitleDecreaseTooltip => '减小字幕字号';

  @override
  String get continueWatching => '继续观看';

  @override
  String get videoFitCover => '填充屏幕';

  @override
  String get videoFitContain => '适应屏幕';

  @override
  String get updateAvailable => '发现新版本';

  @override
  String get updateNow => '立即更新';

  @override
  String get updateLater => '稍后';

  @override
  String get updateSkip => '跳过此版本';

  @override
  String get updateDownloading => '正在下载更新…';

  @override
  String get updateOpenPage => '打开下载页面';

  @override
  String updateFailed(String error) {
    return '更新失败：$error';
  }

  @override
  String get historyRemoveTooltip => '从历史记录中移除';

  @override
  String historyRemaining(String time) {
    return '剩余 $time';
  }

  @override
  String get subtitleColor => '字幕颜色';

  @override
  String get subtitleIncreaseTooltip => '增大字幕字号';

  @override
  String get subtitleMoveUpTooltip => '字幕上移';

  @override
  String get subtitleMoveDownTooltip => '字幕下移';

  @override
  String get subtitleEarlierTooltip => '字幕提前 0.1 秒';

  @override
  String get subtitleLaterTooltip => '字幕延后 0.1 秒';

  @override
  String get closeSubtitleControlsTooltip => '关闭字幕控制';

  @override
  String get smartCanvasAreaLabel => 'Smart Canvas 裁剪区域';

  @override
  String get smartCanvasSemanticsHint => '双击以应用。按 Escape 键取消。';

  @override
  String get smartCanvasHintText => '双击：应用 · Esc：取消';

  @override
  String get cropHandleTopLeft => '左上角裁剪手柄';

  @override
  String get cropHandleTopRight => '右上角裁剪手柄';

  @override
  String get cropHandleBottomLeft => '左下角裁剪手柄';

  @override
  String get cropHandleBottomRight => '右下角裁剪手柄';

  @override
  String get statusPreparing => '正在准备…';

  @override
  String get engineBadgePreparing => '正在准备原生 libmpv…';

  @override
  String get errorProviderSettingsMissing => '提供商设置不完整。请先在设置界面输入您的信息。';

  @override
  String get statusConnecting => '正在连接并获取第一个分段（正在学习布局）…';

  @override
  String statusReadingVideoStructure(String filename) {
    return '正在读取视频结构：$filename';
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
    return '正在缓冲：$filename';
  }

  @override
  String statusPlaying(String filename) {
    return '正在播放：$filename';
  }

  @override
  String statusWaitingTracks(String filename) {
    return '正在等待视频轨道：$filename';
  }

  @override
  String bufferingPercent(String percent) {
    return ' $percent%';
  }

  @override
  String statusStartingVideo(String progress, String filename) {
    return '正在启动视频$progress：$filename';
  }

  @override
  String errorStreamStartTimeout(int seconds) {
    return 'Usenet 流未能在 $seconds 秒内启动。提供商连接、第一个分段或 NZB 内容可能没有响应。';
  }

  @override
  String errorVideoDetectTimeout(int seconds) {
    return '未能在 $seconds 秒内识别视频。NZB 可能包含多部分压缩包/PAR2 而非直接视频，可能缺少分段，或者流无法读取。';
  }

  @override
  String get engineBadgeDiskCacheOff => '磁盘缓存已关闭';

  @override
  String get engineBadgeSdrSafePath => 'SDR 安全路径';

  @override
  String errorControlFailed(String error) {
    return '无法应用控制：$error';
  }

  @override
  String errorZoomFailed(String error) {
    return '无法应用缩放：$error';
  }

  @override
  String get errorPipUnavailable => '此平台不支持画中画 (PiP)。';

  @override
  String get fileTypeSubtitles => '字幕';

  @override
  String get fileTypeAudioFiles => '音频文件';

  @override
  String seekBackSeconds(int seconds) {
    return '后退 $seconds 秒';
  }

  @override
  String seekForwardSeconds(int seconds) {
    return '前进 $seconds 秒';
  }

  @override
  String get cancelCanvasEditing => '取消画布编辑';

  @override
  String get resetCanvas => '重置画布';

  @override
  String get subtitleControls => '字幕控制';

  @override
  String get loopSetA => '设置 A 点';

  @override
  String get loopSetB => '设置 B 点';

  @override
  String get loopClear => '清除 A–B 循环';

  @override
  String get tuningMenuItem => '视频和音频设置…';

  @override
  String get tuningDialogTitle => '视频和音频';

  @override
  String get closeTooltip => '关闭';

  @override
  String get videoPresetLabel => '视频预设';

  @override
  String get presetNatural => '自然';

  @override
  String get presetCinema => '影院';

  @override
  String get presetVivid => '鲜艳';

  @override
  String get gpuScalingLabel => 'GPU 缩放';

  @override
  String get presetLowPower => '低功耗';

  @override
  String get presetBalanced => '均衡';

  @override
  String get presetQuality => '高质量';

  @override
  String get audioPresetLabel => '音频预设';

  @override
  String get presetDialogue => '对白';

  @override
  String get presetNight => '夜间';

  @override
  String get seekStepLabel => '跳转步长';

  @override
  String get periodicInfoLabel => '定期信息';

  @override
  String get secondsUnitShort => '秒';

  @override
  String get audioSyncLabel => '音频同步';

  @override
  String get audioEarlierTooltip => '音频提前 0.1 秒';

  @override
  String get audioLaterTooltip => '音频延后 0.1 秒';

  @override
  String get decodingLabel => '解码';

  @override
  String get decodingHardware => '硬件';

  @override
  String get decodingSoftware => '软件';

  @override
  String get compatibilityPlaybackLabel => 'Compatibility playback';

  @override
  String get compatibilityPlaybackHint =>
      'For black or incorrect video. Uses software decoding and SDR, and disables HDR/Dolby Vision output and video/DV filters. CPU use may increase; Dolby Vision colors may be inaccurate.';

  @override
  String get dynamicRangeLabel => '动态范围';

  @override
  String get hdrInfoText =>
      '只能选择内容所携带的格式，其余格式将被禁用。选择 SDR 时，HDR 内容将通过色调映射转换为 bt.709（BT.2390 + 峰值检测）。HDR10+ 已禁用，因为 libmpv 无法检测其动态元数据；Dolby Vision 在包含 HDR10 基础层的配置文件上受支持。';

  @override
  String get doneLabel => '完成';

  @override
  String get videoPreparing => '正在准备视频…';

  @override
  String get dvReshapeApplying => '正在应用 Dolby Vision 色彩校正…';

  @override
  String get dvReshapeActiveHw => 'Dolby Vision 色彩校正已启用（硬件解码）';

  @override
  String get dvReshapeActiveSw => 'Dolby Vision 色彩校正已启用（软件解码）';

  @override
  String get dvReshapeFailed => '无法在此设备上启用 Dolby Vision 色彩校正。点击查看详情。';

  @override
  String get dvReshapeFailedShort => '无法启用 Dolby Vision 色彩校正——详情请见高级设置。';

  @override
  String get dvReshapeDiagnosticsTitle => 'DV 校正诊断';

  @override
  String get dvReshapeDiagnosticsEmpty => '未捕获到该滤镜的引擎日志。';

  @override
  String get errFormatNotRecognized =>
      '无法识别媒体格式。该 NZB 可能包含压缩包或 PAR2 恢复数据，而不是直接的视频。';

  @override
  String get errLocalStreamUnreadable => '无法读取本地视频流。可能缺少某个 Usenet 分段，或连接已断开。';

  @override
  String get errDecoderFailed => '视频或音频解码器无法打开该流。';

  @override
  String get errPlayerGeneric => '播放器无法打开该流。';

  @override
  String get errNoMpvDetail => 'libmpv 未提供详细信息。';

  @override
  String get errNoEngineDetail => '流媒体引擎未提供详细信息。';

  @override
  String technicalDetail(String detail) {
    return '技术细节：$detail';
  }

  @override
  String get errProviderConnectionLimit =>
      '已达到 Usenet 提供商的并发连接数上限。请关闭其他活动会话或稍等片刻后重试。如果仍然出现，请将应用内的连接数降低到套餐上限。';

  @override
  String get errAuthFailed => 'Usenet 身份验证失败。请检查提供商设置中的用户名和密码。';

  @override
  String get errRarEncrypted =>
      '该 RAR 压缩包已加密。不支持带密码的 RAR 发布；请选择以未加密方式打包的发布（STORE）。';

  @override
  String get err7zPassword => '7z 压缩包的密码缺失或无效。请选择元数据中带有该密码的 NZB。';

  @override
  String get errArchiveCompressed =>
      '此压缩包已压缩。即时播放需要以未压缩方式（COPY/STORE，7z/RAR）打包的发布。';

  @override
  String get errArchiveSolid => '此压缩包为 solid 结构。随机跳转需要以非 solid STORE 方式打包的发布。';

  @override
  String get errRar4 => '该 RAR 压缩包使用旧版 RAR4（或更早）格式。只有 RAR5 STORE 发布可播放。';

  @override
  String get errSplitArchiveBroken =>
      '多卷压缩包（7z/RAR）不完整或已损坏。请选择包含所有卷和分段的完整 NZB。';

  @override
  String get errMissingSegments =>
      'NZB 不完整或已损坏：找不到全部所需的 Usenet 分段。请为该发布选择另一个完整的 NZB。';

  @override
  String get errConnectionFailed =>
      '无法连接到 Usenet 提供商。请检查网络连接、服务器地址、端口以及提供商的可达性。';

  @override
  String get errNzbUnreadable => '无法读取 NZB 文件或文件已损坏。请选择有效、完整的 NZB 文件。';

  @override
  String get errArchiveNotPlayable =>
      'NZB 内的压缩包（7z/RAR）无法播放或其结构已损坏。请选择完整的 STORE 发布。';

  @override
  String get errNoPlayableMedia =>
      '在 NZB 中找不到受支持的视频流。请选择带有直接媒体或受支持 STORE 压缩包的发布。';

  @override
  String get errStreamStartupGeneric => '无法启动该流。请检查 NZB 内容和提供商连接。';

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

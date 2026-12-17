// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get appTitle => 'Zanzibarr';

  @override
  String get settingsTitle => '設定';

  @override
  String get appSectionTitle => 'アプリケーション';

  @override
  String get appSectionSubtitle => '言語と外観の設定はこのデバイスに保存されます。';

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
  String get languageLabel => '言語';

  @override
  String get themeLabel => '外観';

  @override
  String get themeDark => 'ダーク';

  @override
  String get themeLight => 'ライト';

  @override
  String get advancedSettings => '詳細設定';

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
  String get play => '再生';

  @override
  String get pause => '一時停止';

  @override
  String get selectNzbAndPlay => 'NZBを選択して再生';

  @override
  String get selectNzbHint => 'ファイルシステムから.nzbを開く';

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
  String get engineStarting => 'ローカル再生エンジンを準備しています…';

  @override
  String get engineStartFailed => 'ローカル再生エンジンを起動できませんでした';

  @override
  String get engineStartFailedHint => 'エンジンファイルとアプリのインストールを確認して、もう一度お試しください。';

  @override
  String get retry => '再試行';

  @override
  String errorOpenNzb(String error) {
    return 'NZBファイルを開けませんでした: $error';
  }

  @override
  String get providerSettingsTooltip => 'プロバイダー設定';

  @override
  String get backTooltip => '戻る';

  @override
  String get providerTitle => 'プロバイダー';

  @override
  String get nntpSectionTitle => 'NNTP接続';

  @override
  String get nntpSectionSubtitle => '情報はこのデバイスのセキュアなキーチェーンにのみ保存されます。';

  @override
  String get serverAddressLabel => 'サーバーアドレス';

  @override
  String get portLabel => 'ポート';

  @override
  String get connectionLimitLabel => '接続数上限';

  @override
  String get connectionLimitHint => 'プランの上限';

  @override
  String get usernameLabel => 'ユーザー名';

  @override
  String get passwordLabel => 'パスワード';

  @override
  String get passwordShowTooltip => 'パスワードを表示';

  @override
  String get passwordHideTooltip => 'パスワードを隠す';

  @override
  String get saveSecurelyLabel => '安全に保存';

  @override
  String get savingLabel => '保存中…';

  @override
  String get settingsSaved => '設定をセキュアストレージに保存しました。';

  @override
  String settingsSaveFailed(String error) {
    return '保存できませんでした: $error';
  }

  @override
  String get secureStorageUnavailable => 'セキュアストレージにアクセスできませんでした';

  @override
  String get connectionLimitWarning =>
      '接続数上限をプロバイダーのプランより高く設定すると、「接続数が多すぎます」エラーが発生する場合があります。';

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
    return '$fieldは必須です';
  }

  @override
  String validationIntegerRange(String field, int min, int max) {
    return '$fieldは$minから$maxの間で指定してください';
  }

  @override
  String get validationHostNoProtocol => 'プロトコルやポートを含めず、サーバー名のみを入力してください';

  @override
  String get validationHostInvalid => '有効なサーバー名を入力してください';

  @override
  String get closePlayer => 'プレーヤーを閉じる';

  @override
  String get fullscreen => '全画面';

  @override
  String get subtitleControlsTooltip => '画面上の字幕コントロール';

  @override
  String get miniPlayer => 'ミニプレーヤー';

  @override
  String get exitMiniPlayer => 'ミニプレーヤーを終了';

  @override
  String get previousFrame => '前のフレーム';

  @override
  String get nextFrame => '次のフレーム';

  @override
  String get playbackSpeedTooltip => '再生速度';

  @override
  String get audioTrack => '音声トラック';

  @override
  String get subtitleTrack => '字幕トラック';

  @override
  String get muteTooltip => 'ミュート';

  @override
  String get unmuteTooltip => 'ミュート解除';

  @override
  String get loadFromFile => 'ファイルから読み込む…';

  @override
  String get auto => '自動';

  @override
  String get off => 'オフ';

  @override
  String get subtitleDecreaseTooltip => '字幕サイズを小さく';

  @override
  String get continueWatching => '続きを見る';

  @override
  String get videoFitCover => '画面いっぱいに表示';

  @override
  String get videoFitContain => '画面に合わせる';

  @override
  String get updateAvailable => 'アップデートがあります';

  @override
  String get updateNow => '今すぐ更新';

  @override
  String get updateLater => '後で';

  @override
  String get updateSkip => 'このバージョンをスキップ';

  @override
  String get updateDownloading => 'アップデートをダウンロード中…';

  @override
  String get updateOpenPage => 'ダウンロードページを開く';

  @override
  String updateFailed(String error) {
    return 'アップデートに失敗しました: $error';
  }

  @override
  String get historyRemoveTooltip => '履歴から削除';

  @override
  String historyRemaining(String time) {
    return '残り $time';
  }

  @override
  String get subtitleColor => '字幕の色';

  @override
  String get subtitleIncreaseTooltip => '字幕サイズを大きく';

  @override
  String get subtitleMoveUpTooltip => '字幕を上に移動';

  @override
  String get subtitleMoveDownTooltip => '字幕を下に移動';

  @override
  String get subtitleEarlierTooltip => '字幕を0.1秒早める';

  @override
  String get subtitleLaterTooltip => '字幕を0.1秒遅らせる';

  @override
  String get closeSubtitleControlsTooltip => '字幕コントロールを閉じる';

  @override
  String get smartCanvasAreaLabel => 'Smart Canvas切り抜き範囲';

  @override
  String get smartCanvasSemanticsHint => 'ダブルタップで適用。Escapeキーでキャンセル。';

  @override
  String get smartCanvasHintText => 'ダブルタップ: 適用 · Esc: キャンセル';

  @override
  String get cropHandleTopLeft => '左上の切り抜きハンドル';

  @override
  String get cropHandleTopRight => '右上の切り抜きハンドル';

  @override
  String get cropHandleBottomLeft => '左下の切り抜きハンドル';

  @override
  String get cropHandleBottomRight => '右下の切り抜きハンドル';

  @override
  String get statusPreparing => '準備中…';

  @override
  String get engineBadgePreparing => 'ネイティブlibmpvを準備中…';

  @override
  String get errorProviderSettingsMissing =>
      'プロバイダー設定が不完全です。先に設定画面で情報を入力してください。';

  @override
  String get statusConnecting => '接続して最初のセグメントを取得しています（レイアウトを学習中）…';

  @override
  String statusReadingVideoStructure(String filename) {
    return '動画構造を読み取り中: $filename';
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
    return 'バッファリング中: $filename';
  }

  @override
  String statusPlaying(String filename) {
    return '再生中: $filename';
  }

  @override
  String statusWaitingTracks(String filename) {
    return '動画トラックを待機中: $filename';
  }

  @override
  String bufferingPercent(String percent) {
    return ' $percent%';
  }

  @override
  String statusStartingVideo(String progress, String filename) {
    return '動画を開始しています$progress: $filename';
  }

  @override
  String errorStreamStartTimeout(int seconds) {
    return 'Usenetストリームを$seconds秒以内に開始できませんでした。プロバイダー接続、最初のセグメント、またはNZBコンテンツが応答していない可能性があります。';
  }

  @override
  String errorVideoDetectTimeout(int seconds) {
    return '動画を$seconds秒以内に認識できませんでした。NZBに直接の動画ではなく複数パートのアーカイブ/PAR2が含まれているか、セグメントが欠落しているか、ストリームが読み取れない可能性があります。';
  }

  @override
  String get engineBadgeDiskCacheOff => 'ディスクキャッシュオフ';

  @override
  String get engineBadgeSdrSafePath => 'SDRセーフパス';

  @override
  String errorControlFailed(String error) {
    return 'コントロールを適用できませんでした: $error';
  }

  @override
  String errorZoomFailed(String error) {
    return 'ズームを適用できませんでした: $error';
  }

  @override
  String get errorPipUnavailable => 'Picture-in-Pictureはこのプラットフォームでは利用できません。';

  @override
  String get fileTypeSubtitles => '字幕';

  @override
  String get fileTypeAudioFiles => '音声ファイル';

  @override
  String seekBackSeconds(int seconds) {
    return '$seconds秒戻る';
  }

  @override
  String seekForwardSeconds(int seconds) {
    return '$seconds秒進む';
  }

  @override
  String get cancelCanvasEditing => 'キャンバス編集をキャンセル';

  @override
  String get resetCanvas => 'キャンバスをリセット';

  @override
  String get subtitleControls => '字幕コントロール';

  @override
  String get loopSetA => 'ポイントAを設定';

  @override
  String get loopSetB => 'ポイントBを設定';

  @override
  String get loopClear => 'A–Bループを解除';

  @override
  String get tuningMenuItem => '映像と音声の設定…';

  @override
  String get tuningDialogTitle => '映像と音声';

  @override
  String get closeTooltip => '閉じる';

  @override
  String get videoPresetLabel => '映像プリセット';

  @override
  String get presetNatural => 'ナチュラル';

  @override
  String get presetCinema => 'シネマ';

  @override
  String get presetVivid => 'ビビッド';

  @override
  String get gpuScalingLabel => 'GPUスケーリング';

  @override
  String get presetLowPower => '低消費電力';

  @override
  String get presetBalanced => 'バランス';

  @override
  String get presetQuality => '高画質';

  @override
  String get audioPresetLabel => '音声プリセット';

  @override
  String get presetDialogue => 'ダイアログ';

  @override
  String get presetNight => 'ナイト';

  @override
  String get seekStepLabel => 'シークステップ';

  @override
  String get periodicInfoLabel => '定期情報';

  @override
  String get secondsUnitShort => '秒';

  @override
  String get audioSyncLabel => '音声同期';

  @override
  String get audioEarlierTooltip => '音声を0.1秒早める';

  @override
  String get audioLaterTooltip => '音声を0.1秒遅らせる';

  @override
  String get decodingLabel => 'デコード';

  @override
  String get decodingHardware => 'ハードウェア';

  @override
  String get decodingSoftware => 'ソフトウェア';

  @override
  String get compatibilityPlaybackLabel => 'Compatibility playback';

  @override
  String get compatibilityPlaybackHint =>
      'For black or incorrect video. Uses software decoding and SDR, and disables HDR/Dolby Vision output and video/DV filters. CPU use may increase; Dolby Vision colors may be inaccurate.';

  @override
  String get dynamicRangeLabel => 'ダイナミックレンジ';

  @override
  String get hdrInfoText =>
      'コンテンツが保持するフォーマットのみ選択でき、それ以外は無効になります。SDRを選択すると、HDRコンテンツはbt.709にトーンマッピングされます（BT.2390 + ピーク検出）。HDR10+はlibmpvが動的メタデータを検出できないため無効です。Dolby VisionはHDR10ベースレイヤーを含むプロファイルでサポートされます。';

  @override
  String get doneLabel => '完了';

  @override
  String get videoPreparing => '動画を準備中…';

  @override
  String get dvReshapeApplying => 'Dolby Vision カラー補正を適用しています…';

  @override
  String get dvReshapeActiveHw => 'Dolby Vision カラー補正が有効（ハードウェアデコード）';

  @override
  String get dvReshapeActiveSw => 'Dolby Vision カラー補正が有効（ソフトウェアデコード）';

  @override
  String get dvReshapeFailed =>
      'このデバイスで Dolby Vision カラー補正を開始できませんでした。詳細を見るにはタップしてください。';

  @override
  String get dvReshapeFailedShort =>
      'Dolby Vision カラー補正を開始できませんでした — 詳細は詳細設定にあります。';

  @override
  String get dvReshapeDiagnosticsTitle => 'DV 補正の診断';

  @override
  String get dvReshapeDiagnosticsEmpty => 'フィルターのエンジンログは記録されませんでした。';

  @override
  String get errFormatNotRecognized =>
      'メディア形式を認識できませんでした。NZB が直接の動画ではなく、アーカイブや PAR2 復旧データを含んでいる可能性があります。';

  @override
  String get errLocalStreamUnreadable =>
      'ローカル動画ストリームを読み取れませんでした。Usenet セグメントが欠けているか、接続が切れた可能性があります。';

  @override
  String get errDecoderFailed => '映像または音声のデコーダーがストリームを開けませんでした。';

  @override
  String get errPlayerGeneric => 'プレーヤーがストリームを開けませんでした。';

  @override
  String get errNoMpvDetail => 'libmpv から詳細は返されませんでした。';

  @override
  String get errNoEngineDetail => 'ストリーミングエンジンから詳細は返されませんでした。';

  @override
  String technicalDetail(String detail) {
    return '技術的な詳細: $detail';
  }

  @override
  String get errProviderConnectionLimit =>
      'Usenet プロバイダーの同時接続数の上限に達しました。他のアクティブなセッションを閉じるか、しばらくしてから再試行してください。解決しない場合は、アプリの接続数をプランの上限まで下げてください。';

  @override
  String get errAuthFailed => 'Usenet 認証に失敗しました。プロバイダー設定のユーザー名とパスワードを確認してください。';

  @override
  String get errRarEncrypted =>
      'RAR アーカイブは暗号化されています。パスワード保護された RAR リリースはサポートされていません。暗号化せずにパックされたリリース（STORE）を選んでください。';

  @override
  String get err7zPassword =>
      '7z アーカイブのパスワードがないか無効です。メタデータにパスワードを含む NZB を選んでください。';

  @override
  String get errArchiveCompressed =>
      'このアーカイブは圧縮されています。即時再生には非圧縮（COPY/STORE、7z/RAR）でパックされたリリースが必要です。';

  @override
  String get errArchiveSolid =>
      'このアーカイブは solid 構造です。ランダムシークには非 solid の STORE でパックされたリリースが必要です。';

  @override
  String get errRar4 =>
      'この RAR アーカイブは旧形式（RAR4 以前）を使っています。再生できるのは RAR5 STORE リリースのみです。';

  @override
  String get errSplitArchiveBroken =>
      'マルチパートアーカイブ（7z/RAR）が不完全か破損しています。すべてのボリュームとセグメントを含む完全な NZB を選んでください。';

  @override
  String get errMissingSegments =>
      'NZB が不完全か破損しています：必要な Usenet セグメントのすべてが見つかりません。このリリースには別の完全な NZB を選んでください。';

  @override
  String get errConnectionFailed =>
      'Usenet プロバイダーに接続できませんでした。インターネット接続、サーバーアドレス、ポート、プロバイダーの到達可能性を確認してください。';

  @override
  String get errNzbUnreadable =>
      'NZB ファイルを読み取れないか破損しています。有効で完全な NZB ファイルを選んでください。';

  @override
  String get errArchiveNotPlayable =>
      'NZB 内のアーカイブ（7z/RAR）は再生できないか、構造が破損しています。完全な STORE リリースを選んでください。';

  @override
  String get errNoPlayableMedia =>
      'NZB に対応する動画ストリームが見つかりませんでした。直接メディアまたは対応する STORE アーカイブを含むリリースを選んでください。';

  @override
  String get errStreamStartupGeneric =>
      'ストリームを開始できませんでした。NZB の内容とプロバイダー接続を確認してください。';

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

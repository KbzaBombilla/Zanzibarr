import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../../accounts/profile_sync.dart';
import '../../l10n/app_localizations.dart';
import '../../remote/remote_playback_hub.dart';
import '../../remote/remote_protocol.dart';
import '../../settings/opensubtitles_settings.dart';
import '../../settings/provider_settings.dart';
import '../../src/rust/api/streaming.dart';
import '../../src/rust/api/subtitles.dart'
    show
        OpenSubtitlesConfigDto,
        SubtitleDto,
        downloadOpensubtitles,
        searchOpensubtitles;
import '../entry_picker.dart';
import '../media_preferences.dart';
import '../intro_markers.dart';
import '../playback_history.dart';
import '../playback_startup_guard.dart';
import '../player_keyboard_controls.dart';
import '../subtitle_search_dialog.dart';
import '../up_next_overlay.dart';
import '../library_episode_run.dart';
import '../../library/local_library.dart';
import '../../theme/marea_tv.dart';
import '../../tv_focus.dart';
import 'tv_audio_tracks.dart';
import 'tv_platform.dart';
import '../display_title.dart';
import '../now_watching_banner.dart';
import 'tv_player_controls.dart';
import 'tv_next_episode.dart';
import 'tv_stream_backend.dart';

/// Native Tizen/webOS player backed by Flutter's video_player plugin.
///
/// The Rust range server is shared with the media_kit builds. Only the video
/// renderer and its controls differ: no libmpv, codecs or platform channels
/// are loaded by this screen beyond the official TV plugins.
class TvPlayerScreen extends StatefulWidget {
  const TvPlayerScreen({
    super.key,
    required this.nzbPath,
    this.initialEntryKey,
    this.platform = TvPlatform.tizen,
    this.store,
    this.preferenceStore,
    this.historyStore,
    this.watchedStore,
    this.osStore,
    this.osSearchFn,
    this.osDownloadFn,
    this.streamBackend,
    this.startupTimeout = const Duration(seconds: 45),
  });

  final String nzbPath;
  final String? initialEntryKey;
  final TvPlatform platform;
  final ProviderSettingsStore? store;
  final MediaPreferencesStore? preferenceStore;
  final PlaybackHistoryStore? historyStore;
  final WatchedEpisodeStore? watchedStore;
  final OpenSubtitlesSettingsStore? osStore;
  final OpenSubtitlesSearchFn? osSearchFn;
  final OpenSubtitlesDownloadFn? osDownloadFn;
  final TvStreamBackend? streamBackend;
  final Duration startupTimeout;

  @override
  State<TvPlayerScreen> createState() => _TvPlayerScreenState();
}

class _TvPlayerScreenState extends State<TvPlayerScreen>
    implements PlayerKeyboardHandler {
  late final TvStreamBackend _backend =
      widget.streamBackend ?? const FrbTvStreamBackend();
  late final MediaPreferencesStore _preferenceStore =
      widget.preferenceStore ?? MediaPreferencesStore();
  late final IntroMarkerController _intro = IntroMarkerController(_preferenceStore);
  late PlaybackHistoryStore _historyStore;
  late WatchedEpisodeStore _watchedStore;
  bool _historyEnabled = true;
  late final Future<void> _historyBinding = _bindHistory();

  Future<void> _bindHistory() async {
    _historyStore = widget.historyStore ?? PlaybackHistoryStore();
    _watchedStore = widget.watchedStore ?? WatchedEpisodeStore();
    if (widget.historyStore != null || widget.watchedStore != null) return;
    try {
      final storage = await ProfilePlaybackStorage.captureActive();
      _historyStore = PlaybackHistoryStore(storage: storage);
      _watchedStore = WatchedEpisodeStore(storage: storage);
    } catch (_) {
      // Never write to a different profile if the original cannot be read.
      _historyEnabled = false;
    }
  }
  late final OpenSubtitlesSettingsStore _osStore =
      widget.osStore ?? OpenSubtitlesSettingsStore();
  late final OpenSubtitlesSearchFn _osSearchFn =
      widget.osSearchFn ?? _defaultOpenSubtitlesSearch;
  late final OpenSubtitlesDownloadFn _osDownloadFn =
      widget.osDownloadFn ?? _defaultOpenSubtitlesDownload;

  final _keyboardFocusNode = FocusNode(debugLabel: 'TV player keyboard root');
  final _playButtonFocusNode = FocusNode(debugLabel: 'TV play button');
  final _upNextFocusNode = FocusNode(debugLabel: 'TV next episode');

  VideoPlayerController? _controller;
  StreamInfo? _info;
  BigInt? _sessionId;
  String? _resolvedEntryKey;
  ProviderSettings _providerSettings = const ProviderSettings();
  MediaPreferences _preferences = MediaPreferences.defaults();
  bool _lowMemoryMode = false;
  Duration _seekStep = const Duration(seconds: 10);
  List<PlayableEntryDto> _queue = const [];
  List<PlayableEntryDto> _packEntries = const [];
  PlayableEntryDto? _upNext;
  String? _libraryUpNext;
  bool get _hasUpNext => _upNext != null || _libraryUpNext != null;
  PlayableEntryDto? get _manualPackNext {
    final next = _queue.firstOrNull;
    if (next == null) return null;
    final currentEntry = _packEntries.where((entry) => entry.key == _resolvedEntryKey).firstOrNull;
    final current = _info?.filename;
    return (currentEntry != null && isTvNextEpisode(currentEntry.name, next.name)) ||
        (current != null && isTvNextEpisode(current, next.name)) ? next : null;
  }
  String? get _manualLibraryNext => _queue.isEmpty
      ? LibraryEpisodeRun.nextLabelFor(widget.nzbPath) : null;
  bool get _canAdvanceEpisode => _ready && !_disposing && !_nextAdvancing &&
      (_manualPackNext != null || _manualLibraryNext != null);
  bool _nextOffered = false;
  bool _nextAdvancing = false;
  List<VideoAudioTrack> _audioTracks = const [];

  Object? _error;
  String _status = '';
  bool _ready = false;
  bool _playing = false;
  bool _buffering = false;
  bool _disposing = false;
  bool _completionHandled = false;
  bool _subtitleEnabled = false;
  bool _subtitlePanelVisible = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _subtitleDelay = Duration.zero;
  double _rate = 1.0;
  double _volume = 100;
  bool _controlsVisible = true;
  Timer? _controlsTimer;
  Timer? _historyTimer;

  late final _remote = _TvRemoteHandle(this);
  VoidCallback? _releaseNativeViewport;
  bool get _nativeViewport => MareaTv.enabled && widget.platform == TvPlatform.webos;

  Widget _scaledChrome(Widget child) =>
      _nativeViewport ? MareaTvScale(child: child) : child;

  @override
  void initState() {
    super.initState();
    unawaited(_historyBinding);
    RemotePlaybackHub.instance.attach(_remote);
    FocusManager.instance.addListener(_recoverKeyboardFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) => _recoverKeyboardFocus());
    if (_nativeViewport) {
      // Changing the navigator layout during a child build is illegal.
      // Acquire the unscaled viewport before creating the native video view.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _releaseNativeViewport = MareaTv.acquireNativeVideoViewport();
        unawaited(_start());
      });
    } else {
      unawaited(_start());
    }
  }

  bool _titleRequested = false;

  // Human title shown in the TV chrome and sent to the phone remote.
  String? _displayTitle;
  int _displayTitleGeneration = 0;

  String get _shownTitle {
    final title = _displayTitle;
    if (title != null && title.isNotEmpty) return title;
    return AppLocalizations.of(context).videoPreparing;
  }

  Future<void> _resolveDisplayTitle({String? streamName}) async {
    final generation = ++_displayTitleGeneration;
    final language = mounted ? Localizations.localeOf(context).languageCode : 'es';
    // Instant title from the name, refined below with the library data.
    final quick = playbackTitleFromName(
      streamName ?? widget.nzbPath,
      languageCode: language,
    );
    if (quick.isNotEmpty && (_displayTitle == null || streamName != null)) {
      setState(() => _displayTitle = quick);
    }
    final title = await resolvePlaybackTitle(
      widget.nzbPath,
      streamName: streamName,
      languageCode: language,
    );
    if (!mounted || generation != _displayTitleGeneration ||
        title.isEmpty || title == _displayTitle) {
      return;
    }
    setState(() => _displayTitle = title);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_titleRequested) {
      _titleRequested = true;
      unawaited(_resolveDisplayTitle());
    }
    if (_status.isEmpty) _status = AppLocalizations.of(context).statusPreparing;
  }

  Future<void> _start() async {
    try {
      await _historyBinding;
      if (!mounted || _disposing) return;
      await _loadPreferences();
      final store = widget.store ?? ProviderSettingsStore();
      _providerSettings = await store.load();
      if (!_providerSettings.isComplete) {
        if (!mounted) return;
        setState(
          () => _error = AppLocalizations.of(
            context,
          ).errorProviderSettingsMissing,
        );
        return;
      }

      var entries = const <PlayableEntryDto>[];
      try {
        entries = await _backend.listEntries(widget.nzbPath);
      } catch (_) {
        // beginStream has the authoritative, more detailed error surface.
      }
      if (entries.length <= 1) unawaited(_loadIntroMarkers());
      var entryKey = widget.initialEntryKey;
      if (entryKey == null && entries.length > 1) {
        Set<String> watchedKeys = const {};
        try {
          if (_historyEnabled) watchedKeys = await _watchedStore.watchedKeys(widget.nzbPath);
        } catch (_) {}
        if (!mounted) return;
        entryKey = await showPlayableEntryPicker(
          context,
          entries,
          watchedKeys: watchedKeys,
        );
        if (entryKey == null) {
          if (mounted && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
          return;
        }
      }
      if (!mounted) return;
      setState(() {
        _packEntries = List.unmodifiable(entries);
        _queue = queueAfterEntry(entries, entryKey);
      });
      await _openEntry(entryKey);
    } catch (error) {
      await _fail(error);
    }
  }

  Future<void> _loadIntroMarkers() async {
    try {
      final item = await LocalLibraryStore.shared.itemAtPath(widget.nzbPath);
      if (!mounted || _disposing) return;
      await _intro.load(item);
      if (mounted && !_disposing) setState(() {});
    } catch (_) {}
  }

  Future<void> _loadPreferences() async {
    try {
      final hasTitlePreferences = await _preferenceStore.has(widget.nzbPath);
      final hasDefaults = await _preferenceStore.hasPlaybackDefaults();
      final defaults = await _preferenceStore.loadPlaybackDefaults();
      _lowMemoryMode = defaults.lowMemory;
      _preferences = await _preferenceStore.load(widget.nzbPath);
      if (hasTitlePreferences || hasDefaults) {
        _seekStep = Duration(seconds: _preferences.seekStepSeconds);
      }
      _subtitleDelay = Duration(
        milliseconds: (_preferences.subtitleDelaySeconds * 1000).round(),
      );
    } catch (_) {
      _preferences = MediaPreferences.defaults();
      _seekStep = const Duration(seconds: 10);
      _subtitleDelay = Duration.zero;
    }
  }

  Future<void> _openEntry(String? entryKey) async {
    _resolvedEntryKey = entryKey;
    _completionHandled = false;
    _subtitleEnabled = false;
    _audioTracks = const [];
    _position = Duration.zero;
    _duration = Duration.zero;
    _ready = false;
    _playing = false;
    _buffering = false;
    _error = null;
    _upNext = null;
    _libraryUpNext = null;
    _nextOffered = false;
    await _disposeController();
    await _stopSession();

    final sessionId = await _backend.begin(
      config: ProviderConfigDto(
        host: _providerSettings.host,
        port: _providerSettings.port,
        username: _providerSettings.username,
        password: _providerSettings.password,
        maxConnections: _lowMemoryMode
            ? math.min(_providerSettings.maxConnections, 2)
            : _providerSettings.maxConnections,
      ),
      nzbPath: widget.nzbPath,
      entryKey: entryKey,
    );
    _sessionId = sessionId;
    final info = await _backend.awaitInfo(sessionId);
    if (_disposing || !mounted) {
      await _backend.stop(sessionId);
      return;
    }
    _info = info;
    unawaited(_resolveDisplayTitle(streamName: info.filename));
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(info.url),
      videoPlayerOptions: widget.platform == TvPlatform.webos
          ? null
          : VideoPlayerOptions(mixWithOthers: false),
    );
    _controller = controller;
    controller.addListener(_onControllerChanged);
    await controller.initialize().timeout(widget.startupTimeout);
    if (_disposing || !mounted) return;

    await controller.setLooping(false);
    if (widget.platform.supportsInAppVolume) {
      await controller.setVolume(_volume / 100);
    }
    await controller.setPlaybackSpeed(_rate);
    controller.setCaptionOffset(_subtitleDelay);
    await _loadAudioTracks();
    await _resumeHistory();
    // A title sent from the phone starts where the phone left it.
    final remoteSeek = RemotePlaybackHub.instance.takePendingSeek();
    if (remoteSeek != null && remoteSeek < controller.value.duration) {
      await controller.seekTo(remoteSeek);
    }
    if (!mounted) return;
    setState(() {
      _ready = true;
      _status = AppLocalizations.of(context).statusPlaying(_shownTitle);
    });
    unawaited(_autoLoadExternalSubtitle(info));
    await controller.play();
    _historyTimer?.cancel();
    _historyTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(_saveHistory()),
    );
    _revealControls();
  }

  void _onControllerChanged() {
    final controller = _controller;
    if (!mounted || controller == null || _disposing) return;
    final value = controller.value;
    if (value.hasError) {
      unawaited(_fail(value.errorDescription ?? 'video_player'));
      return;
    }
    setState(() {
      _position = value.position;
      _duration = value.duration;
      _playing = value.isPlaying;
      _buffering = value.isBuffering;
      if (value.isBuffering && _info != null) {
        _status = AppLocalizations.of(context).statusBuffering(_shownTitle);
      } else if (_ready && _info != null) {
        _status = AppLocalizations.of(context).statusPlaying(_shownTitle);
      }
    });
    if (value.isCompleted) {
      _onCompleted();
    } else {
      if (_completionHandled && value.isPlaying) _completionHandled = false;
      _checkEpisodeEnd();
    }
  }

  Future<void> _resumeHistory() async {
    if (!_historyEnabled) return;
    final controller = _controller;
    if (controller == null) return;
    try {
      final history = await _historyStore.entryFor(
        widget.nzbPath,
        entryKey: _resolvedEntryKey,
      );
      if (history == null || history.isCompleted) return;
      if (history.position > Duration.zero) {
        await controller.seekTo(history.position);
      }
    } catch (_) {
      // History is optional and must never prevent playback.
    }
  }

  Future<void> _saveHistory({bool finished = false}) async {
    if (!_historyEnabled) return;
    final info = _info;
    if (info == null || !_ready) return;
    if (!finished && _duration <= Duration.zero) return;
    final key = _resolvedEntryKey;
    final position = finished && _duration > Duration.zero ? _duration : _position;
    final entry = PlaybackHistoryEntry(
      nzbPath: widget.nzbPath, entryKey: key, title: info.filename,
      positionSeconds: position.inMilliseconds / 1000,
      durationSeconds: _duration.inMilliseconds / 1000,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    try {
      if (finished || _completionHandled || entry.isCompleted || _recordedWatched.contains(key)) {
        await _recordWatched(key, info.filename);
        if (entry.isCompleted) {
          await _historyStore.save(entry);
        } else {
          await _historyStore.remove(widget.nzbPath, entryKey: key);
        }
      } else {
        await _historyStore.save(entry);
      }
    } catch (_) {}
  }

  final Set<String?> _recordedWatched = {};
  Future<void> _recordWatched(String? entryKey, String title) async {
    if (!_historyEnabled || !_recordedWatched.add(entryKey)) return;
    final path = widget.nzbPath;
    try {
      final isEpisode = entryKey == null && (LibraryEpisodeRun.contains(path) ||
          (await LocalLibraryStore.shared.itemAtPath(path))?.isEpisode == true);
      final key = entryKey ?? (isEpisode ? WatchedEpisodeStore.singleEpisodeKey : null);
      if (key == null) return;
      await _watchedStore.add(WatchedEpisodeEntry(
        nzbPath: path, entryKey: key, title: title,
        watchedAtMs: DateTime.now().millisecondsSinceEpoch,
      ));
    } catch (_) {
      _recordedWatched.remove(entryKey);
    }
  }

  void _checkEpisodeEnd() {
    if (!mounted || _disposing || !_ready || _nextAdvancing) return;
    // Native TV has no reliable credits marker. This is only a manual offer;
    // the real completion event still gates the automatic countdown.
    final nearEnd = _completionHandled || shouldOfferTvNextEpisode(_position, _duration);
    if (!nearEnd) {
      if (_hasUpNext) {
        setState(() {
          _upNext = null;
          _libraryUpNext = null;
          _nextOffered = false;
        });
        _keyboardFocusNode.requestFocus();
      }
      return;
    }
    if (_nextOffered || (!_playing && !_completionHandled) ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    // At EOF preserve the existing pack queue behavior. The early offer is
    // limited to an identifiable next episode, never just another movie file.
    final next = _completionHandled ? _queue.firstOrNull : _manualPackNext;
    final library = next == null
        ? (_completionHandled ? LibraryEpisodeRun.nextLabelFor(widget.nzbPath) : _manualLibraryNext)
        : null;
    if (next == null && library == null) return;
    _controlsTimer?.cancel();
    setState(() {
      _nextOffered = true;
      _upNext = next;
      _libraryUpNext = library;
    });
  }

  void _onCompleted() {
    if (_completionHandled || !_ready || _disposing || _nextAdvancing) return;
    setState(() => _completionHandled = true);
    unawaited(_saveHistory(finished: true));
    _checkEpisodeEnd();
  }

  Future<void> _playUpNextNow() async {
    if (!_hasUpNext) return;
    await _advanceEpisode(_upNext, _libraryUpNext);
  }

  Future<void> _playNextFromControls() async {
    if (!_canAdvanceEpisode) return;
    await _advanceEpisode(_manualPackNext, _manualLibraryNext);
  }

  Future<void> _advanceEpisode(PlayableEntryDto? next, String? library) async {
    if (!mounted || _disposing || _nextAdvancing || !_ready ||
        (next == null && library == null)) return;
    setState(() {
      _nextAdvancing = true;
      _upNext = null;
      _libraryUpNext = null;
    });
    _keyboardFocusNode.requestFocus();
    // Capture the current entry and queue its watched/history write before
    // opening the next stream. A slow keychain must not stall playback.
    _historyTimer?.cancel();
    if (!_completionHandled) {
      // A manual advance before EOF preserves the real position and the
      // existing history completion policy; never force completion.
      unawaited(_saveHistory());
    }
    if (!mounted || _disposing) return;
    if (next == null) {
      if (library != null && LibraryEpisodeRun.advanceFromPlayer(widget.nzbPath)) {
        await _close(saveHistory: false);
      } else {
        if (mounted) setState(() => _nextAdvancing = false);
      }
      return;
    }
    _queue = _queue.skip(1).toList(growable: false);
    try {
      await _openEntry(next.key);
    } catch (error) {
      await _fail(error);
    } finally {
      if (mounted && !_disposing) setState(() => _nextAdvancing = false);
    }
  }

  // Cancelling suppresses a second prompt at EOF for the same episode.
  void _dismissUpNext() {
    if (!mounted) return;
    setState(() {
      _upNext = null;
      _libraryUpNext = null;
    });
    _keyboardFocusNode.requestFocus();
  }

  void _clearUpNextQueue() {
    if (!mounted) return;
    setState(() {
      _upNext = null;
      _libraryUpNext = null;
      _queue = const <PlayableEntryDto>[];
    });
    _keyboardFocusNode.requestFocus();
  }

  Future<void> _fail(Object error) async {
    await _stopSession();
    if (_disposing || !mounted) return;
    setState(() {
      _ready = false;
      _error = describeStreamStartupError(error, AppLocalizations.of(context));
    });
  }

  Future<void> _stopSession() async {
    final sessionId = _sessionId;
    _sessionId = null;
    if (sessionId != null) {
      try {
        await _backend.stop(sessionId);
      } catch (_) {}
    }
  }

  Future<void> _disposeController() async {
    _historyTimer?.cancel();
    _historyTimer = null;
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onControllerChanged);
      // A slow native event-channel teardown must not stall Up next or the
      // next NZB session. Native disposal continues in the background.
      await controller.dispose().timeout(
        const Duration(seconds: 2),
        onTimeout: () {},
      );
    }
  }

  Future<void> _close({bool saveHistory = true}) async {
    if (_disposing) return;
    _disposing = true;
    _historyTimer?.cancel();
    if (saveHistory) await _saveHistory();
    await _stopSession();
    await _disposeController();
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _togglePlay() async {
    final controller = _controller;
    if (controller == null || !_ready) return;
    // Show controls immediately, even while the platform pause call runs.
    _revealControls();
    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      await controller.play();
    }
    _revealControls();
  }

  Future<void> _seekRelative(Duration offset) async {
    final controller = _controller;
    if (controller == null || !_ready) return;
    final target = _position + offset;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > _duration ? _duration : target);
    await controller.seekTo(clamped);
    _revealControls();
  }

  Future<void> _setRate(double value) async {
    final controller = _controller;
    if (controller == null) return;
    setState(() => _rate = value);
    await controller.setPlaybackSpeed(value);
    _revealControls();
  }

  Future<void> _setVolume(double value) async {
    if (!widget.platform.supportsInAppVolume) return;
    final clamped = value.clamp(0.0, 100.0).toDouble();
    setState(() => _volume = clamped);
    await _controller?.setVolume(clamped / 100);
    _revealControls();
  }

  Future<void> _loadAudioTracks() async {
    final controller = _controller;
    if (controller == null || !controller.isAudioTrackSupportAvailable()) {
      return;
    }
    try {
      final tracks = await controller.getAudioTracks();
      if (!mounted) return;
      setState(() => _audioTracks = tracks);
      final selected = pickTvAudioTrackByLanguage(
        tracks,
        _preferences.audioLanguage,
      );
      if (selected != null) await controller.selectAudioTrack(selected);
    } catch (_) {
      // webOS and older native players have no track-selection surface.
    }
  }

  Future<void> _selectAudioTrack(String id) async {
    final controller = _controller;
    if (controller == null) return;
    await controller.selectAudioTrack(id);
    final track = _audioTracks.where((item) => item.id == id).firstOrNull;
    if (track?.language != null) {
      _preferences = _preferences.copyWithAudioLanguage(track!.language!);
      await _preferenceStore.save(widget.nzbPath, _preferences);
    }
    await _loadAudioTracks();
  }

  static Future<List<SubtitleDto>> _defaultOpenSubtitlesSearch(
    OpenSubtitlesConfigDto config,
    String query,
    List<String> languages,
    String? movieHash,
    BigInt? movieBytesize,
  ) => searchOpensubtitles(
    config: config,
    query: query,
    languages: languages,
    movieHash: movieHash,
    movieBytesize: movieBytesize,
  );

  static Future<String> _defaultOpenSubtitlesDownload(
    OpenSubtitlesConfigDto config,
    BigInt fileId,
    String? downloadDir,
  ) => downloadOpensubtitles(
    config: config,
    fileId: fileId,
    downloadDir: downloadDir,
  );

  Future<OpenSubtitlesSettings?> _loadOpenSubtitlesSettings() async {
    try {
      return await _osStore.load();
    } catch (_) {
      return null;
    }
  }

  OpenSubtitlesConfigDto _osConfigFor(OpenSubtitlesSettings settings) =>
      OpenSubtitlesConfigDto(
        baseUrl: settings.baseUrl,
        apiKey: settings.apiKey,
        username: settings.username,
        password: settings.password,
      );

  Future<String?> _subtitleCacheDirectory() async {
    try {
      final root = await getApplicationCacheDirectory();
      return '${root.path}${Platform.pathSeparator}subtitles';
    } catch (_) {
      return null;
    }
  }

  Future<void> _openSubtitleSearch() async {
    final info = _info;
    if (info == null || !mounted) return;
    final settings = await _loadOpenSubtitlesSettings();
    if (!mounted) return;
    if (settings == null || !settings.canSearch) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).subtitleSearchMissingSettings,
            ),
          ),
        );
      return;
    }
    final downloadDir = await _subtitleCacheDirectory();
    if (!mounted || downloadDir == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => SubtitleSearchDialog(
        config: _osConfigFor(settings),
        filename: info.filename,
        streamUrl: info.url,
        streamSize: info.size.toInt(),
        downloadDir: downloadDir,
        initialLanguages: settings.languages,
        searchFn: _osSearchFn,
        downloadFn: _osDownloadFn,
        hashFn: defaultOpenSubtitlesHashFn,
        onSelected: (path, language) => unawaited(
          _applyExternalSubtitle(path, language: language, persist: true),
        ),
        onLanguagesChanged: (languages) =>
            unawaited(_osStore.saveLanguages(languages)),
      ),
    );
  }

  Future<void> _applyExternalSubtitle(
    String path, {
    required String language,
    required bool persist,
  }) async {
    final controller = _controller;
    if (controller == null) return;
    try {
      final content = await File(path).readAsString();
      final file = content.trimLeft().startsWith('WEBVTT')
          ? WebVTTCaptionFile(content)
          : SubRipCaptionFile(content);
      await controller.setClosedCaptionFile(Future.value(file));
      controller.setCaptionOffset(_subtitleDelay);
      if (mounted) setState(() => _subtitleEnabled = true);
    } catch (_) {
      return;
    }
    if (!persist || !mounted) return;
    final entryName = _info?.filename;
    if (entryName == null || entryName.isEmpty) return;
    _preferences = _preferences.copyWithExternalSubtitle(
      entryName: entryName,
      subtitle: ExternalSubtitle(path: path, language: language),
      language: language.isEmpty ? null : language,
    );
    await _preferenceStore.save(widget.nzbPath, _preferences);
  }

  Future<void> _autoLoadExternalSubtitle(StreamInfo info) async {
    final entryName = info.filename;
    if (entryName.isEmpty) return;
    final associated = _preferences.externalSubtitles[entryName];
    if (associated != null && File(associated.path).existsSync()) {
      await _applyExternalSubtitle(
        associated.path,
        language: associated.language,
        persist: false,
      );
      return;
    }
    final preferred = _preferences.subtitleLanguage;
    if (preferred == null) return;
    final settings = await _loadOpenSubtitlesSettings();
    if (settings == null || !settings.canSearch) return;
    if (!mounted || _info != info) return;
    final downloadDir = await _subtitleCacheDirectory();
    if (downloadDir == null || !mounted || _info != info) return;
    final config = _osConfigFor(settings);
    try {
      final hash = await defaultOpenSubtitlesHashFn(
        info.url,
        info.size.toInt(),
      );
      if (!mounted || _info != info) return;
      final results = await _osSearchFn(
        config,
        info.filename,
        [preferred],
        hash,
        info.size,
      );
      if (!mounted || _info != info || results.isEmpty) return;
      var best = results.first;
      for (final result in results) {
        if (result.matchedByHash) {
          best = result;
          break;
        }
      }
      final path = await _osDownloadFn(config, best.fileId, downloadDir);
      if (!mounted || _info != info) return;
      await _applyExternalSubtitle(
        path,
        language: best.language.isEmpty ? preferred : best.language,
        persist: true,
      );
    } catch (_) {
      // Automatic subtitle loading is best-effort and never blocks playback.
    }
  }

  Future<void> _toggleSubtitles() async {
    final controller = _controller;
    if (controller == null) return;
    if (_subtitleEnabled) {
      await controller.setClosedCaptionFile(null);
      if (mounted) setState(() => _subtitleEnabled = false);
      return;
    }
    final entryName = _info?.filename;
    final associated = entryName == null
        ? null
        : _preferences.externalSubtitles[entryName];
    if (associated != null && File(associated.path).existsSync()) {
      await _applyExternalSubtitle(
        associated.path,
        language: associated.language,
        persist: false,
      );
    } else {
      await _openSubtitleSearch();
    }
  }

  Future<void> _nudgeSubtitleDelay(Duration delta) async {
    final next = _subtitleDelay + delta;
    final clamped = next.isNegative ? Duration.zero : next;
    setState(() => _subtitleDelay = clamped);
    _controller?.setCaptionOffset(clamped);
    _revealControls();
  }

  void _revealControls() {
    _controlsTimer?.cancel();
    if (mounted) setState(() => _controlsVisible = true);
    if (_playing) {
      _controlsTimer = Timer(const Duration(seconds: 4), hideControls);
    }
  }

  void _recoverKeyboardFocus() {
    if (!mounted || _disposing || _error != null ||
        ModalRoute.of(context)?.isCurrent != true ||
        _keyboardFocusNode.context == null || _keyboardFocusNode.hasFocus) {
      return;
    }
    if (_hasUpNext && !_subtitlePanelVisible && _upNextFocusNode.context != null) {
      _upNextFocusNode.requestFocus();
    } else {
      _keyboardFocusNode.requestFocus();
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_recoverKeyboardFocus);
    RemotePlaybackHub.instance.detach(_remote);
    final release = _releaseNativeViewport;
    _releaseNativeViewport = null;
    if (release != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => release());
    }
    _controlsTimer?.cancel();
    _historyTimer?.cancel();
    if (!_disposing) {
      _disposing = true;
      unawaited(_saveHistory());
    }
    _keyboardFocusNode.dispose();
    _playButtonFocusNode.dispose();
    _upNextFocusNode.dispose();
    unawaited(_stopSession());
    unawaited(_disposeController());
    super.dispose();
  }

  // ---- PlayerKeyboardHandler ------------------------------------------------

  @override
  bool get playbackReady => _ready;
  @override
  bool get playing => _playing;
  @override
  bool get controlsVisible => _controlsVisible;
  @override
  bool get canvasEditing => false;
  @override
  bool get subtitleControlsVisible => _subtitlePanelVisible;
  @override
  bool get isPictureInPicture => false;
  @override
  bool get isFullscreen => false;
  @override
  bool get remoteNavigationMode => true;
  @override
  Duration get seekStep => _seekStep;
  @override
  void revealControls() => _revealControls();
  @override
  void hideControls() {
    _controlsTimer?.cancel();
    if (!mounted || _disposing) return;
    // Return focus BEFORE the focused controls are removed from the tree.
    if (ModalRoute.of(context)?.isCurrent == true && !_hasUpNext &&
        !_subtitlePanelVisible) {
      _keyboardFocusNode.requestFocus();
    }
    setState(() => _controlsVisible = false);
  }

  @override
  void togglePlay() => unawaited(_togglePlay());
  @override
  void seekRelative(Duration offset) => unawaited(_seekRelative(offset));
  @override
  void adjustVolume(double delta) {
    if (widget.platform.supportsInAppVolume) {
      unawaited(_setVolume(_volume + delta));
    }
  }

  @override
  void beginFastScan(int direction) =>
      unawaited(_seekRelative(Duration(seconds: direction * 30)));
  @override
  void endFastScan() {}
  @override
  void toggleFullscreen() {}
  @override
  void exitFullscreen() {}
  @override
  void togglePictureInPicture() {}
  @override
  void toggleCanvasEditor() {}
  @override
  void cancelCanvasEditing() {}
  @override
  void toggleSubtitleControls() {
    setState(() => _subtitlePanelVisible = !_subtitlePanelVisible);
    _revealControls();
  }

  @override
  void dismissSubtitleControls() {
    if (mounted) setState(() => _subtitlePanelVisible = false);
  }

  @override
  void stepBackward() => unawaited(_seekRelative(const Duration(seconds: -1)));
  @override
  void stepForward() => unawaited(_seekRelative(const Duration(seconds: 1)));
  @override
  void nudgeSubtitleDelay(Duration delta) =>
      unawaited(_nudgeSubtitleDelay(delta));
  @override
  void closePlayer() => unawaited(_close());
  @override
  void focusPlayButton() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_disposing && _ready && !_hasUpNext &&
          ModalRoute.of(context)?.isCurrent == true) {
        _playButtonFocusNode.requestFocus();
      }
    });
  }

  void _handleBack() {
    if (_disposing) return;
    if (_subtitlePanelVisible) {
      dismissSubtitleControls();
      _keyboardFocusNode.requestFocus();
    } else if (_hasUpNext) {
      _dismissUpNext();
    } else if (_controlsVisible && _playing) {
      hideControls();
    } else {
      unawaited(_close());
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: _error != null ? _scaledChrome(_buildErrorView()) : _buildPlayerView(),
      ),
    );
  }

  Widget _buildErrorView() {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, size: 44),
              const SizedBox(height: 18),
              Text(
                '$_error',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, height: 1.45),
              ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 12,
                children: [
                  FilledButton.icon(
                    onPressed: () {
                      setState(() => _error = null);
                      unawaited(_start());
                    },
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(l10n.retry),
                  ),
                  OutlinedButton(
                    onPressed: () => unawaited(_close()),
                    child: Text(l10n.closePlayer),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // If native focus returns to the player root, recover the card on a
  // navigation press instead of seeking, changing volume or toggling play.
  KeyEventResult _handleRemoteKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (isTvBackKey(key)) {
      if (event is KeyDownEvent) _handleBack();
      return KeyEventResult.handled;
    }
    if (!_hasUpNext || _subtitlePanelVisible) {
      // On LG the volume keys are system-controlled: using Up/Down as
      // volume shortcuts from the video root left no way to expose controls.
      if (_ready && !_subtitlePanelVisible &&
          (node.hasPrimaryFocus || !_controlsVisible) &&
          (key == LogicalKeyboardKey.arrowUp ||
           key == LogicalKeyboardKey.arrowDown)) {
        _revealControls();
        focusPlayButton();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.gameButtonA) {
      _upNextFocusNode.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _buildPlayerView() {
    final controller = _controller;
    return PlayerKeyboardControls(
      handler: this,
      focusNode: _keyboardFocusNode,
      onKeyEvent: _handleRemoteKey,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (controller != null && controller.value.isInitialized)
            Center(
              child: AspectRatio(
                aspectRatio: controller.value.aspectRatio,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    _revealControls();
                    if (_hasUpNext) {
                      _upNextFocusNode.requestFocus();
                    } else {
                      focusPlayButton();
                    }
                  },
                  child: VideoPlayer(controller),
                ),
              ),
            ),
          _scaledChrome(Stack(
            fit: StackFit.expand,
            children: [
              if (controller == null || !controller.value.isInitialized)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox.square(
                        dimension: 42,
                        child: CircularProgressIndicator(strokeWidth: 3),
                      ),
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Text(
                          _status,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white60),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_subtitleEnabled && controller != null)
                ClosedCaption(
                  text: controller.value.caption.text,
                  textStyle: TextStyle(
                    color: _subtitleColor,
                    fontSize: 26 * _preferences.subtitleScale,
                    fontFamily: switch (_preferences.subtitleFont) {
                      'serif' => 'Noto Serif',
                      'mono' => 'Noto Sans Mono',
                      _ => 'Noto Sans',
                    },
                    backgroundColor: Colors.black54,
                  ),
                ),
              ExcludeFocus(
                excluding: _hasUpNext && !_subtitlePanelVisible,
                child: TvPlayerControls(
                  visible: _controlsVisible,
                  ready: _ready,
                  playing: _playing,
                  buffering: _buffering,
                  filename: _shownTitle,
                  showLegacyTitle: false,
                  playbackBadge: widget.platform.playerBadge,
                  status: _ready ? '$_status · ${widget.platform.playerBadge}' : _status,
                  position: _position,
                  duration: _duration,
                  rate: _rate,
                  volume: _volume,
                  volumeSupported: widget.platform.supportsInAppVolume,
                  audioTracks: _audioTracks,
                  subtitleEnabled: _subtitleEnabled,
                  playButtonFocusNode: _playButtonFocusNode,
                  onClose: () => unawaited(_close()),
                  onTogglePlay: () => unawaited(_togglePlay()),
                  onNextEpisode: _canAdvanceEpisode
                      ? () => unawaited(_playNextFromControls()) : null,
                  onSeek: (target) => unawaited(_controller?.seekTo(target)),
                  onSeekRelative: (offset) => unawaited(_seekRelative(offset)),
                  onRate: (value) => unawaited(_setRate(value)),
                  onVolume: (value) => unawaited(_setVolume(value)),
                  onAudioTrack: (id) => unawaited(_selectAudioTrack(id)),
                  onToggleSubtitles: () => unawaited(_toggleSubtitles()),
                  onSearchSubtitles: () => unawaited(_openSubtitleSearch()),
                ),
              ),
              if (_ready && !_subtitlePanelVisible && !_hasUpNext && _displayTitle != null)
                NowWatchingBanner(
                  title: _displayTitle!,
                  controlsVisible: _controlsVisible || !_playing,
                ),
              if (_ready && !_subtitlePanelVisible && !_hasUpNext)
                Positioned(top: 88, right: 24, child: IntroActions(
                  controller: _intro, position: _position, duration: _duration,
                  showSettings: _controlsVisible,
                  onChanged: () { if (mounted) setState(() {}); },
                  onSkip: (target) => unawaited(_seekRelative(target - _position)),
                )),
              if (_subtitlePanelVisible) _buildSubtitlePanel(),
              if (_hasUpNext && !_subtitlePanelVisible)
                UpNextOverlay(
                  countdownEnabled: _completionHandled,
                  waitingForEnd: !_completionHandled,
                  countdown: const Duration(seconds: 30),
                  remoteNextFocusNode: _upNextFocusNode,
                  entryName: _libraryUpNext ?? nowWatchingTitle(playbackTitleFromName(_upNext!.name,
                      languageCode: Localizations.localeOf(context).languageCode),
                      languageCode: Localizations.localeOf(context).languageCode),
                  onPlayNow: () => unawaited(_playUpNextNow()),
                  onCancel: _dismissUpNext,
                  onClearQueue: _upNext == null ? null : _clearUpNextQueue,
                ),
            ],
          )),
        ],
      ),
    );
  }

  Color get _subtitleColor {
    final raw = _preferences.subtitleColor.replaceFirst('#', '');
    final value = int.tryParse(raw, radix: 16) ?? 0xFFFFFF;
    return Color(0xFF000000 | value);
  }

  Widget _buildSubtitlePanel() {
    final l10n = AppLocalizations.of(context);
    return Align(
      alignment: Alignment.bottomRight,
      child: Padding(
        padding: const EdgeInsets.only(right: 24, bottom: 140),
        child: Material(
          color: const Color(0xF21A2430),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: l10n.subtitleEarlierTooltip,
                  onPressed: () => unawaited(
                    _nudgeSubtitleDelay(const Duration(milliseconds: -100)),
                  ),
                  icon: const Icon(Icons.remove_rounded),
                ),
                Text(
                  '${(_subtitleDelay.inMilliseconds / 1000).toStringAsFixed(1)} s',
                  style: const TextStyle(color: Colors.white70),
                ),
                IconButton(
                  tooltip: l10n.subtitleLaterTooltip,
                  onPressed: () => unawaited(
                    _nudgeSubtitleDelay(const Duration(milliseconds: 100)),
                  ),
                  icon: const Icon(Icons.add_rounded),
                ),
                IconButton(
                  tooltip: l10n.doneLabel,
                  onPressed: dismissSubtitleControls,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Remote-control bridge for "Enviar a Marea TV".
class _TvRemoteHandle implements RemotePlayerHandle {
  _TvRemoteHandle(this._state);

  final _TvPlayerScreenState _state;

  @override
  RemoteStatus get status => RemoteStatus(
        active: true,
        title: _state._displayTitle ?? '',
        position: _state._position,
        duration: _state._duration,
        playing: _state._playing,
        buffering: _state._buffering || !_state._ready,
      );

  @override
  Future<void> play() async {
    if (_state._ready) await _state._controller?.play();
  }

  @override
  Future<void> pause() async {
    if (_state._ready) await _state._controller?.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    final controller = _state._controller;
    if (controller == null || !_state._ready) return;
    final duration = controller.value.duration;
    await controller.seekTo(position > duration ? duration : position);
  }

  @override
  Future<void> stop() => _state._close();
}

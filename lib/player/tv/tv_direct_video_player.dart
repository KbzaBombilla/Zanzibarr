import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/marea_tv.dart';
import '../../tv_focus.dart';
import '../player_launcher.dart';
import 'tv_platform.dart';
import 'tv_player_controls.dart';

/// Native player for one HTTPS stream explicitly selected by the user.
/// It shares TV chrome and the native video viewport with the NZB player,
/// but never starts an NNTP/Rust session or persists the source URL.
class TvDirectVideoPlayer extends StatefulWidget {
  const TvDirectVideoPlayer({
    super.key,
    required this.uri,
    required this.title,
    required this.platform,
    required this.onError,
    this.startupTimeout = const Duration(seconds: 45),
  });

  final Uri uri;
  final String title;
  final TvPlatform platform;
  final VoidCallback onError;
  final Duration startupTimeout;

  @override
  State<TvDirectVideoPlayer> createState() => _TvDirectVideoPlayerState();
}

class _TvDirectVideoPlayerState extends State<TvDirectVideoPlayer> {
  final _root = FocusNode(debugLabel: 'TV direct player root');
  final _play = FocusNode(debugLabel: 'TV direct player play');
  VideoPlayerController? _controller;
  VoidCallback? _releaseViewport;
  Timer? _hideTimer;
  List<VideoAudioTrack> _audioTracks = const [];
  double _rate = 1;
  double _volume = 100;
  bool _ready = false;
  bool _visible = true;
  bool _failed = false;
  bool _closing = false;

  bool get _nativeViewport =>
      MareaTv.enabled && widget.platform == TvPlatform.webos;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_recoverFocus);
    // Acquire the unscaled navigator before creating the native video view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_nativeViewport) {
        _releaseViewport = MareaTv.acquireNativeVideoViewport();
      }
      _recoverFocus();
      unawaited(_start());
    });
  }

  Future<void> _start() async {
    if (!PlayerLauncher.isDirectVideoUri(widget.uri)) {
      _fail();
      return;
    }
    try {
      final controller = VideoPlayerController.networkUrl(
        widget.uri,
        videoPlayerOptions: widget.platform == TvPlatform.webos
            ? null : VideoPlayerOptions(mixWithOthers: false),
      );
      _controller = controller;
      controller.addListener(_changed);
      await controller.initialize().timeout(widget.startupTimeout);
      if (!mounted || _closing || _failed) return;
      await controller.setLooping(false);
      if (!mounted || _closing || _failed) return;
      try {
        if (controller.isAudioTrackSupportAvailable()) {
          final tracks = await controller.getAudioTracks();
          if (mounted && !_closing && !_failed) {
            _audioTracks = tracks;
          }
        }
      } catch (_) {
        // Older TV plugins may have no audio-track selection surface.
      }
      if (!mounted || _closing || _failed) return;
      setState(() => _ready = true);
      await controller.play();
      if (mounted && !_closing && !_failed) _reveal();
    } catch (_) {
      // Plugin exceptions can contain signed/private source URLs. Do not
      // expose them in the UI or app logs.
      _fail();
    }
  }

  void _changed() {
    final value = _controller?.value;
    if (!mounted || _closing || _failed || value == null) return;
    if (value.hasError) {
      _fail();
      return;
    }
    setState(() {});
  }

  void _fail() {
    if (!mounted || _closing || _failed) return;
    _hideTimer?.cancel();
    setState(() { _failed = true; _ready = false; });
    unawaited(_disposeController());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_closing) widget.onError();
    });
  }

  void _recoverFocus() {
    if (!mounted || _closing || _failed || _root.context == null ||
        ModalRoute.of(context)?.isCurrent != true || _root.hasFocus) return;
    _root.requestFocus();
  }

  void _reveal({bool focusPlay = false}) {
    if (!mounted || _closing || _failed) return;
    _hideTimer?.cancel();
    setState(() => _visible = true);
    if (_controller?.value.isPlaying == true) {
      _hideTimer = Timer(const Duration(seconds: 4), () {
        if (!mounted || _closing ||
            ModalRoute.of(context)?.isCurrent != true) return;
        _root.requestFocus();
        setState(() => _visible = false);
      });
    }
    if (focusPlay) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_closing && _ready && _play.context != null &&
            ModalRoute.of(context)?.isCurrent == true) {
          _play.requestFocus();
        }
      });
    }
  }

  Future<void> _action(Future<void> Function(VideoPlayerController) action) async {
    final controller = _controller;
    if (controller == null || !_ready || _closing || _failed) return;
    _reveal();
    try {
      await action(controller);
    } catch (_) {
      // A seek/rate/audio request unsupported by a given renderer must not
      // leak a private URL or prevent the user leaving the player.
    }
    if (mounted && !_closing && !_failed) _reveal();
  }

  Future<void> _toggle() => _action((controller) =>
      controller.value.isPlaying ? controller.pause() : controller.play());

  Future<void> _seek(Duration target) => _action((controller) {
    final duration = controller.value.duration;
    final clamped = target < Duration.zero ? Duration.zero
        : target > duration ? duration : target;
    return controller.seekTo(clamped);
  });

  Future<void> _seekRelative(Duration offset) =>
      _seek((_controller?.value.position ?? Duration.zero) + offset);

  Future<void> _setRate(double rate) => _action((controller) async {
    await controller.setPlaybackSpeed(rate);
    if (mounted && !_closing) setState(() => _rate = rate);
  });

  Future<void> _setVolume(double volume) => _action((controller) async {
    if (!widget.platform.supportsInAppVolume) return;
    await controller.setVolume(volume.clamp(0, 100).toDouble() / 100);
    if (mounted && !_closing) setState(() => _volume = volume);
  });

  Future<void> _selectAudio(String id) => _action((controller) async {
    await controller.selectAudioTrack(id);
    final tracks = await controller.getAudioTracks();
    if (mounted && !_closing) setState(() => _audioTracks = tracks);
  });

  Future<void> _disposeController() async {
    final controller = _controller;
    _controller = null;
    if (controller == null) return;
    controller.removeListener(_changed);
    try {
      await controller.dispose().timeout(const Duration(seconds: 2),
          onTimeout: () {});
    } catch (_) {}
  }

  void _close() {
    if (_closing || !mounted) return;
    final navigator = Navigator.of(context);
    if (!navigator.canPop()) return;
    _closing = true;
    _hideTimer?.cancel();
    navigator.pop();
  }

  KeyEventResult _remoteKey(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    if (isTvBackKey(key)) {
      if (event is KeyDownEvent) _close();
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (!_root.hasPrimaryFocus && _visible) {
      // Leave directional traversal/activation to the focused control.
      _reveal();
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) {
      _reveal(focusPlay: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      unawaited(_seekRelative(Duration(
        seconds: key == LogicalKeyboardKey.arrowLeft ? -10 : 10,
      )));
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent && (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.mediaPlayPause)) {
      unawaited(_toggle());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _closing = true;
    FocusManager.instance.removeListener(_recoverFocus);
    _hideTimer?.cancel();
    final release = _releaseViewport;
    _releaseViewport = null;
    if (release != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => release());
    }
    _root.dispose();
    _play.dispose();
    unawaited(_disposeController());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = _controller;
    final value = controller?.value;
    final playing = value?.isPlaying ?? false;
    final chrome = TvPlayerControls(
      visible: _visible, ready: _ready, playing: playing,
      buffering: value?.isBuffering ?? false,
      filename: widget.title,
      status: _ready ? widget.platform.playerBadge : l10n.statusPreparing,
      position: value?.position ?? Duration.zero,
      duration: value?.duration ?? Duration.zero,
      rate: _rate, volume: _volume,
      volumeSupported: widget.platform.supportsInAppVolume,
      audioTracks: _audioTracks,
      subtitleEnabled: false, subtitlesSupported: false,
      playButtonFocusNode: _play,
      onClose: _close,
      onTogglePlay: () => unawaited(_toggle()),
      onSeek: (target) => unawaited(_seek(target)),
      onSeekRelative: (offset) => unawaited(_seekRelative(offset)),
      onRate: (rate) => unawaited(_setRate(rate)),
      onVolume: (volume) => unawaited(_setVolume(volume)),
      onAudioTrack: (id) => unawaited(_selectAudio(id)),
      onToggleSubtitles: () {},
      onSearchSubtitles: () {},
    );
    return Focus(
      focusNode: _root,
      autofocus: true,
      onKeyEvent: _remoteKey,
      child: ColoredBox(
        color: Colors.black,
        child: Stack(fit: StackFit.expand, children: [
          if (controller != null && value?.isInitialized == true)
            Center(child: AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _reveal(focusPlay: true),
                child: VideoPlayer(controller),
              ),
            )),
          if (!_failed)
            _nativeViewport ? MareaTvScale(child: chrome) : chrome,
          if (_failed)
            Center(child: FilledButton(
              autofocus: true, onPressed: _close, child: Text(l10n.closePlayer),
            )),
        ]),
      ),
    );
  }
}

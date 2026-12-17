import 'package:flutter/widgets.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// LG webOS manages audio mixing and volume at the system level. Its pinned
/// native plugin rejects both calls, including the default setVolume(1.0)
/// that VideoPlayerController makes internally after initialization.
/// Only those two default audio requests are suppressed; actual playback
/// errors and all other native operations are forwarded unchanged.
class WebOsVideoPlatform extends VideoPlayerPlatform {
  WebOsVideoPlatform(this.delegate);
  final VideoPlayerPlatform delegate;

  static void install() {
    final current = VideoPlayerPlatform.instance;
    if (current is! WebOsVideoPlatform) {
      VideoPlayerPlatform.instance = WebOsVideoPlatform(current);
    }
  }

  @override
  Future<void> init() => delegate.init();

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) =>
      delegate.createWithOptions(options);

  @override
  Future<void> dispose(int playerId) => delegate.dispose(playerId);

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) =>
      delegate.videoEventsFor(playerId);

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      delegate.buildViewWithOptions(options);

  @override
  Future<void> play(int playerId) => delegate.play(playerId);

  @override
  Future<void> pause(int playerId) => delegate.pause(playerId);

  @override
  Future<void> setLooping(int playerId, bool looping) =>
      delegate.setLooping(playerId, looping);

  @override
  Future<void> seekTo(int playerId, Duration position) =>
      delegate.seekTo(playerId, position);

  @override
  Future<Duration> getPosition(int playerId) => delegate.getPosition(playerId);

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) =>
      delegate.setPlaybackSpeed(playerId, speed);

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {
    if (mixWithOthers) await delegate.setMixWithOthers(mixWithOthers);
  }

  @override
  Future<void> setVolume(int playerId, double volume) async {
    if (volume != 1.0) await delegate.setVolume(playerId, volume);
  }

  @override
  Future<void> setAllowBackgroundPlayback(bool allowBackgroundPlayback) =>
      delegate.setAllowBackgroundPlayback(allowBackgroundPlayback);

  @override
  Future<void> setPreventsDisplaySleepDuringVideoPlayback(int playerId, bool prevents) =>
      delegate.setPreventsDisplaySleepDuringVideoPlayback(playerId, prevents);

  @override
  Future<void> setWebOptions(int playerId, VideoPlayerWebOptions options) =>
      delegate.setWebOptions(playerId, options);

  @override
  bool isAudioTrackSupportAvailable() => delegate.isAudioTrackSupportAvailable();

  @override
  Future<List<VideoAudioTrack>> getAudioTracks(int playerId) =>
      delegate.getAudioTracks(playerId);

  @override
  Future<void> selectAudioTrack(int playerId, String trackId) =>
      delegate.selectAudioTrack(playerId, trackId);

  @override
  bool isVideoTrackSupportAvailable() => delegate.isVideoTrackSupportAvailable();

  @override
  Future<List<VideoTrack>> getVideoTracks(int playerId) =>
      delegate.getVideoTracks(playerId);

  @override
  Future<void> selectVideoTrack(int playerId, VideoTrack? track) =>
      delegate.selectVideoTrack(playerId, track);
}

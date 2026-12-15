import 'dart:async';

import 'remote_protocol.dart';

/// What a player screen exposes to the remote control while it is open.
abstract class RemotePlayerHandle {
  RemoteStatus get status;
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> stop();
}

/// Connects the LAN receiver with whichever player screen is open on the TV.
///
/// The receiver sets [pendingSeek] before opening a title; the player takes it
/// once its media is ready, after its own history resume, so the phone's
/// position wins.
class RemotePlaybackHub {
  RemotePlaybackHub();

  static final RemotePlaybackHub instance = RemotePlaybackHub();

  RemotePlayerHandle? _player;
  Duration? _pendingSeek;

  bool get hasPlayer => _player != null;

  void attach(RemotePlayerHandle player) => _player = player;

  void detach(RemotePlayerHandle player) {
    if (identical(_player, player)) _player = null;
  }

  set pendingSeek(Duration? position) => _pendingSeek =
      position == null || position <= Duration.zero ? null : position;

  Duration? takePendingSeek() {
    final value = _pendingSeek;
    _pendingSeek = null;
    return value;
  }

  RemoteStatus get status => _player?.status ?? RemoteStatus.idle;

  /// Returns false when no player is open.
  Future<bool> control(RemoteAction action, {Duration? position}) async {
    final player = _player;
    if (player == null) return false;
    switch (action) {
      case RemoteAction.play:
        await player.play();
      case RemoteAction.pause:
        await player.pause();
      case RemoteAction.seek:
        if (position == null) return false;
        await player.seek(position);
      case RemoteAction.stop:
        await player.stop();
    }
    return true;
  }
}

import 'package:flutter/widgets.dart';

import 'playback_tab_profile.dart';

/// Creates the platform's player without making the shared home/search UI
/// depend on media_kit (desktop/mobile) or video_player (Tizen/webOS).
typedef PlayerWidgetBuilder =
    Widget Function({
      Key? key,
      required String nzbPath,
      String? initialEntryKey,
      PlaybackTabProfile? tabProfile,
      VoidCallback? onRequestClose,
    });

typedef LocalVideoWidgetBuilder =
    Widget Function(Uri uri, VoidCallback onError);
typedef DirectVideoWidgetBuilder =
    Widget Function(Uri uri, String title, VoidCallback onError);

/// Runtime registry selected by each application entrypoint.
///
/// `lib/main.dart` registers the media_kit player; `lib/tv_main.dart` registers
/// the native TV player. Tests and the shared app shell stay backend-neutral.
abstract final class PlayerLauncher {
  static PlayerWidgetBuilder? _builder;
  static LocalVideoWidgetBuilder? _localVideoBuilder;
  static DirectVideoWidgetBuilder? _directVideoBuilder;

  static bool get supportsDirectVideo =>
      _directVideoBuilder != null || _localVideoBuilder != null;

  /// Whether the platform offers a native NZB file picker. TV builds hide this
  /// action because file_selector currently has no Tizen/webOS implementation.
  static bool supportsFileSelection = true;

  static void register(
    PlayerWidgetBuilder builder, {
    required bool fileSelection,
    LocalVideoWidgetBuilder? localVideoBuilder,
    DirectVideoWidgetBuilder? directVideoBuilder,
  }) {
    _builder = builder;
    _localVideoBuilder = localVideoBuilder;
    _directVideoBuilder = directVideoBuilder;
    supportsFileSelection = fileSelection;
  }

  /// Builds a local-file player only where media_kit is registered. Native TV
  /// entrypoints return null and the catalog offers its external-browser path.
  static Widget? createLocalVideo(Uri uri, {required VoidCallback onError}) =>
      _localVideoBuilder?.call(uri, onError);

  /// Only user-selected HTTPS media. Do not feed this path NZBs or other
  /// resource types, or persist expiring/signed source URLs in playback history.
  static bool isDirectVideoUri(Uri uri) => uri.scheme == 'https' &&
      uri.host.isNotEmpty && uri.userInfo.isEmpty && !uri.hasFragment;

  static Widget? createDirectVideo(
    Uri uri, {
    required String title,
    required VoidCallback onError,
  }) {
    if (!isDirectVideoUri(uri)) return null;
    final builder = _directVideoBuilder;
    return builder != null
        ? builder(uri, title, onError)
        : _localVideoBuilder?.call(uri, onError);
  }

  static Widget create({
    Key? key,
    required String nzbPath,
    String? initialEntryKey,
    PlaybackTabProfile? tabProfile,
    VoidCallback? onRequestClose,
  }) {
    final builder = _builder;
    if (builder == null) {
      throw StateError(
        'No player backend registered. Call PlayerLauncher.register() from the application entrypoint.',
      );
    }
    return builder(
      key: key,
      nzbPath: nzbPath,
      initialEntryKey: initialEntryKey,
      tabProfile: tabProfile,
      onRequestClose: onRequestClose,
    );
  }
}

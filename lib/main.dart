import 'dart:io';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'app_shell.dart';
import 'theme/holiday_effects.dart';
import 'player/local_video_player.dart';
import 'player/playback_tabs.dart';
import 'player/player_launcher.dart';
import 'player/player_screen.dart';
import 'remote/send_to_tv.dart';
import 'settings/ui_preferences.dart';
import 'storage/container_paths.dart';

export 'app_shell.dart' show HomeScreen, ZanzibarrApp, ZanzibarrBootstrap;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(HolidayEffects.initialize());
  MediaKit.ensureInitialized();
  // Resolve the app container once so stored absolute paths (history,
  // favorites, cleanup records) can follow an iOS container move after an
  // app update. A few milliseconds; failures leave rebasing disabled.
  await ContainerPaths.initialize();
  PlayerLauncher.register(
    ({key, required nzbPath, initialEntryKey, tabProfile, onRequestClose}) =>
        PlayerScreen(
          key: key,
          nzbPath: nzbPath,
          initialEntryKey: initialEntryKey,
          tabProfile: tabProfile,
          onRequestClose: onRequestClose,
        ),
    fileSelection: true,
    localVideoBuilder: (uri, onError) =>
        LocalVideoPlayer(uri: uri, onError: onError),
  );
  if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
    PlaybackTabsCoordinator.enable();
  }
  // "Enviar a Marea TV" from phones (the TV builds use tv_main.dart).
  SendToTv.enabled = Platform.isIOS || Platform.isAndroid;

  // Developer diagnostics: open an NZB directly at startup.
  final debugNzb = Platform.environment['ZANZIBARR_DEBUG_NZB'];
  runApp(
    ZanzibarrBootstrap(
      requireAccount: true,
      uiPreferences: UiPreferencesController(UiPreferencesStore(
        defaultLocale: Platform.isWindows || Platform.isMacOS
            ? const Locale('es') : const Locale('en'),
      )),
      debugNzbPath: debugNzb?.isNotEmpty == true ? debugNzb : null,
    ),
  );
}

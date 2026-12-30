import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'app_shell.dart';
import 'theme/holiday_effects.dart';
import 'player/player_launcher.dart';
import 'player/tv/tv_platform.dart';
import 'player/tv/tv_player_screen.dart';
import 'player/tv/tv_direct_video_player.dart';
import 'player/tv/webos_video_platform.dart';
import 'remote/remote_receiver.dart';
import 'remote/device_setup_settings.dart';
import 'library/local_library.dart';
import 'remote/tv_remote_host.dart';
import 'settings/ui_preferences.dart';

/// Shared entrypoint for Samsung Tizen and LG webOS TV builds.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(HolidayEffects.initialize());
  final platform = currentTvPlatform;
  if (platform == TvPlatform.webos) WebOsVideoPlatform.install();
  PlayerLauncher.register(
    ({key, required nzbPath, initialEntryKey, tabProfile, onRequestClose}) => TvPlayerScreen(
      nzbPath: nzbPath,
      initialEntryKey: initialEntryKey,
      platform: platform,
    ),
    fileSelection: false,
    directVideoBuilder: platform == TvPlatform.webos
        ? (uri, title, onError) => TvDirectVideoPlayer(
            uri: uri, title: title, platform: platform, onError: onError,
          )
        : null,
  );

  final debugNzb = Platform.environment['ZANZIBARR_DEBUG_NZB'];
  final navigatorKey = GlobalKey<NavigatorState>();
  final uiPreferences = UiPreferencesController(UiPreferencesStore());
  final remoteHost = TvRemoteHost(navigatorKey);
  runApp(
    ZanzibarrBootstrap(
      requireAccount: true,
      uiPreferences: uiPreferences,
      debugNzbPath: debugNzb?.isNotEmpty == true ? debugNzb : null,
      navigatorKey: navigatorKey,
    ),
  );

  // "Enviar a Marea TV": accept titles from paired phones on the home LAN.
  // A failure here (port taken, sandbox) must never affect the TV app.
  final receiver = MareaRemoteReceiver(
    host: remoteHost,
    showSetupCode: remoteHost.showDeviceSetupCode,
    hideSetupCode: remoteHost.hideDeviceSetupCode,
    applySetup: (data) async {
      final count = await DeviceSetupSettings().apply(data);
      try { await uiPreferences.load(); } catch (_) {}
      LocalLibraryStore.changes.value++;
      return count;
    },
    deviceName: platform == TvPlatform.webos ? 'Marea TV (LG)' : 'Marea TV (Samsung)',
  );
  unawaited(receiver.start().catchError((Object _) {}));
}

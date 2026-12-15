import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'app_shell.dart';
import 'player/player_launcher.dart';
import 'player/tv/tv_platform.dart';
import 'player/tv/tv_player_screen.dart';
import 'remote/remote_receiver.dart';
import 'remote/tv_remote_host.dart';
import 'settings/ui_preferences.dart';

/// Shared entrypoint for Samsung Tizen and LG webOS TV builds.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final platform = currentTvPlatform;
  PlayerLauncher.register(
    ({key, required nzbPath, initialEntryKey, tabProfile, onRequestClose}) => TvPlayerScreen(
      nzbPath: nzbPath,
      initialEntryKey: initialEntryKey,
      platform: platform,
    ),
    fileSelection: false,
  );

  final debugNzb = Platform.environment['ZANZIBARR_DEBUG_NZB'];
  final navigatorKey = GlobalKey<NavigatorState>();
  runApp(
    ZanzibarrBootstrap(
      uiPreferences: UiPreferencesController(UiPreferencesStore()),
      debugNzbPath: debugNzb?.isNotEmpty == true ? debugNzb : null,
      navigatorKey: navigatorKey,
    ),
  );

  // "Enviar a Marea TV": accept titles from paired phones on the home LAN.
  // A failure here (port taken, sandbox) must never affect the TV app.
  final receiver = MareaRemoteReceiver(
    host: TvRemoteHost(navigatorKey),
    deviceName: platform == TvPlatform.webos ? 'Marea TV (LG)' : 'Marea TV (Samsung)',
  );
  unawaited(receiver.start().catchError((Object _) {}));
}

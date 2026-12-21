import 'dart:async';

import 'package:flutter/material.dart';

import '../player/player_launcher.dart';
import '../accounts/account_gate.dart';
import '../theme/marea_theme.dart';
import 'remote_receiver.dart';

/// TV-side UI for the receiver: pairing code dialog and opening the player.
class TvRemoteHost implements RemoteReceiverHost {
  TvRemoteHost(this.navigatorKey) : _desktopNavigator = null;
  TvRemoteHost.forDesktop(NavigatorState navigator)
      : navigatorKey = null, _desktopNavigator = navigator;

  final GlobalKey<NavigatorState>? navigatorKey;
  final NavigatorState? _desktopNavigator;
  NavigatorState? get _navigator => _desktopNavigator ?? navigatorKey?.currentState;
  Route<void>? _pairingRoute;
  Route<void>? _setupRoute;

  bool _es(BuildContext context) => Localizations.localeOf(context).languageCode == 'es';

  @override
  void showPairingCode(String code, String phoneName) {
    hidePairingCode();
    final navigator = _navigator;
    if (navigator == null) return;
    final route = DialogRoute<void>(
      context: navigator.context,
      builder: (context) {
        final theme = Theme.of(context);
        final es = _es(context);
        return AlertDialog(
          icon: const MareaMark(size: 48),
          title: Text(es ? 'Emparejar con $phoneName' : 'Pair with $phoneName'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(es
                  ? 'Escribe este código en el móvil:'
                  : 'Type this code on the phone:'),
              const SizedBox(height: 16),
              Text(
                '${code.substring(0, 3)} ${code.substring(3)}',
                style: theme.textTheme.displayMedium?.copyWith(
                  color: MareaColors.coral,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 6,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                es ? 'Caduca en 2 minutos.' : 'Expires in 2 minutes.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.of(context).pop(),
              child: Text(es ? 'Cerrar' : 'Close'),
            ),
          ],
        );
      },
    );
    _pairingRoute = route;
    unawaited(navigator.push(route).whenComplete(() {
      if (identical(_pairingRoute, route)) _pairingRoute = null;
    }));
  }

  @override
  void hidePairingCode() {
    final route = _pairingRoute;
    _pairingRoute = null;
    if (route != null && route.isActive) route.navigator?.removeRoute(route);
  }

  void showDeviceSetupCode(String code, void Function() approve, void Function() cancel) {
    final navigator = _navigator;
    if (navigator == null) throw StateError('TV not ready');
    hideDeviceSetupCode();
    var approved = false;
    final route = DialogRoute<void>(
      context: navigator.context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(builder: (context, setState) {
        final es = _es(context);
        return AlertDialog(
          icon: const MareaMark(size: 48),
          title: Text(_desktopNavigator != null
              ? (es ? 'Configurar Marea Desktop' : 'Set up Marea Desktop')
              : (es ? 'Configurar Marea TV' : 'Set up Marea TV')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(es ? 'Introduce este código en tu móvil. Autoriza solo si tú has iniciado la configuración.'
                : 'Enter this code on your phone. Approve only if you started setup.'),
            const SizedBox(height: 20),
            Text('${code.substring(0, 3)} ${code.substring(3)}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.displayMedium?.copyWith(
                color: MareaColors.coral, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Text(approved
              ? (es ? 'Autorizado. Pulsa Enviar en el móvil.' : 'Approved. Tap Send on the phone.')
              : (es ? 'Caduca en 3 minutos.' : 'Expires in 3 minutes.')),
          ]),
          actions: [
            TextButton(autofocus: true, onPressed: () => Navigator.pop(context),
              child: Text(es ? 'Cancelar' : 'Cancel')),
            FilledButton(onPressed: approved ? null : () {
              approve();
              setState(() => approved = true);
            }, child: Text(es ? 'Autorizar' : 'Approve')),
          ],
        );
      }),
    );
    _setupRoute = route;
    unawaited(navigator.push(route).whenComplete(() {
      if (identical(_setupRoute, route)) { _setupRoute = null; cancel(); }
    }));
  }

  void hideDeviceSetupCode() {
    final route = _setupRoute;
    _setupRoute = null;
    if (route != null && route.isActive) route.navigator?.removeRoute(route);
  }

  @override
  Future<void> openPlayer(String nzbPath, {String? entryKey}) async {
    if (!AccountGate.accessGranted) throw StateError('Sign in to Marea TV first');
    final navigator = _navigator;
    if (navigator == null) throw StateError('app not ready');
    // One player at a time: close whatever is open (player, settings,
    // dialogs) and return to the home screen first.
    navigator.popUntil((route) => route.isFirst);
    final route = MaterialPageRoute<void>(
      builder: (_) => PlayerLauncher.create(nzbPath: nzbPath, initialEntryKey: entryKey),
    );
    unawaited(navigator.push(route));
  }
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../accounts/account_gate.dart';
import '../library/local_library.dart';
import 'device_setup_settings.dart';
import 'remote_receiver.dart';
import 'remote_protocol.dart';
import 'tv_remote_host.dart';

/// Explicit, short-lived, local-network setup. The account service never
/// receives Usenet or Cloud credentials. The existing encrypted TV protocol
/// validates a read-only Cloud connection before committing settings.
class DesktopSetupScreen extends StatefulWidget {
  const DesktopSetupScreen({super.key, required this.onApplied});
  final Future<void> Function() onApplied;

  @override
  State<DesktopSetupScreen> createState() => _DesktopSetupScreenState();
}

class _DesktopSetupScreenState extends State<DesktopSetupScreen> {
  MareaRemoteReceiver? _receiver;
  Timer? _timeout;
  bool _ready = false, _applying = false, _failed = false;
  int? _count;
  List<String> _addresses = const [];

  String _t(String es, String en) =>
      Localizations.localeOf(context).languageCode == 'es' ? es : en;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_start()));
  }

  Future<void> _start() async {
    if (!mounted || !AccountGate.accessGranted) return;
    final host = TvRemoteHost.forDesktop(Navigator.of(context));
    final receiver = MareaRemoteReceiver(
      host: host, deviceName: 'Marea Desktop',
      keys: SecureRemoteKeyStore(prefix: 'marea_remote_desktop'),
      setupOnly: true,
      showSetupCode: host.showDeviceSetupCode,
      hideSetupCode: host.hideDeviceSetupCode,
      applySetup: (data) async {
        if (!mounted || !AccountGate.accessGranted || _count != null) {
          throw const DeviceSetupFailure('setup-invalid-payload');
        }
        setState(() => _applying = true);
        _timeout?.cancel();
        try {
          final count = await DeviceSetupSettings().apply(data);
          await widget.onApplied();
          LocalLibraryStore.changes.value++;
          if (mounted) setState(() => _count = count);
          return count;
        } finally {
          if (mounted) {
            setState(() => _applying = false);
            _armTimeout();
          }
        }
      },
    );
    _receiver = receiver;
    try {
      await receiver.start();
      if (!mounted) { await receiver.stop(); return; }
      final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
      if (!mounted) return;
      setState(() {
        _addresses = interfaces.expand((i) => i.addresses)
            .where((ip) => !ip.isLoopback).map((ip) => ip.address).toSet().toList();
        _ready = true;
      });
      _armTimeout();
    } catch (_) {
      await receiver.stop();
      if (mounted) setState(() => _failed = true);
    }
  }

  void _armTimeout() {
    _timeout?.cancel();
    _timeout = Timer(const Duration(minutes: 5), () {
      unawaited(_receiver?.stop());
      if (mounted) setState(() => _ready = false);
    });
  }

  @override
  void dispose() {
    _timeout?.cancel();
    unawaited(_receiver?.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_applying,
    child: Scaffold(
      appBar: AppBar(title: Text(_t('Importar configuración', 'Import settings'))),
      body: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(24), children: [
          Icon(_count != null ? Icons.check_circle_outline : Icons.phonelink,
            size: 64, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 18),
          Text(_count != null
              ? _t('Configuración recibida', 'Settings received')
              : _t('Configura el ordenador desde tu móvil', 'Set up this computer from your phone'),
            textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          if (_count != null)
            Text(_t('$_count archivos Cloud verificados. La biblioteca se actualizará automáticamente.',
                '$_count Cloud files verified. Your library will refresh automatically.'))
          else if (_failed)
            Text(_t('No se pudo abrir la conexión local. Revisa el cortafuegos y el puerto, y vuelve a intentarlo.',
                'Could not open the local connection. Check the firewall and port, then try again.'))
          else if (_ready) ...[
            Text(_t('En el móvil abre Ajustes → Gestión de biblioteca → Configurar Marea TV. Selecciona Marea Desktop o introduce una de estas direcciones. Ambos dispositivos deben estar en la misma red.',
                'On your phone open Settings → Library management → Set up Marea TV. Select Marea Desktop or enter one of these addresses. Both devices must be on the same network.')),
            const SizedBox(height: 12),
            for (final address in _addresses)
              SelectableText('$address:$kRemotePort', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text(_t('Introduce los códigos que aparecen y autoriza el envío en este ordenador. El receptor se cierra al salir o tras cinco minutos.',
                'Enter the displayed codes and approve the transfer on this computer. The receiver closes when you leave or after five minutes.')),
          ] else Text(_t('Preparando conexión local o sesión caducada.', 'Preparing local connection or session expired.')),
          if (_applying) const LinearProgressIndicator(),
          const SizedBox(height: 20),
          FilledButton(onPressed: _applying ? null : () => Navigator.pop(context),
            child: Text(_count != null ? _t('Terminar', 'Done') : _t('Cerrar', 'Close'))),
        ]),
      )),
    ),
  );
}

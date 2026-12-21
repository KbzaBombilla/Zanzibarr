import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../accounts/account_service.dart';
import '../theme/marea_theme.dart';
import 'device_setup_crypto.dart';
import 'device_setup_settings.dart';
import 'remote_client.dart';
import 'send_to_tv.dart';

String _t(BuildContext context, String es, String en) =>
    Localizations.localeOf(context).languageCode == 'es' ? es : en;

/// iPhone side of «Configurar con el móvil»: finds the computer on the Wi-Fi,
/// asks for the code it shows and sends the Usenet account, read-only Cloud
/// access, metadata keys and the Marea account link, all encrypted.
Future<void> showConfigureMareaDesktop(BuildContext context,
    {AccountService? accounts}) async {
  final client = SendToTv.clientFactory();
  final messenger = ScaffoldMessenger.of(context);
  final service = accounts ?? AccountService();
  Map<String, Object?> data;
  try {
    data = await DeviceSetupSettings().capture();
  } catch (_) {
    if (context.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(_t(context,
          'Conecta primero tu proveedor y Biblioteca Cloud.',
          'Connect your provider and Cloud library first.'))));
    }
    return;
  }
  AccountSession? session;
  try {
    session = await service.session();
  } catch (_) {}
  if (!context.mounted) return;
  final computer = await showModalBottomSheet<MareaTv>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _ComputerPicker(client: client),
  );
  if (computer == null || !context.mounted) return;
  final accepted = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
    title: Text(_t(ctx, 'Configurar ${computer.name}', 'Set up ${computer.name}')),
    content: Text(_t(ctx,
        'Se copiarán cifrados tu cuenta Usenet activa, el acceso de lectura a Cloud, las claves de metadatos y tu cuenta Marea. Confirma que es tu ordenador.',
        'Your active Usenet account, read-only Cloud access, metadata keys and Marea account will be copied encrypted. Confirm this is your computer.')),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t(ctx, 'Cancelar', 'Cancel'))),
      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_t(ctx, 'Continuar', 'Continue'))),
    ],
  ));
  if (accepted != true || !context.mounted) return;
  DesktopSetupSession? started;
  var finished = false;
  try {
    started = await client.startDesktopSetup(computer, phoneName: _phoneName());
    if (!context.mounted) return;
    final code = await showDialog<String>(context: context, barrierDismissible: false,
        builder: (_) => const _CodeDialog());
    if (code == null || !context.mounted) return;
    final result = await client.finishDesktopSetup(started, code, data);
    finished = true;
    var linked = false;
    if (session != null && result.accountCode != null) {
      try {
        await service.approvePair(session, result.accountCode!);
        linked = true;
      } catch (_) {}
    }
    if (context.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(linked
          ? _t(context, '${computer.name} configurado: ${result.count} archivos Cloud y tu cuenta.',
              '${computer.name} set up: ${result.count} Cloud files and your account.')
          : _t(context, 'Ajustes enviados a ${computer.name}. Inicia sesión allí con tu cuenta Marea.',
              'Settings sent to ${computer.name}. Sign in there with your Marea account.'))));
    }
  } catch (error) {
    if (context.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(_error(context, error))));
    }
  } finally {
    if (started != null && !finished) {
      try { await client.cancelDesktopSetup(started); } catch (_) {}
    }
  }
}

String _phoneName() {
  try {
    if (Platform.isIOS) return 'iPhone';
    if (Platform.isAndroid) return 'Android';
  } catch (_) {}
  return 'Marea';
}

String _error(BuildContext context, Object error) {
  if (error is RemoteException) {
    if (error.message == 'invalid setup code') {
      return _t(context, 'Código incorrecto. No se ha enviado nada; vuelve a empezar.',
          'Incorrect code. Nothing was sent; start again.');
    }
    if (error.status == 409) {
      return _t(context, 'El ordenador ya está configurándose. Espera o cancela allí.',
          'The computer is already being set up. Wait or cancel there.');
    }
    if (error.status == 426 || error.status == 404) {
      return _t(context, 'Actualiza Marea en el móvil y en el ordenador a la misma versión.',
          'Update Marea on the phone and the computer to the same version.');
    }
    if (error.status == 403 || error.status == 410) {
      return _t(context, 'La sesión ha caducado. Vuelve a empezar.', 'Session expired. Start again.');
    }
    if (error.status == 422) {
      return _t(context, 'El ordenador no pudo guardar los ajustes. Comprueba su conexión e inténtalo de nuevo.',
          'The computer could not save the settings. Check its connection and try again.');
    }
  }
  if (error is TimeoutException || error is SocketException) {
    return _t(context, 'El ordenador no responde. Comprueba que muestra «Configurar con el móvil» y que estáis en la misma Wi-Fi.',
        'The computer is not responding. Check it shows «Set up with your phone» and you share the Wi-Fi.');
  }
  return _t(context, 'No se pudo configurar el ordenador. Comprueba la red y las versiones.',
      'Could not set up the computer. Check the network and versions.');
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog();
  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final controller = TextEditingController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = DeviceSetupChallenge.normalizeCode(controller.text);
    final valid = RegExp(r'^\d{6}$').hasMatch(code);
    return AlertDialog(
      title: Text(_t(context, 'Código del ordenador', 'Computer code')),
      content: TextField(
        key: const ValueKey('desktop-setup-code'),
        controller: controller, autofocus: true, autocorrect: false,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9\s-]'))],
        enableSuggestions: false, textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineMedium?.copyWith(letterSpacing: 6),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: _t(context, '6 dígitos de la pantalla', '6 digits from the screen'),
          helperText: _t(context, 'Si no coincide no se envía nada.', 'If it does not match, nothing is sent.'),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(_t(context, 'Cancelar', 'Cancel'))),
        FilledButton(onPressed: valid ? () => Navigator.pop(context, code) : null,
            child: Text(_t(context, 'Enviar cifrado', 'Send encrypted'))),
      ],
    );
  }
}

/// Lists computers on the Wi-Fi waiting for setup (TVs are not shown), with
/// a manual address for networks that block the scan.
class _ComputerPicker extends StatefulWidget {
  const _ComputerPicker({required this.client});
  final MareaRemoteClient client;
  @override
  State<_ComputerPicker> createState() => _ComputerPickerState();
}

class _ComputerPickerState extends State<_ComputerPicker> {
  final _found = <String, MareaTv>{};
  final _ip = TextEditingController();
  StreamSubscription<MareaTv>? _scan;
  bool _scanning = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    unawaited(_scan?.cancel());
    setState(() { _scanning = true; _error = null; });
    _scan = widget.client.discover().listen((device) {
      if (device.desktopSetup && mounted) setState(() => _found[device.id] = device);
    }, onDone: () {
      if (mounted) setState(() => _scanning = false);
    });
  }

  Future<void> _manual() async {
    final host = _ip.text.trim();
    if (InternetAddress.tryParse(host) == null) {
      setState(() => _error = _t(context, 'Dirección IP no válida.', 'Invalid IP address.'));
      return;
    }
    final device = await widget.client.hello(host, timeout: const Duration(seconds: 3));
    if (!mounted) return;
    if (device == null || !device.desktopSetup) {
      setState(() => _error = _t(context,
          'No hay ningún ordenador esperando en esa dirección.', 'No computer is waiting at that address.'));
      return;
    }
    Navigator.pop(context, device);
  }

  @override
  void dispose() {
    unawaited(_scan?.cancel());
    _ip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_t(context, 'Configurar ordenador', 'Set up a computer'),
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(_t(context,
            'En el ordenador abre Marea y pulsa «Configurar con el móvil». Debe estar en tu misma Wi-Fi.',
            'On the computer open Marea and choose «Set up with your phone». It must be on your Wi-Fi.'),
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 14),
        for (final device in _found.values)
          ListTile(
            leading: const Icon(Icons.computer_rounded, color: MareaColors.coral),
            title: Text(device.name),
            subtitle: Text(device.host),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pop(context, device),
          ),
        if (_scanning)
          ListTile(
            leading: const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.4)),
            title: Text(_t(context, 'Buscando en la red…', 'Searching the network…')),
          )
        else if (_found.isEmpty)
          ListTile(
            leading: const Icon(Icons.wifi_find_rounded),
            title: Text(_t(context, 'No se encontró ningún ordenador', 'No computer found')),
            trailing: TextButton(onPressed: _start, child: Text(_t(context, 'Reintentar', 'Retry'))),
          ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: TextField(
            controller: _ip,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: _t(context, 'O escribe la IP que muestra el ordenador', 'Or type the IP shown on the computer'),
              errorText: _error,
            ),
            onSubmitted: (_) => _manual(),
          )),
          const SizedBox(width: 10),
          FilledButton(onPressed: _manual, child: Text(_t(context, 'Conectar', 'Connect'))),
        ]),
      ]),
    );
  }
}

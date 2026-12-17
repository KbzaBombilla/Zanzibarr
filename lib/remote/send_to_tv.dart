import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../player/playback_history.dart';
import '../theme/marea_theme.dart';
import 'library_sync.dart';
import 'device_setup_settings.dart';
import 'device_setup_crypto.dart';
import 'remote_client.dart';
import 'remote_protocol.dart';

/// Whether this build shows "Enviar a la TV" (phones; never on the TV app).
abstract final class SendToTv {
  static bool enabled = false;

  /// Test hook: replaces the network client.
  static MareaRemoteClient Function() clientFactory = MareaRemoteClient.new;
}

String _t(BuildContext context, String es, String en) =>
    Localizations.localeOf(context).languageCode == 'es' ? es : en;

/// Lets the user pick a Marea TV, pairs if needed, sends the title and opens
/// the remote control.
Future<void> showSendToTv(
  BuildContext context, {
  required String nzbPath,
  required String title,
  String? entryKey,
}) async {
  final client = SendToTv.clientFactory();
  final tv = await pickMareaTv(context, client);
  if (tv == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final nzb = await File(nzbPath).readAsBytes();
    final sidecar = File('${nzbPath.substring(0, nzbPath.length - 4)}.manifest.json');
    final manifest = await sidecar.exists() ? await sidecar.readAsString() : null;
    var position = Duration.zero;
    try {
      final history = await PlaybackHistoryStore().entryFor(nzbPath, entryKey: entryKey);
      if (history != null && !history.isCompleted) position = history.position;
    } catch (_) {
      // Without history the TV simply starts from the beginning.
    }
    await client.play(
      tv,
      RemotePlayRequest(
        nzbName: nzbPath.split(RegExp(r'[\\/]')).last,
        nzb: nzb,
        manifest: manifest,
        entryKey: entryKey,
        position: position,
      ),
    );
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => RemoteControlScreen(
        client: client,
        tv: tv,
        title: title,
        nzbPath: nzbPath,
        entryKey: entryKey,
      ),
    ));
  } catch (error) {
    if (!context.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(_t(
      context,
      'No se pudo enviar a ${tv.name}. Comprueba que Marea está abierta en la tele.',
      'Could not send to ${tv.name}. Make sure Marea is open on the TV.',
    ))));
  }
}

/// Configure a TV with a separately authorized encrypted transfer.
Future<void> showConfigureMareaTv(BuildContext context) async {
  final client = SendToTv.clientFactory();
  final messenger = ScaffoldMessenger.of(context);
  final settings = DeviceSetupSettings();
  Map<String, Object?> data;
  try {
    data = await settings.capture();
  } catch (_) {
    if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(_t(context,
      'Conecta primero tu proveedor y Biblioteca Cloud.', 'Connect your provider and Cloud library first.'))));
    return;
  }
  if (!context.mounted) return;
  final tv = await pickMareaTv(context, client);
  if (tv == null || !context.mounted) return;
  final accepted = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
    title: Text(_t(ctx, 'Configurar ${tv.name}', 'Set up ${tv.name}')),
    content: Text(_t(ctx,
      'Se copiarán tu cuenta Usenet activa, el acceso de lectura a Cloud, las claves de metadatos y preferencias compatibles. Confirma que es tu televisión.',
      'Your active Usenet account, read-only Cloud access, metadata keys and compatible preferences will be copied. Confirm that this is your TV.')),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t(ctx, 'Cancelar', 'Cancel'))),
      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_t(ctx, 'Continuar', 'Continue'))),
    ],
  ));
  if (accepted != true || !context.mounted) return;
  DeviceSetupChallenge? challenge;
  try {
    final session = await client.startDeviceSetup(tv);
    challenge = session;
    if (!context.mounted) return;
    final code = await showDialog<String>(context: context, barrierDismissible: false,
      builder: (_) => const _DeviceSetupCodeDialog());
    if (code == null || !context.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(_t(context,
      'Configurando la televisión…', 'Configuring the TV…'))));
    final count = await client.finishDeviceSetup(tv, session, code, data);
    if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(_t(context,
      'Marea TV configurada: $count archivos Cloud.', 'Marea TV configured: $count Cloud files.'))));
  } catch (_) {
    if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(_t(context,
      'No se pudo configurar la TV. Comprueba el código, la red y que ambas apps estén actualizadas.',
      'Could not set up TV. Check the code, network and that both apps are updated.'))));
  } finally {
    if (challenge != null) {
      try { await client.cancelDeviceSetup(tv, challenge); } catch (_) {}
    }
  }
}

class _DeviceSetupCodeDialog extends StatefulWidget {
  const _DeviceSetupCodeDialog();
  @override
  State<_DeviceSetupCodeDialog> createState() => _DeviceSetupCodeDialogState();
}
class _DeviceSetupCodeDialogState extends State<_DeviceSetupCodeDialog> {
  final controller = TextEditingController();
  @override
  void dispose() { controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final code = DeviceSetupChallenge.normalizeCode(controller.text);
    final valid = RegExp(r'^[a-f0-9]{24}
Future<PairedTv?> pickMareaTv(BuildContext context, MareaRemoteClient client) =>
    showModalBottomSheet<PairedTv>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _TvPickerSheet(client: client),
    );

class _TvPickerSheet extends StatefulWidget {
  const _TvPickerSheet({required this.client});
  final MareaRemoteClient client;

  @override
  State<_TvPickerSheet> createState() => _TvPickerSheetState();
}

class _TvPickerSheetState extends State<_TvPickerSheet> {
  final Map<String, PairedTv> _paired = {};
  final Map<String, MareaTv> _found = {};
  StreamSubscription<MareaTv>? _scan;
  bool _scanning = true;
  RemotePairing? _pairing;
  String? _error;
  bool _busy = false;
  final _codeController = TextEditingController();
  final _ipController = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    for (final tv in await widget.client.store.paired()) {
      _paired[tv.id] = tv;
    }
    if (mounted) setState(() {});
    _startScan();
  }

  void _startScan() {
    unawaited(_scan?.cancel());
    setState(() => _scanning = true);
    _scan = widget.client.discover().listen(
      _onFound,
      onDone: () {
        if (mounted) setState(() => _scanning = false);
      },
    );
  }

  void _onFound(MareaTv tv) {
    if (!mounted) return;
    setState(() {
      _found[tv.id] = tv;
      final paired = _paired[tv.id];
      if (paired != null && (paired.host != tv.host || paired.port != tv.port)) {
        final moved = paired.withHost(tv.host, tv.port);
        _paired[tv.id] = moved;
        unawaited(widget.client.store.save(moved));
      }
    });
  }

  @override
  void dispose() {
    unawaited(_scan?.cancel());
    _codeController.dispose();
    _ipController.dispose();
    super.dispose();
  }

  Future<void> _tap(MareaTv tv) async {
    final paired = _paired[tv.id];
    if (paired != null) {
      Navigator.of(context).pop(paired);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final pairing = await widget.client.startPairing(tv, phoneName: _phoneName());
      if (mounted) setState(() => _pairing = pairing);
    } catch (_) {
      if (mounted) setState(() => _error = _t(context, 'La tele no responde.', 'The TV does not respond.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _phoneName() {
    if (Platform.isIOS) return 'iPhone';
    if (Platform.isAndroid) return 'Android';
    return 'Marea';
  }

  Future<void> _finishPairing() async {
    final pairing = _pairing;
    final code = _codeController.text.replaceAll(RegExp(r'\D'), '');
    if (pairing == null || code.length != 6) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final tv = await widget.client.finishPairing(pairing, code);
      if (mounted) Navigator.of(context).pop(tv);
    } on RemoteException catch (error) {
      if (!mounted) return;
      setState(() {
        _codeController.clear();
        if (error.status == 403) {
          _error = _t(context, 'Código incorrecto.', 'Wrong code.');
        } else {
          _pairing = null;
          _error = _t(context, 'El emparejado caducó. Vuelve a intentarlo.', 'Pairing expired. Try again.');
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = _t(context, 'La tele no responde.', 'The TV does not respond.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _manual() async {
    final host = _ipController.text.trim();
    if (host.isEmpty) return;
    setState(() => _busy = true);
    final tv = await widget.client.hello(host, timeout: const Duration(seconds: 3));
    if (!mounted) return;
    setState(() => _busy = false);
    if (tv == null) {
      setState(() => _error = _t(context, 'No hay ninguna Marea TV en $host.', 'No Marea TV at $host.'));
      return;
    }
    _onFound(tv);
  }

  Future<void> _forget(PairedTv tv) async {
    try {
      await widget.client.unpair(tv);
    } catch (_) {
      await widget.client.store.remove(tv.id);
    }
    // A later pairing starts a full copy again.
    await LibrarySyncLedger().clear(tv.id);
    if (mounted) setState(() => _paired.remove(tv.id));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pairing = _pairing;
    final tvs = <MareaTv>[
      ..._paired.values,
      for (final tv in _found.values)
        if (!_paired.containsKey(tv.id)) tv,
    ];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Row(children: [
                const MareaMark(size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    pairing == null
                        ? _t(context, 'Enviar a la TV', 'Send to TV')
                        : _t(context, 'Emparejar con ${pairing.tv.name}', 'Pair with ${pairing.tv.name}'),
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              if (pairing != null) ...[
                Text(_t(context,
                    'Escribe el código de 6 cifras que aparece en la tele.',
                    'Enter the 6-digit code shown on the TV.')),
                const SizedBox(height: 16),
                TextField(
                  controller: _codeController,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(letterSpacing: 8),
                  decoration: const InputDecoration(hintText: '000000'),
                  onSubmitted: (_) => unawaited(_finishPairing()),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : () => unawaited(_finishPairing()),
                  child: Text(_t(context, 'Emparejar', 'Pair')),
                ),
              ] else ...[
                Text(
                  _t(context,
                      'La tele descarga el título por sí misma con su cuenta de Usenet: calidad original, sin pasar por el móvil.',
                      'The TV streams the title itself with its own Usenet account: original quality, not through the phone.'),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                for (final tv in tvs)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.tv_rounded),
                    title: Text(tv.name),
                    subtitle: Text(_paired.containsKey(tv.id)
                        ? (_found.containsKey(tv.id)
                            ? _t(context, 'Emparejada · disponible', 'Paired · available')
                            : _t(context, 'Emparejada · ${tv.host}', 'Paired · ${tv.host}'))
                        : _t(context, 'Toca para emparejar', 'Tap to pair')),
                    trailing: _paired[tv.id] == null
                        ? null
                        : IconButton(
                            tooltip: _t(context, 'Olvidar esta tele', 'Forget this TV'),
                            icon: const Icon(Icons.link_off_rounded),
                            onPressed: () => unawaited(_forget(_paired[tv.id]!)),
                          ),
                    onTap: _busy ? null : () => unawaited(_tap(tv)),
                  ),
                if (_scanning)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(children: [
                      const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: 12),
                      Expanded(child: Text(_t(context, 'Buscando Marea TV en tu Wi-Fi…', 'Looking for Marea TV on your Wi-Fi…'))),
                    ]),
                  )
                else if (tvs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(_t(context,
                        'No se encontró ninguna. Abre Marea en la tele, conéctala a la misma Wi-Fi y vuelve a buscar.',
                        'None found. Open Marea on the TV, join the same Wi-Fi and search again.')),
                  ),
                if (!_scanning)
                  TextButton.icon(
                    onPressed: _startScan,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(_t(context, 'Buscar de nuevo', 'Search again')),
                  ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(_t(context, 'Introducir la IP de la tele', 'Enter the TV IP address')),
                  children: [
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _ipController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(hintText: '192.168.1.40'),
                          onSubmitted: (_) => unawaited(_manual()),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _busy ? null : () => unawaited(_manual()),
                        child: Text(_t(context, 'Conectar', 'Connect')),
                      ),
                    ]),
                  ],
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Remote control for a title playing on a Marea TV.
class RemoteControlScreen extends StatefulWidget {
  const RemoteControlScreen({
    super.key,
    required this.client,
    required this.tv,
    required this.title,
    required this.nzbPath,
    this.entryKey,
    this.pollInterval = const Duration(seconds: 1),
  });

  final MareaRemoteClient client;
  final PairedTv tv;
  final String title;
  final String nzbPath;
  final String? entryKey;
  final Duration pollInterval;

  @override
  State<RemoteControlScreen> createState() => _RemoteControlScreenState();
}

class _RemoteControlScreenState extends State<RemoteControlScreen> {
  RemoteStatus _status = const RemoteStatus(active: true, buffering: true);
  RemoteStatus? _lastActive;
  Timer? _timer;
  bool _offline = false;
  double? _dragging;

  @override
  void initState() {
    super.initState();
    unawaited(_poll());
    _timer = Timer.periodic(widget.pollInterval, (_) => unawaited(_poll()));
  }

  Future<void> _poll() async {
    try {
      final status = await widget.client.status(widget.tv);
      if (!mounted) return;
      setState(() {
        _status = status;
        _offline = false;
        if (status.active && status.duration > Duration.zero) _lastActive = status;
      });
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    }
  }

  Future<void> _send(RemoteAction action, {Duration? position}) async {
    try {
      await widget.client.control(widget.tv, action, position: position);
      await _poll();
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    // Keep "Seguir viendo" on the phone in step with what was watched on TV.
    final last = _lastActive;
    if (last != null) {
      unawaited(PlaybackHistoryStore().save(PlaybackHistoryEntry(
        nzbPath: widget.nzbPath,
        entryKey: widget.entryKey,
        title: widget.title,
        positionSeconds: last.position.inMilliseconds / 1000,
        durationSeconds: last.duration.inMilliseconds / 1000,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      )).catchError((Object _) {}));
    }
    super.dispose();
  }

  String _clock(Duration d) {
    final h = d.inHours, m = d.inMinutes.remainder(60), s = d.inSeconds.remainder(60);
    final mm = m.toString().padLeft(2, '0'), ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = _status;
    final duration = status.duration;
    final max = duration.inMilliseconds > 0 ? duration.inMilliseconds.toDouble() : 1.0;
    final value = (_dragging ?? status.position.inMilliseconds.toDouble()).clamp(0.0, max);
    final ended = !status.active && _lastActive != null;
    return Scaffold(
      appBar: AppBar(title: Text(widget.tv.name)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              const Center(child: MareaMark(size: 72)),
              const SizedBox(height: 24),
              Text(widget.title, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                _offline
                    ? _t(context, 'Sin conexión con la tele', 'TV not reachable')
                    : ended
                        ? _t(context, 'Reproducción terminada en la tele', 'Playback ended on the TV')
                        : status.buffering
                            ? _t(context, 'Cargando en la tele…', 'Loading on the TV…')
                            : (status.playing
                                ? _t(context, 'Reproduciendo en la tele', 'Playing on the TV')
                                : _t(context, 'En pausa', 'Paused')),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: _offline ? theme.colorScheme.error : MareaColors.lagoon,
                ),
              ),
              const Spacer(),
              Slider(
                value: value,
                max: max,
                onChanged: duration > Duration.zero ? (v) => setState(() => _dragging = v) : null,
                onChangeEnd: (v) {
                  setState(() => _dragging = null);
                  unawaited(_send(RemoteAction.seek, position: Duration(milliseconds: v.round())));
                },
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(children: [
                  Text(_clock(Duration(milliseconds: value.round()))),
                  const Spacer(),
                  Text(_clock(duration)),
                ]),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    iconSize: 40,
                    tooltip: _t(context, 'Retroceder 10 s', 'Back 10 s'),
                    icon: const Icon(Icons.replay_10_rounded),
                    onPressed: () => unawaited(_send(RemoteAction.seek,
                        position: status.position - const Duration(seconds: 10) < Duration.zero
                            ? Duration.zero
                            : status.position - const Duration(seconds: 10))),
                  ),
                  const SizedBox(width: 20),
                  IconButton.filled(
                    iconSize: 48,
                    tooltip: status.playing ? _t(context, 'Pausa', 'Pause') : _t(context, 'Reproducir', 'Play'),
                    icon: Icon(status.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                    onPressed: () => unawaited(_send(status.playing ? RemoteAction.pause : RemoteAction.play)),
                  ),
                  const SizedBox(width: 20),
                  IconButton(
                    iconSize: 40,
                    tooltip: _t(context, 'Avanzar 30 s', 'Forward 30 s'),
                    icon: const Icon(Icons.forward_30_rounded),
                    onPressed: () => unawaited(_send(RemoteAction.seek,
                        position: status.position + const Duration(seconds: 30))),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: () async {
                  await _send(RemoteAction.stop);
                  if (context.mounted) Navigator.of(context).pop();
                },
                icon: const Icon(Icons.stop_rounded),
                label: Text(_t(context, 'Detener en la tele', 'Stop on the TV')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
).hasMatch(code);
    return AlertDialog(
      title: Text(_t(context, 'Código seguro de la TV', 'Secure TV code')),
      content: TextField(
        controller: controller, autofocus: true, autocorrect: false,
        enableSuggestions: false, obscureText: true,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: _t(context, '24 caracteres de la pantalla', '24 characters from the screen'),
          helperText: _t(context, 'Se permiten espacios.', 'Spaces are allowed.'),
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

/// Lets the user pick a Marea TV on the network, pairing it if needed.
Future<PairedTv?> pickMareaTv(BuildContext context, MareaRemoteClient client) =>
    showModalBottomSheet<PairedTv>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _TvPickerSheet(client: client),
    );

class _TvPickerSheet extends StatefulWidget {
  const _TvPickerSheet({required this.client});
  final MareaRemoteClient client;

  @override
  State<_TvPickerSheet> createState() => _TvPickerSheetState();
}

class _TvPickerSheetState extends State<_TvPickerSheet> {
  final Map<String, PairedTv> _paired = {};
  final Map<String, MareaTv> _found = {};
  StreamSubscription<MareaTv>? _scan;
  bool _scanning = true;
  RemotePairing? _pairing;
  String? _error;
  bool _busy = false;
  final _codeController = TextEditingController();
  final _ipController = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    for (final tv in await widget.client.store.paired()) {
      _paired[tv.id] = tv;
    }
    if (mounted) setState(() {});
    _startScan();
  }

  void _startScan() {
    unawaited(_scan?.cancel());
    setState(() => _scanning = true);
    _scan = widget.client.discover().listen(
      _onFound,
      onDone: () {
        if (mounted) setState(() => _scanning = false);
      },
    );
  }

  void _onFound(MareaTv tv) {
    if (!mounted) return;
    setState(() {
      _found[tv.id] = tv;
      final paired = _paired[tv.id];
      if (paired != null && (paired.host != tv.host || paired.port != tv.port)) {
        final moved = paired.withHost(tv.host, tv.port);
        _paired[tv.id] = moved;
        unawaited(widget.client.store.save(moved));
      }
    });
  }

  @override
  void dispose() {
    unawaited(_scan?.cancel());
    _codeController.dispose();
    _ipController.dispose();
    super.dispose();
  }

  Future<void> _tap(MareaTv tv) async {
    final paired = _paired[tv.id];
    if (paired != null) {
      Navigator.of(context).pop(paired);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final pairing = await widget.client.startPairing(tv, phoneName: _phoneName());
      if (mounted) setState(() => _pairing = pairing);
    } catch (_) {
      if (mounted) setState(() => _error = _t(context, 'La tele no responde.', 'The TV does not respond.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _phoneName() {
    if (Platform.isIOS) return 'iPhone';
    if (Platform.isAndroid) return 'Android';
    return 'Marea';
  }

  Future<void> _finishPairing() async {
    final pairing = _pairing;
    final code = _codeController.text.replaceAll(RegExp(r'\D'), '');
    if (pairing == null || code.length != 6) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final tv = await widget.client.finishPairing(pairing, code);
      if (mounted) Navigator.of(context).pop(tv);
    } on RemoteException catch (error) {
      if (!mounted) return;
      setState(() {
        _codeController.clear();
        if (error.status == 403) {
          _error = _t(context, 'Código incorrecto.', 'Wrong code.');
        } else {
          _pairing = null;
          _error = _t(context, 'El emparejado caducó. Vuelve a intentarlo.', 'Pairing expired. Try again.');
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = _t(context, 'La tele no responde.', 'The TV does not respond.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _manual() async {
    final host = _ipController.text.trim();
    if (host.isEmpty) return;
    setState(() => _busy = true);
    final tv = await widget.client.hello(host, timeout: const Duration(seconds: 3));
    if (!mounted) return;
    setState(() => _busy = false);
    if (tv == null) {
      setState(() => _error = _t(context, 'No hay ninguna Marea TV en $host.', 'No Marea TV at $host.'));
      return;
    }
    _onFound(tv);
  }

  Future<void> _forget(PairedTv tv) async {
    try {
      await widget.client.unpair(tv);
    } catch (_) {
      await widget.client.store.remove(tv.id);
    }
    // A later pairing starts a full copy again.
    await LibrarySyncLedger().clear(tv.id);
    if (mounted) setState(() => _paired.remove(tv.id));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pairing = _pairing;
    final tvs = <MareaTv>[
      ..._paired.values,
      for (final tv in _found.values)
        if (!_paired.containsKey(tv.id)) tv,
    ];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              Row(children: [
                const MareaMark(size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    pairing == null
                        ? _t(context, 'Enviar a la TV', 'Send to TV')
                        : _t(context, 'Emparejar con ${pairing.tv.name}', 'Pair with ${pairing.tv.name}'),
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              if (pairing != null) ...[
                Text(_t(context,
                    'Escribe el código de 6 cifras que aparece en la tele.',
                    'Enter the 6-digit code shown on the TV.')),
                const SizedBox(height: 16),
                TextField(
                  controller: _codeController,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(letterSpacing: 8),
                  decoration: const InputDecoration(hintText: '000000'),
                  onSubmitted: (_) => unawaited(_finishPairing()),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : () => unawaited(_finishPairing()),
                  child: Text(_t(context, 'Emparejar', 'Pair')),
                ),
              ] else ...[
                Text(
                  _t(context,
                      'La tele descarga el título por sí misma con su cuenta de Usenet: calidad original, sin pasar por el móvil.',
                      'The TV streams the title itself with its own Usenet account: original quality, not through the phone.'),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                for (final tv in tvs)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.tv_rounded),
                    title: Text(tv.name),
                    subtitle: Text(_paired.containsKey(tv.id)
                        ? (_found.containsKey(tv.id)
                            ? _t(context, 'Emparejada · disponible', 'Paired · available')
                            : _t(context, 'Emparejada · ${tv.host}', 'Paired · ${tv.host}'))
                        : _t(context, 'Toca para emparejar', 'Tap to pair')),
                    trailing: _paired[tv.id] == null
                        ? null
                        : IconButton(
                            tooltip: _t(context, 'Olvidar esta tele', 'Forget this TV'),
                            icon: const Icon(Icons.link_off_rounded),
                            onPressed: () => unawaited(_forget(_paired[tv.id]!)),
                          ),
                    onTap: _busy ? null : () => unawaited(_tap(tv)),
                  ),
                if (_scanning)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(children: [
                      const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: 12),
                      Expanded(child: Text(_t(context, 'Buscando Marea TV en tu Wi-Fi…', 'Looking for Marea TV on your Wi-Fi…'))),
                    ]),
                  )
                else if (tvs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(_t(context,
                        'No se encontró ninguna. Abre Marea en la tele, conéctala a la misma Wi-Fi y vuelve a buscar.',
                        'None found. Open Marea on the TV, join the same Wi-Fi and search again.')),
                  ),
                if (!_scanning)
                  TextButton.icon(
                    onPressed: _startScan,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(_t(context, 'Buscar de nuevo', 'Search again')),
                  ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(_t(context, 'Introducir la IP de la tele', 'Enter the TV IP address')),
                  children: [
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _ipController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(hintText: '192.168.1.40'),
                          onSubmitted: (_) => unawaited(_manual()),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _busy ? null : () => unawaited(_manual()),
                        child: Text(_t(context, 'Conectar', 'Connect')),
                      ),
                    ]),
                  ],
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Remote control for a title playing on a Marea TV.
class RemoteControlScreen extends StatefulWidget {
  const RemoteControlScreen({
    super.key,
    required this.client,
    required this.tv,
    required this.title,
    required this.nzbPath,
    this.entryKey,
    this.pollInterval = const Duration(seconds: 1),
  });

  final MareaRemoteClient client;
  final PairedTv tv;
  final String title;
  final String nzbPath;
  final String? entryKey;
  final Duration pollInterval;

  @override
  State<RemoteControlScreen> createState() => _RemoteControlScreenState();
}

class _RemoteControlScreenState extends State<RemoteControlScreen> {
  RemoteStatus _status = const RemoteStatus(active: true, buffering: true);
  RemoteStatus? _lastActive;
  Timer? _timer;
  bool _offline = false;
  double? _dragging;

  @override
  void initState() {
    super.initState();
    unawaited(_poll());
    _timer = Timer.periodic(widget.pollInterval, (_) => unawaited(_poll()));
  }

  Future<void> _poll() async {
    try {
      final status = await widget.client.status(widget.tv);
      if (!mounted) return;
      setState(() {
        _status = status;
        _offline = false;
        if (status.active && status.duration > Duration.zero) _lastActive = status;
      });
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    }
  }

  Future<void> _send(RemoteAction action, {Duration? position}) async {
    try {
      await widget.client.control(widget.tv, action, position: position);
      await _poll();
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    // Keep "Seguir viendo" on the phone in step with what was watched on TV.
    final last = _lastActive;
    if (last != null) {
      unawaited(PlaybackHistoryStore().save(PlaybackHistoryEntry(
        nzbPath: widget.nzbPath,
        entryKey: widget.entryKey,
        title: widget.title,
        positionSeconds: last.position.inMilliseconds / 1000,
        durationSeconds: last.duration.inMilliseconds / 1000,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      )).catchError((Object _) {}));
    }
    super.dispose();
  }

  String _clock(Duration d) {
    final h = d.inHours, m = d.inMinutes.remainder(60), s = d.inSeconds.remainder(60);
    final mm = m.toString().padLeft(2, '0'), ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = _status;
    final duration = status.duration;
    final max = duration.inMilliseconds > 0 ? duration.inMilliseconds.toDouble() : 1.0;
    final value = (_dragging ?? status.position.inMilliseconds.toDouble()).clamp(0.0, max);
    final ended = !status.active && _lastActive != null;
    return Scaffold(
      appBar: AppBar(title: Text(widget.tv.name)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              const Center(child: MareaMark(size: 72)),
              const SizedBox(height: 24),
              Text(widget.title, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                _offline
                    ? _t(context, 'Sin conexión con la tele', 'TV not reachable')
                    : ended
                        ? _t(context, 'Reproducción terminada en la tele', 'Playback ended on the TV')
                        : status.buffering
                            ? _t(context, 'Cargando en la tele…', 'Loading on the TV…')
                            : (status.playing
                                ? _t(context, 'Reproduciendo en la tele', 'Playing on the TV')
                                : _t(context, 'En pausa', 'Paused')),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: _offline ? theme.colorScheme.error : MareaColors.lagoon,
                ),
              ),
              const Spacer(),
              Slider(
                value: value,
                max: max,
                onChanged: duration > Duration.zero ? (v) => setState(() => _dragging = v) : null,
                onChangeEnd: (v) {
                  setState(() => _dragging = null);
                  unawaited(_send(RemoteAction.seek, position: Duration(milliseconds: v.round())));
                },
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(children: [
                  Text(_clock(Duration(milliseconds: value.round()))),
                  const Spacer(),
                  Text(_clock(duration)),
                ]),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    iconSize: 40,
                    tooltip: _t(context, 'Retroceder 10 s', 'Back 10 s'),
                    icon: const Icon(Icons.replay_10_rounded),
                    onPressed: () => unawaited(_send(RemoteAction.seek,
                        position: status.position - const Duration(seconds: 10) < Duration.zero
                            ? Duration.zero
                            : status.position - const Duration(seconds: 10))),
                  ),
                  const SizedBox(width: 20),
                  IconButton.filled(
                    iconSize: 48,
                    tooltip: status.playing ? _t(context, 'Pausa', 'Pause') : _t(context, 'Reproducir', 'Play'),
                    icon: Icon(status.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                    onPressed: () => unawaited(_send(status.playing ? RemoteAction.pause : RemoteAction.play)),
                  ),
                  const SizedBox(width: 20),
                  IconButton(
                    iconSize: 40,
                    tooltip: _t(context, 'Avanzar 30 s', 'Forward 30 s'),
                    icon: const Icon(Icons.forward_30_rounded),
                    onPressed: () => unawaited(_send(RemoteAction.seek,
                        position: status.position + const Duration(seconds: 30))),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: () async {
                  await _send(RemoteAction.stop);
                  if (context.mounted) Navigator.of(context).pop();
                },
                icon: const Icon(Icons.stop_rounded),
                label: Text(_t(context, 'Detener en la tele', 'Stop on the TV')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

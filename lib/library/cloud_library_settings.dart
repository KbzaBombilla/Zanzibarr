import 'package:flutter/material.dart';
import 'cloud_library.dart';

class CloudLibrarySettings extends StatefulWidget {
  const CloudLibrarySettings({super.key});
  @override
  State<CloudLibrarySettings> createState() => _CloudLibrarySettingsState();
}

class _CloudLibrarySettingsState extends State<CloudLibrarySettings> {
  final _endpoint = TextEditingController();
  final _token = TextEditingController();
  final _cloud = CloudLibrary.shared;
  bool _busy = true;
  String? _message;
  CloudCatalog? _catalog;
  bool _connected = false;
  bool _pending = false;

  bool get _es => Localizations.localeOf(context).languageCode == 'es';
  String _t(String es, String en) => _es ? es : en;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final config = await _cloud.config();
      final pending = await _cloud.pendingConfig();
      final catalog = await _cloud.cachedCatalog();
      if (!mounted) return;
      final hasPending = pending != null && (pending.endpoint.origin != config?.endpoint.origin ||
        pending.token != config?.token);
      final formConfig = hasPending ? pending : config;
      _endpoint.text = formConfig?.endpoint.origin ?? '';
      _token.text = formConfig?.token ?? '';
      setState(() {
        _connected = config != null; _catalog = catalog; _pending = hasPending;
        if (hasPending) _message = _t('Configuración recibida del móvil. Pulsa Conectar y actualizar para verificarla.',
          'Configuration received from phone. Tap Connect and refresh to verify.');
      });
    } catch (_) {
      if (mounted) setState(() => _message = _t('No se pudo leer la configuración', 'Could not load configuration'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connect() async {
    setState(() { _busy = true; _message = null; });
    try {
      final count = await _cloud.connect(CloudLibraryConfig(_endpoint.text, _token.text.trim()));
      final catalog = await _cloud.cachedCatalog();
      if (mounted) setState(() {
        _connected = true;
        _pending = false;
        _catalog = catalog;
        _message = _t('Biblioteca conectada: $count archivos', 'Library connected: $count files');
      });
    } catch (error) {
      if (mounted) setState(() => _message = error is CloudConnectionException
        ? cloudFailureText(error.reason, spanish: _es)
        : _t('No se pudo conectar. Verifica la URL HTTPS y el token.', 'Connection failed. Check HTTPS URL and token.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnect() async {
    setState(() => _busy = true);
    try {
      await _cloud.disconnect();
      if (mounted) setState(() {
        _connected = false; _pending = false; _catalog = null; _token.clear();
        _message = _t('Biblioteca desconectada', 'Library disconnected');
      });
    } catch (_) {
      if (mounted) setState(() => _message = _t('No se pudo desconectar', 'Could not disconnect'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _discardPending() async {
    setState(() { _busy = true; _message = null; });
    try {
      await _cloud.clearPending();
      await _load();
    } catch (_) {
      if (mounted) setState(() {
        _busy = false;
        _message = _t('No se pudo borrar la configuración pendiente.', 'Could not discard pending configuration.');
      });
    }
  }

  @override
  void dispose() {
    _endpoint.dispose();
    _token.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_t('Biblioteca Cloud', 'Cloud library'))),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      const Icon(Icons.cloud_outlined, size: 46),
      const SizedBox(height: 12),
      Text(_t('Tu biblioteca privada en todos tus dispositivos.', 'Your private library on all your devices.'),
        style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      Text(_t('Usa la URL HTTPS del Worker y su token de lectura. Nunca introduzcas aquí las claves administrativas de R2.', 'Use the HTTPS Worker URL and its read token. Never enter R2 administrative credentials here.')),
      const SizedBox(height: 20),
      TextField(controller: _endpoint, enabled: !_busy, keyboardType: TextInputType.url,
        autocorrect: false, decoration: const InputDecoration(labelText: 'Worker URL', hintText: 'https://…workers.dev')),
      const SizedBox(height: 12),
      TextField(controller: _token, enabled: !_busy, obscureText: true,
        autocorrect: false, enableSuggestions: false,
        decoration: InputDecoration(labelText: _t('Token de lectura', 'Read token'))),
      const SizedBox(height: 20),
      FilledButton.icon(onPressed: _busy ? null : _connect,
        icon: const Icon(Icons.cloud_sync_outlined),
        label: Text(_t('Conectar y actualizar', 'Connect and refresh'))),
      if (_busy) const LinearProgressIndicator(),
      if (_pending)
        OutlinedButton(onPressed: _busy ? null : _discardPending,
          child: Text(_t('Descartar configuración pendiente', 'Discard pending configuration'))),
      if (_connected) ...[
        const SizedBox(height: 16),
        ListTile(leading: const Icon(Icons.check_circle_outline),
          title: Text(_t('Conectada', 'Connected')),
          subtitle: Text('${_catalog?.entries.length ?? 0} ${_t('archivos', 'files')}')),
        if (_catalog != null) Text('${_t('Última actualización', 'Last refresh')}: ${_catalog!.updatedAt.toLocal()}'),
        OutlinedButton(onPressed: _busy ? null : _disconnect,
          child: Text(_t('Desconectar biblioteca', 'Disconnect library'))),
      ],
      if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_message!)),
    ]),
  );
}

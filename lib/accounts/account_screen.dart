import 'package:flutter/material.dart';

import 'account_service.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _service = AccountService();
  final _url = TextEditingController();
  final _code = TextEditingController();
  final _device = TextEditingController();
  final _profile = TextEditingController();
  AccountSession? _session;
  Map<String, dynamic>? _me;
  List<dynamic> _devices = const [];
  bool _busy = true;
  String? _message;
  String _t(String es, String en) =>
      Localizations.localeOf(context).languageCode == 'es' ? es : en;

  @override
  void initState() {
    super.initState();
    _device.text = const String.fromEnvironment('ZANZIBARR_TV_OS').isNotEmpty
        ? 'Marea TV' : 'Marea';
    _load();
  }

  Future<void> _load() async {
    try {
      final session = await _service.session();
      if (!mounted) return;
      _session = session;
      if (session != null) {
        _url.text = session.endpoint.origin;
        await _refresh(session);
      }
    } catch (error) {
      if (mounted) _message = _error(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _error(Object error) {
    if (error is AccountRequestException) {
      if (error.status == 401) return _t('Invitación o sesión no válida o caducada.',
          'Invitation or session invalid or expired.');
      if (error.status == 409) return _t('Límite alcanzado o conflicto.',
          'Limit reached or conflict.');
    }
    return _t('No se pudo completar la operación. Comprueba los datos y la conexión.',
        'Operation failed. Check the details and connection.');
  }

  Future<void> _refresh(AccountSession session) async {
    final me = await _service.me(session);
    final devices = await _service.devices(session);
    if (!mounted) return;
    setState(() {
      _me = me;
      _devices = devices['devices'] is List ? devices['devices'] as List : const [];
    });
  }

  Future<void> _perform(Future<void> Function() task) async {
    if (_busy) return;
    setState(() { _busy = true; _message = null; });
    try {
      await task();
    } catch (error) {
      if (mounted) setState(() => _message = _error(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _activate() => _perform(() async {
    final session = await _service.activate(_url.text, _code.text, _device.text);
    if (!mounted) return;
    setState(() { _session = session; _code.clear(); });
    await _refresh(session);
  });

  Future<void> _addProfile() => _perform(() async {
    final session = _session;
    if (session == null) return;
    await _service.createProfile(session, _profile.text);
    if (!mounted) return;
    _profile.clear();
    await _refresh(session);
  });

  Future<void> _revoke(String id) async {
    final session = _session;
    if (session == null || _busy) return;
    final confirm = await showDialog<bool>(context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('Cerrar esta sesión', 'Revoke this session')),
        content: Text(_t('El dispositivo necesitará una nueva invitación.',
            'The device will need a new invitation.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('Cancelar', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_t('Cerrar sesión', 'Sign out'))),
        ],
      ));
    if (confirm != true || !mounted) return;
    await _perform(() async {
      await _service.revoke(session, id);
      if (!mounted) return;
      if (id == session.sessionId) {
        setState(() { _session = null; _me = null; _devices = const []; });
      } else {
        await _refresh(session);
      }
    });
  }

  @override
  void dispose() {
    _url.dispose(); _code.dispose(); _device.dispose(); _profile.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final profiles = _me?['profiles'];
    return Scaffold(
      appBar: AppBar(title: Text(_t('Cuenta Marea', 'Marea account'))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (_busy) const LinearProgressIndicator(),
        if (session == null) ...[
          Text(_t('Acceso privado mediante invitación', 'Private invitation access'),
            style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Text(_t('Solicita una invitación de un solo uso al administrador. No uses las claves de Cloudflare R2.',
              'Request a one-time invitation from the administrator. Do not enter R2 credentials.')),
          TextField(controller: _url, enabled: !_busy, autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(labelText: _t('URL del servidor de cuentas', 'Account server URL'))),
          TextField(controller: _code, enabled: !_busy, obscureText: true,
            autocorrect: false, enableSuggestions: false,
            decoration: InputDecoration(labelText: _t('Código de invitación', 'Invitation code'))),
          TextField(controller: _device, enabled: !_busy,
            decoration: InputDecoration(labelText: _t('Nombre del dispositivo', 'Device name'))),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _activate, child: Text(_t('Activar cuenta', 'Activate account'))),
        ] else ...[
          if (_me?['email'] is String)
            Text(_me!['email'] as String, style: Theme.of(context).textTheme.titleLarge),
          OutlinedButton(onPressed: _busy ? null : () => _perform(() => _refresh(session)),
            child: Text(_t('Actualizar cuenta', 'Refresh account'))),
          const Divider(),
          Text(_t('Perfiles', 'Profiles'), style: Theme.of(context).textTheme.titleLarge),
          if (profiles is List)
            for (final p in profiles)
              if (p is Map && p['name'] is String)
                ListTile(leading: const Icon(Icons.person_outline), title: Text(p['name'] as String)),
          TextField(controller: _profile, enabled: !_busy, maxLength: 64,
            decoration: InputDecoration(labelText: _t('Nuevo perfil', 'New profile'))),
          FilledButton.icon(onPressed: _busy || _me == null ? null : _addProfile,
            icon: const Icon(Icons.person_add_alt_1), label: Text(_t('Crear perfil', 'Create profile'))),
          const Divider(),
          Text(_t('Dispositivos', 'Devices'), style: Theme.of(context).textTheme.titleLarge),
          for (final d in _devices)
            if (d is Map && d['id'] is String && d['device'] is String)
              ListTile(leading: const Icon(Icons.devices), title: Text(d['device'] as String),
                subtitle: d['id'] == session.sessionId ? Text(_t('Este dispositivo', 'This device')) : null,
                trailing: IconButton(tooltip: _t('Cerrar sesión', 'Revoke'),
                  icon: const Icon(Icons.logout), onPressed: _busy ? null : () => _revoke(d['id'] as String))),
          OutlinedButton(onPressed: _busy ? null : () => _revoke(session.sessionId),
            child: Text(_t('Cerrar sesión en este dispositivo', 'Sign out on this device'))),
          const SizedBox(height: 12),
          Text(_t('Los perfiles están preparados. El historial y los favoritos siguen guardados localmente en esta versión.',
              'Profiles are available. History and favorites remain local in this version.')),
        ],
        if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_message!)),
      ]),
    );
  }
}

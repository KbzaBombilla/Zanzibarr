import 'dart:async';
import 'package:flutter/material.dart';

import 'account_service.dart';
import 'profile_sync.dart';
import 'account_admin_screen.dart';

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
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  String? _pairCode, _pairToken, _selected;
  DateTime? _pairExpiry;
  Timer? _timer;
  bool _polling = false;
  bool get _tv => const String.fromEnvironment('ZANZIBARR_TV_OS').isNotEmpty;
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
      final url = await _service.configuredEndpoint();
      if (!mounted) return;
      _url.text = url;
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
      if (error.status == 403) return _t('Cuenta pendiente de aprobación o registro cerrado.', 'Account pending approval or registration closed.');
      if (error.status == 429) return _t('Demasiados intentos. Espera un momento.', 'Too many attempts. Try later.');
      if (error.status == 410) return _t('El código ha caducado. Genera otro.', 'Code expired. Generate another.');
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
    final profiles = me['profiles'];
    var active = await _service.activeProfile();
    if (active == null && profiles is List && profiles.isNotEmpty && profiles.first is Map) {
      await _service.selectProfile(session, (profiles.first as Map)['id'] as String);
      active = await _service.activeProfile();
    }
    _selected = active?.id;
    unawaited(ProfileSync.shared.syncAll());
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

  Future<void> _submit() => _perform(() async {
    if (_register) {
      await _service.register(_url.text, _email.text, _password.text, _profile.text);
      _password.clear();
      if (mounted) setState(() {
        _register = false;
        _message = _t('Solicitud enviada. Espera la aprobación del administrador.', 'Request sent. Wait for administrator approval.');
      });
    } else {
      final session = await _service.login(_url.text, _email.text, _password.text, _device.text);
      _password.clear();
      if (!mounted) return;
      setState(() => _session = session);
      await _refresh(session);
    }
  });

  Future<void> _startPair() => _perform(() async {
    _timer?.cancel();
    final result = await _service.startPair(_url.text, _device.text);
    if (!mounted) return;
    setState(() {
      _pairCode = result['code'] as String;
      _pairToken = result['deviceToken'] as String;
      _pairExpiry = DateTime.now().add(const Duration(minutes: 5));
    });
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _pollPair());
  });

  Future<void> _pollPair() async {
    final token = _pairToken;
    if (_polling || token == null || !mounted) return;
    if (DateTime.now().isAfter(_pairExpiry!)) {
      _timer?.cancel();
      setState(() { _pairCode = null; _pairToken = null; _message = _t('Código caducado. Genera otro.', 'Code expired. Generate another.'); });
      return;
    }
    _polling = true;
    try {
      final session = await _service.pollPair(_url.text, token);
      if (session != null && mounted) {
        _timer?.cancel();
        setState(() { _session = session; _pairCode = null; _pairToken = null; });
        await _refresh(session);
      }
    } catch (error) {
      if (mounted && error is AccountRequestException && error.status != 429) {
        _timer?.cancel();
        setState(() { _pairCode = null; _pairToken = null; _message = _error(error); });
      }
    } finally { _polling = false; }
  }

  Future<void> _approve() async {
    final current = _session;
    if (current == null || _busy) return;
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(_t('Autorizar TV', 'Authorize TV')),
      content: Text(_t('Confirma que el código aparece en tu propia televisión.', 'Confirm the code is displayed on your own TV.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx,false), child: Text(_t('Cancelar','Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx,true), child: Text(_t('Autorizar','Authorize'))),
      ],
    ));
    if (confirm != true || !mounted) return;
    await _perform(() async {
      await _service.approvePair(current, _code.text.replaceAll(RegExp(r'\s'), ''));
      _code.clear();
      if (mounted) setState(() => _message = _t('TV autorizada.', 'TV authorized.'));
    });
  }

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
    _timer?.cancel(); _email.dispose(); _password.dispose();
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
          if (_url.text.isEmpty || AccountService.builtInEndpoint.isEmpty)
            TextField(controller: _url, enabled: !_busy && _pairCode == null, autocorrect: false,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: _t('URL del servidor de cuentas', 'Account server URL'))),
          if (_tv) ...[
            Text(_t('Inicia sesión con tu móvil', 'Sign in with your phone'), style: Theme.of(context).textTheme.titleLarge),
            if (_pairCode != null) ...[
              Text(_pairCode!, textAlign: TextAlign.center, style: Theme.of(context).textTheme.displayMedium),
              Text(_t('En el móvil: Cuenta Marea → Vincular TV. El código caduca en cinco minutos.', 'On your phone: Marea account → Link TV. Code expires in five minutes.')),
            ] else FilledButton(onPressed: _busy ? null : _startPair, child: Text(_t('Generar código', 'Generate code'))),
          ] else ...[
            TextField(controller: _email, enabled: !_busy, keyboardType: TextInputType.emailAddress, autocorrect: false, decoration: InputDecoration(labelText: _t('Correo electrónico','Email'))),
            TextField(controller: _password, enabled: !_busy, obscureText: true, autocorrect: false, enableSuggestions: false, decoration: InputDecoration(labelText: _t('Contraseña','Password'), helperText: _register ? _t('Al menos 15 caracteres','At least 15 characters') : null)),
            if (_register) TextField(controller: _profile, enabled: !_busy, decoration: InputDecoration(labelText: _t('Nombre del perfil','Profile name'))),
            FilledButton(onPressed: _busy ? null : _submit, child: Text(_register ? _t('Solicitar cuenta','Request account') : _t('Iniciar sesión','Sign in'))),
            TextButton(onPressed: _busy ? null : () => setState(() => _register = !_register), child: Text(_register ? _t('Ya tengo cuenta','Already have an account') : _t('Crear cuenta','Create account'))),
          ],
          ExpansionTile(title: Text(_t('Invitación antigua','Legacy invitation')), children: [
            TextField(controller: _code, enabled: !_busy, obscureText: true, autocorrect: false, enableSuggestions: false, decoration: InputDecoration(labelText: _t('Código de invitación','Invitation code'))),
            FilledButton(onPressed: _busy ? null : _activate, child: Text(_t('Activar','Activate'))),
          ]),
        ] else ...[
          if (_me?['email'] is String)
            Text(_me!['email'] as String, style: Theme.of(context).textTheme.titleLarge),
          OutlinedButton(onPressed: _busy ? null : () => _perform(() => _refresh(session)),
            child: Text(_t('Actualizar cuenta', 'Refresh account'))),
          if (!_tv && _me?['canManageAccounts'] == true) ...[
            const Divider(),
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: Text(_t('Administrar cuentas', 'Manage accounts')),
              subtitle: Text(_t('Solicitudes, aprobaciones y bloqueos', 'Requests, approvals and suspensions')),
              trailing: const Icon(Icons.chevron_right),
              onTap: _busy ? null : () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => AccountAdminScreen(service: _service, session: session),
              )),
            ),
          ],
          const Divider(),
          Text(_t('Perfiles', 'Profiles'), style: Theme.of(context).textTheme.titleLarge),
          if (profiles is List)
            for (final p in profiles)
              if (p is Map && p['name'] is String)
                ListTile(leading: Icon(p['id'] == _selected ? Icons.check_circle : Icons.person_outline), title: Text(p['name'] as String),
                  onTap: _busy ? null : () => _perform(() async {
                    await _service.selectProfile(session, p['id'] as String);
                    if (mounted) setState(() => _selected = p['id'] as String);
                    unawaited(ProfileSync.shared.syncAll());
                  })),
          TextField(controller: _profile, enabled: !_busy, maxLength: 64,
            decoration: InputDecoration(labelText: _t('Nuevo perfil', 'New profile'))),
          FilledButton.icon(onPressed: _busy || _me == null ? null : _addProfile,
            icon: const Icon(Icons.person_add_alt_1), label: Text(_t('Crear perfil', 'Create profile'))),
          if (!_tv) ...[
            const Divider(),
            Text(_t('Vincular TV','Link TV'), style: Theme.of(context).textTheme.titleLarge),
            TextField(controller: _code, enabled: !_busy, keyboardType: TextInputType.number, maxLength: 6, decoration: InputDecoration(labelText: _t('Código de 6 dígitos','6-digit code'))),
            FilledButton(onPressed: _busy ? null : _approve, child: Text(_t('Autorizar TV','Authorize TV'))),
            ExpansionTile(title: Text(_t('Añadir contraseña a una cuenta antigua','Add password to a legacy account')), children: [
              TextField(controller: _password, obscureText: true, decoration: InputDecoration(labelText: _t('Nueva contraseña (15 caracteres)','New password (15 characters)'))),
              OutlinedButton(onPressed: _busy ? null : () => _perform(() async { await _service.setPassword(session,_password.text); _password.clear(); if (mounted) setState(() => _message = _t('Contraseña configurada','Password set')); }), child: Text(_t('Guardar contraseña','Save password'))),
            ]),
          ],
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
          OutlinedButton(onPressed: _busy ? null : () => _perform(() async { await ProfileSync.shared.syncAll(throwErrors: true); if (mounted) setState(() => _message = _t('Sincronización completada','Sync complete')); }), child: Text(_t('Sincronizar perfil','Sync profile'))),
        ],
        if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_message!)),
      ]),
    );
  }
}

import 'package:flutter/material.dart';
import 'account_service.dart';

/// Administrative operations are authorized server-side on every request.
class AccountAdminScreen extends StatefulWidget {
  const AccountAdminScreen({super.key, required this.service, required this.session});
  final AccountService service;
  final AccountSession session;
  @override
  State<AccountAdminScreen> createState() => _AccountAdminScreenState();
}

class _AccountAdminScreenState extends State<AccountAdminScreen> {
  List<Map<String,dynamic>> _accounts = const [];
  bool _busy = true;
  String? _error;
  bool _pendingOnly = true;
  String _t(String es, String en) =>
      Localizations.localeOf(context).languageCode == 'es' ? es : en;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool _pending(Map<String,dynamic> a) =>
      a['pending_at'] != null && a['disabled_at'] == null;

  Future<void> _load() async {
    try {
      final result = await widget.service.ownerAccounts(widget.session);
      final raw = result['accounts'];
      if (raw is! List) throw const FormatException('Invalid accounts response');
      if (!mounted) return;
      setState(() {
        _accounts = raw.whereType<Map<String,dynamic>>().where(
          (a) => a['id'] is String && a['email'] is String,
        ).toList();
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _accounts = const [];
        _error = e is AccountRequestException && (e.status == 401 || e.status == 403)
          ? _t('Sesión sin permisos de administrador. Vuelve a iniciar sesión con tu contraseña.',
              'Session lacks administrator permission. Sign in with your password again.')
          : _t('No se pudieron cargar las cuentas.', 'Unable to load accounts.');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _action(Map<String,dynamic> account, String action) async {
    if (_busy) return;
    final approve = action == 'approve';
    final email = account['email'] as String;
    final label = approve ? _t('Aprobar cuenta','Approve account')
        : _pending(account) ? _t('Rechazar solicitud','Reject request')
        : _t('Bloquear cuenta','Disable account');
    setState(() => _busy = true);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: Text(approve
          ? _t('Confirma que conoces al titular de $email. El correo no está verificado.',
              'Confirm you know the owner of $email. The email is not verified.')
          : _t('$email no podrá iniciar sesión y sus sesiones se cerrarán. No se borrará su historial.',
              '$email will be unable to sign in and their sessions will be revoked. History is retained.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx,false), child: Text(_t('Cancelar','Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx,true), child: Text(label)),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed != true) {
      setState(() => _busy = false);
      return;
    }
    try {
      await widget.service.ownerAccountAction(widget.session, account['id'] as String, action);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        approve ? _t('Cuenta aprobada','Account approved') : _t('Cuenta bloqueada','Account disabled'),
      )));
      await _load();
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        _t('No se pudo completar la operación. Actualiza la lista.', 'Operation failed. Refresh the list.'),
      )));
    }
  }

  String _status(Map<String,dynamic> a) {
    if (a['is_owner'] == 1) return _t('Administrador','Administrator');
    if (a['disabled_at'] != null) return _t('Bloqueada','Disabled');
    if (_pending(a)) return _t('Pendiente de aprobación','Awaiting approval');
    return _t('Activa','Active');
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _accounts.where(_pending).length;
    final visible = _pendingOnly ? _accounts.where(_pending).toList() : _accounts;
    return Scaffold(
      appBar: AppBar(
        title: Text(_t('Administrar cuentas','Manage accounts')),
        actions: [
          IconButton(
            tooltip: _t('Actualizar','Refresh'),
            icon: const Icon(Icons.refresh),
            onPressed: _busy ? null : () { setState(() => _busy = true); _load(); },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy) const LinearProgressIndicator(),
          Wrap(spacing: 8, children: [
            ChoiceChip(label: Text(_t('Pendientes ($pendingCount)','Pending ($pendingCount)')),
              selected: _pendingOnly, onSelected: (_) => setState(() => _pendingOnly = true)),
            ChoiceChip(label: Text(_t('Todas','All')),
              selected: !_pendingOnly, onSelected: (_) => setState(() => _pendingOnly = false)),
          ]),
          if (_error != null) Padding(padding: const EdgeInsets.all(12),child: Text(_error!)),
          if (visible.isEmpty && !_busy && _error == null)
            Padding(padding: const EdgeInsets.all(16),child: Text(
              _pendingOnly ? _t('No hay solicitudes pendientes.','No pending requests.')
                : _t('No hay cuentas.','No accounts.'),
            )),
          for (final a in visible)
            Card(child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a['email'] as String, style: Theme.of(context).textTheme.titleMedium),
                Text(_status(a)),
                if (a['is_owner'] != 1 && a['disabled_at'] == null)
                  Wrap(spacing: 8,children: [
                    if (_pending(a)) FilledButton.icon(
                      onPressed: _busy ? null : () => _action(a,'approve'),
                      icon: const Icon(Icons.check), label: Text(_t('Aprobar','Approve'))),
                    OutlinedButton(
                      onPressed: _busy ? null : () => _action(a,'disable'),
                      child: Text(_pending(a) ? _t('Rechazar','Reject') : _t('Bloquear','Disable'))),
                  ]),
              ]),
            )),
        ],
      ),
    );
  }
}

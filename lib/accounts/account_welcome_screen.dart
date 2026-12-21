import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/marea_theme.dart';
import 'account_service.dart';
import 'welcome_posters.dart';
import '../theme/holiday_effects.dart';

class AccountWelcomeScreen extends StatefulWidget {
  const AccountWelcomeScreen({
    super.key, required this.service, required this.tv, required this.checking,
    required this.connectionError, required this.retry, this.switchAccount,
    this.desktop = false, this.onLocaleChanged,
  });
  final AccountService service;
  final bool tv, checking, connectionError;
  final bool desktop;
  final Future<void> Function(Locale)? onLocaleChanged;
  final VoidCallback retry;
  final Future<void> Function()? switchAccount;
  @override
  State<AccountWelcomeScreen> createState() => _AccountWelcomeScreenState();
}

class _AccountWelcomeScreenState extends State<AccountWelcomeScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController(), _password = TextEditingController(),
      _name = TextEditingController();
  bool _register = false, _obscure = true, _busy = false, _pending = false, _legacy = false;
  final _invitation = TextEditingController();
  String? _message, _pairCode, _pairToken;
  DateTime? _expires;
  Timer? _timer;
  bool _polling = false;
  // Desktop defaults to phone pairing, while preserving password login.
  bool _desktopEmail = false;
  int _remaining = 0;
  bool get _blocked => _busy || widget.checking;
  String _t(String es, String en) =>
      Localizations.localeOf(context).languageCode == 'es' ? es : en;

  String _error(Object error) {
    if (error is AccountRequestException) {
      if (error.reason == 'pending_approval') return _t(
        'Tu cuenta está pendiente de aprobación.', 'Your account is awaiting approval.');
      if (error.reason == 'registration_closed') return _t(
        'El registro está cerrado temporalmente.', 'Registration is temporarily closed.');
      if (error.status == 401) return _t(
        'Correo o contraseña incorrectos, o cuenta desactivada.', 'Incorrect email or password, or disabled account.');
      if (error.status == 429) return _t(
        'Demasiados intentos. Espera unos minutos.', 'Too many attempts. Try again in a few minutes.');
      if (error.status == 400) return _t(
        'Revisa los datos introducidos.', 'Check the details you entered.');
    }
    return _t('No se pudo conectar con Marea. Inténtalo de nuevo.',
      'Unable to connect to Marea. Please try again.');
  }

  Future<void> _submit() async {
    if (_blocked || !(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() { _busy = true; _message = null; });
    try {
      final endpoint = await widget.service.configuredEndpoint();
      if (_legacy) {
        await widget.service.activate(endpoint, _invitation.text, 'Marea');
        if (!mounted) return;
        _invitation.clear();
        widget.retry();
      } else if (_register) {
        await widget.service.register(endpoint, _email.text, _password.text, _name.text);
        if (!mounted) return;
        TextInput.finishAutofillContext(shouldSave: true);
        _password.clear();
        setState(() { _pending = true; _register = false; });
      } else {
        await widget.service.login(endpoint, _email.text, _password.text, 'Marea');
        if (!mounted) return;
        TextInput.finishAutofillContext(shouldSave: true);
        _password.clear();
        widget.retry();
      }
    } catch (error) {
      if (mounted) setState(() => _message = _error(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startPair() async {
    if (_blocked || _polling) return;
    _timer?.cancel();
    setState(() { _busy = true; _message = null; _pairCode = null; _pairToken = null; });
    try {
      final endpoint = await widget.service.configuredEndpoint();
      final response = await widget.service.startPair(endpoint, widget.desktop ? 'Marea Desktop' : 'Marea TV');
      final code = response['code'], token = response['deviceToken'];
      if (code is! String || !RegExp(r'^\d{6}$').hasMatch(code) ||
          token is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(token)) {
        throw const FormatException('Invalid device pairing');
      }
      if (!mounted) return;
      setState(() {
        _pairCode = code; _pairToken = token;
        _expires = DateTime.now().add(const Duration(minutes: 5));
        _remaining = 300;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || _expires == null) return;
        final left = _expires!.difference(DateTime.now()).inSeconds;
        if (left <= 0) {
          _timer?.cancel();
          setState(() {
            _pairToken = null; _pairCode = null;
            _message = _t('El código ha caducado. Genera otro.', 'Code expired. Generate another.');
          });
        } else {
          setState(() => _remaining = left);
          if (timer.tick % 5 == 0) unawaited(_pollPair(endpoint));
        }
      });
    } catch (error) {
      if (mounted) setState(() => _message = _error(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pollPair(String endpoint) async {
    final token = _pairToken;
    if (_polling || token == null || !mounted) return;
    _polling = true;
    try {
      final session = await widget.service.pollPair(endpoint, token);
      if (session != null) {
        _timer?.cancel();
        if (mounted) { setState(() { _pairCode = null; _pairToken = null; }); widget.retry(); }
      }
    } catch (error) {
      if (mounted && error is AccountRequestException && error.status != 429) {
        _timer?.cancel();
        setState(() { _pairCode = null; _pairToken = null; _message = _error(error); });
      }
    } finally { _polling = false; }
  }

  void _mode(bool register) {
    FocusScope.of(context).unfocus();
    setState(() { _register = register; _legacy = false; _pending = false; _message = null; _password.clear(); });
  }

  @override
  void dispose() {
    _timer?.cancel(); _email.dispose(); _password.dispose(); _name.dispose(); _invitation.dispose();
    super.dispose();
  }

  Widget _brand(BuildContext context, bool wide) {
    final theme = Theme.of(context);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Stack(alignment: Alignment.bottomCenter, children: [
        WelcomePosters(wide: wide),
        MareaMark(size: wide ? 84 : 62),
      ]),
      const SizedBox(height: 4),
      Text('marea', style: theme.textTheme.displayMedium?.copyWith(
        fontWeight: FontWeight.w800, letterSpacing: -2.5,
      )),
      const SizedBox(height: 8),
      Text(_t('Tu biblioteca, a tu ritmo.', 'Your library, at your pace.'),
        textAlign: TextAlign.center, style: theme.textTheme.bodyLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant)),
      const SizedBox(height: 6),
      Text(_t('Carátulas públicas: TMDB', 'Public artwork: TMDB'),
        style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
    ]);
  }

  Widget _notice(BuildContext context, String message, {bool success = false}) {
    final scheme = Theme.of(context).colorScheme;
    final color = success ? scheme.secondary : scheme.error;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: .32))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(success ? Icons.check_circle_outline : Icons.info_outline, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(message, style: TextStyle(color: scheme.onSurface))),
      ]),
    );
  }

  Widget _mobileForm(BuildContext context) {
    final theme = Theme.of(context);
    if (_pending) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Icon(Icons.mark_email_read_outlined, size: 44, color: theme.colorScheme.secondary),
        const SizedBox(height: 12),
        Text(_t('Solicitud enviada', 'Request sent'), style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        _notice(context, _t('Cuando el administrador apruebe tu cuenta, podrás iniciar sesión con tu correo y contraseña.', 'Once the administrator approves your account, sign in with your email and password.'), success: true),
        const SizedBox(height: 18),
        FilledButton(onPressed: () => _mode(false), child: Text(_t('Volver a iniciar sesión','Back to sign in'))),
      ]);
    }
    if (_legacy) return Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(_t('Acceso mediante invitación','Invitation access'),style: theme.textTheme.headlineSmall),
      const SizedBox(height: 16),
      TextFormField(controller: _invitation, obscureText: true, autocorrect: false, enableSuggestions: false,
        decoration: InputDecoration(labelText: _t('Código de invitación','Invitation code')),
        validator: (v) => v == null || !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(v.trim()) ? _t('Código no válido','Invalid code') : null),
      const SizedBox(height: 12),
      if (_message != null) _notice(context,_message!),
      FilledButton(onPressed: _blocked ? null : _submit,child: Text(_t('Activar cuenta','Activate account'))),
      TextButton(onPressed: _blocked ? null : () => _mode(false),child: Text(_t('Volver a iniciar sesión','Back to sign in'))),
    ]));
    return AutofillGroup(child: Form(key: _form, child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_register ? _t('Crea tu cuenta','Create your account') : _t('Bienvenido de nuevo','Welcome back'),
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(_register ? _t('Solicita acceso a Marea. Tu cuenta necesita aprobación.', 'Request access to Marea. Your account requires approval.')
          : _t('Inicia sesión para continuar.', 'Sign in to continue.'),
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 24),
        if (_register) ...[
          TextFormField(controller: _name, enabled: !_blocked, textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next, autofillHints: const [AutofillHints.name],
            decoration: InputDecoration(labelText: _t('Nombre del perfil','Profile name'), prefixIcon: const Icon(Icons.person_outline)),
            validator: (v) => (v == null || v.trim().isEmpty || v.trim().length > 64) ? _t('Introduce un nombre válido','Enter a valid name') : null),
          const SizedBox(height: 14),
        ],
        TextFormField(controller: _email, enabled: !_blocked, keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next, autocorrect: false, enableSuggestions: false,
          autofillHints: const [AutofillHints.email],
          decoration: InputDecoration(labelText: _t('Correo electrónico','Email'), prefixIcon: const Icon(Icons.mail_outline)),
          validator: (v) => v == null || !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v.trim()) ? _t('Introduce un correo válido','Enter a valid email') : null),
        const SizedBox(height: 14),
        TextFormField(controller: _password, enabled: !_blocked, obscureText: _obscure,
          autocorrect: false, enableSuggestions: false, textInputAction: TextInputAction.done,
          autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
          onFieldSubmitted: (_) => _submit(),
          decoration: InputDecoration(labelText: _t('Contraseña','Password'), prefixIcon: const Icon(Icons.lock_outline),
            helperText: _register ? _t('Al menos 15 caracteres','At least 15 characters') : null,
            suffixIcon: IconButton(tooltip: _obscure ? _t('Mostrar contraseña','Show password') : _t('Ocultar contraseña','Hide password'),
              onPressed: () => setState(() => _obscure = !_obscure), icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined))),
          validator: (v) => v == null || v.length < 15 || v.length > 128 ? _t('Entre 15 y 128 caracteres','Between 15 and 128 characters') : null),
        const SizedBox(height: 18),
        if (_message != null) ...[_notice(context,_message!), const SizedBox(height: 14)],
        SizedBox(height: 52, child: FilledButton(onPressed: _blocked ? null : _submit,
          child: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : Text(_register ? _t('Solicitar cuenta','Request account') : _t('Iniciar sesión','Sign in')))),
        const SizedBox(height: 12),
        TextButton(onPressed: _blocked ? null : () => _mode(!_register),
          child: Text(_register ? _t('¿Ya tienes cuenta? Inicia sesión','Already have an account? Sign in')
            : _t('¿No tienes cuenta? Regístrate','Don’t have an account? Register'))),
      ],
    )));
  }

  Widget _tvForm(BuildContext context) {
    final theme = Theme.of(context), code = _pairCode;
    final countdown = Duration(seconds: _remaining);
    final minutes = countdown.inMinutes.toString();
    final seconds = (countdown.inSeconds % 60).toString().padLeft(2,'0');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch,children: [
      Text(widget.desktop
          ? _t('Inicia sesión con tu iPhone', 'Sign in with your phone')
          : _t('Inicia sesión en tu TV','Sign in on your TV'),
        style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      Text(widget.desktop
          ? _t('Vincula tu cuenta desde el iPhone con un código de seis dígitos, sin escribir tu contraseña en el ordenador.',
              'Link your account from your phone with a six-digit code, without typing your password on the computer.')
          : _t('Vincula tu cuenta de Marea desde el móvil, sin escribir la contraseña con el mando.',
              'Link your Marea account from your phone without typing a password with the remote.')),
      if (code != null) ...[
        const SizedBox(height: 24),
        Container(padding: const EdgeInsets.symmetric(vertical: 22,horizontal: 12),
          decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            Text(_t('Código de vinculación','Link code'),style: theme.textTheme.labelLarge),
            const SizedBox(height: 12),
            Text(code.substring(0,3)+' '+code.substring(3), textAlign: TextAlign.center,
              style: theme.textTheme.displayMedium?.copyWith(color: MareaColors.coral,fontWeight: FontWeight.w800,letterSpacing: 4)),
            const SizedBox(height: 8),
            Text(_t('Caduca en $minutes:$seconds','Expires in $minutes:$seconds')),
          ])),
        const SizedBox(height: 18),
        Text(_t('En el móvil: Cuenta Marea → Vincular TV → Autorizar TV.', 'On your phone: Marea account → Link TV → Authorize TV.')),
      ],
      if (_message != null) ...[const SizedBox(height: 12), _notice(context,_message!)],
      const SizedBox(height: 20),
      FilledButton(autofocus: true, onPressed: _blocked || _polling || code != null ? null : _startPair,
        child: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : Text(code != null ? _t('Esperando autorización','Waiting for authorization') : _t('Generar código','Generate code'))),
    ]);
  }

  Widget _panel(BuildContext context) {
    final theme = Theme.of(context);
    if (widget.checking) return Column(children: [
      const CircularProgressIndicator(),const SizedBox(height: 18),
      Text(_t('Comprobando tu sesión…','Checking your session…')),
    ]);
    if (widget.connectionError) return Column(crossAxisAlignment: CrossAxisAlignment.stretch,children: [
      _notice(context,_t('No se pudo verificar tu sesión. Comprueba tu conexión e inténtalo de nuevo.','Your session could not be verified. Check your connection and try again.')),
      const SizedBox(height: 18),
      FilledButton(autofocus: widget.tv,onPressed: widget.retry,child: Text(_t('Reintentar','Retry'))),
      if(widget.switchAccount != null) TextButton(onPressed: widget.switchAccount,child:Text(_t('Usar otra cuenta','Use another account'))),
    ]);
    return DecoratedBox(
      decoration: BoxDecoration(color: theme.colorScheme.surface.withValues(alpha: .96),
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .18),blurRadius: 28,offset: const Offset(0,12))]),
      child: Padding(padding: EdgeInsets.all(widget.tv ? 28 : 22),
        child: widget.desktop ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (widget.onLocaleChanged != null)
              Align(alignment: Alignment.centerRight, child: Wrap(spacing: 8, children: [
                TextButton(onPressed: () => widget.onLocaleChanged!(const Locale('es')),
                  child: const Text('Español')),
                TextButton(onPressed: () => widget.onLocaleChanged!(const Locale('en')),
                  child: const Text('English')),
              ])),
            if (_desktopEmail) _mobileForm(context) else _tvForm(context),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _blocked || _polling ? null : () {
                if (_blocked || _polling) return;
                _timer?.cancel();
                setState(() {
                  _desktopEmail = !_desktopEmail;
                  _pairCode = null;
                  _pairToken = null;
                  _expires = null;
                  _remaining = 0;
                  _message = null;
                  _password.clear();
                });
              },
              icon: Icon(_desktopEmail ? Icons.phonelink : Icons.email_outlined),
              label: Text(_desktopEmail
                ? _t('Vincular desde iPhone', 'Link from phone')
                : _t('Iniciar sesión con correo', 'Sign in with email')),
            ),
          ],
        ) : widget.tv ? _tvForm(context) : _mobileForm(context)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return HolidayOverlay(child: Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: MareaTheme.backdrop(brightness)),
        child: SafeArea(child: LayoutBuilder(builder: (context, constraints) {
          final wide = constraints.maxWidth >= 820;
          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: wide ? 42 : 22, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: (constraints.maxHeight - 48).clamp(0.0,double.infinity).toDouble()),
              child: Center(child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? 990 : 440),
                child: wide ? Row(crossAxisAlignment: CrossAxisAlignment.center,children: [
                  Expanded(child: _brand(context,true)),
                  const SizedBox(width: 36),
                  Expanded(child: _panel(context)),
                ]) : Column(mainAxisSize: MainAxisSize.min, children: [
                  _brand(context,false), const SizedBox(height: 28), _panel(context),
                ]),
              )),
            ),
          );
        })),
      ),
    ));
  }
}

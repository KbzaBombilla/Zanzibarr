import 'dart:async';
import 'package:flutter/material.dart';
import 'account_service.dart';
import 'account_welcome_screen.dart';

/// The production root owns access. The catalog is not mounted until a saved
/// session has been checked against the accounts Worker.
class AccountGate extends StatefulWidget {
  const AccountGate({super.key, required this.child, this.service, this.tv = false,
    this.desktop = false, this.onLocaleChanged});
  final Widget child;
  final AccountService? service;
  final bool tv;
  final bool desktop;
  final Future<void> Function(Locale)? onLocaleChanged;

  // Native TV's LAN receiver also checks this before opening a player.
  static bool accessGranted = false;

  @override
  State<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<AccountGate> with WidgetsBindingObserver {
  late final AccountService _service = widget.service ?? AccountService();
  Timer? _timer;
  int _generation = 0;
  bool _checking = true;
  bool _allowed = false;
  bool _connectionError = false;
  AccountSession? _candidate;
  String? _validatedId;

  @override
  void initState() {
    super.initState();
    AccountGate.accessGranted = false;
    WidgetsBinding.instance.addObserver(this);
    AccountService.changes.addListener(_changed);
    unawaited(_check());
    _timer = Timer.periodic(const Duration(minutes: 2), (_) {
      if (_allowed) unawaited(_check(force: true));
    });
  }

  void _changed() => unawaited(_check());

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _allowed) unawaited(_check(force: true));
  }

  void _state({required bool allowed, required bool checking, bool connectionError = false}) {
    if (!mounted) return;
    final wasAllowed = _allowed;
    AccountGate.accessGranted = allowed;
    setState(() {
      _allowed = allowed;
      _checking = checking;
      _connectionError = connectionError;
    });
    if (wasAllowed && !allowed) {
      // Settings/player may be above the gate's home route.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_allowed) Navigator.of(context).popUntil((route) => route.isFirst);
      });
    }
  }

  Future<void> _check({bool force = false}) async {
    final gen = ++_generation;
    AccountSession? current;
    try {
      current = await _service.session();
      if (!mounted || gen != _generation) return;
      _candidate = current;
      if (current == null) {
        _validatedId = null;
        _state(allowed: false, checking: false);
        return;
      }
      final same = _allowed && _validatedId == current.sessionId;
      if (same && !force) return; // A profile selection does not lock the app.
      if (!same) _state(allowed: false, checking: true);
      final info = await _service.me(current);
      if (!mounted || gen != _generation) return;
      final profiles = info['profiles'];
      if (profiles is! List || profiles.isEmpty) throw const FormatException('No account profile');
      final active = await _service.activeProfile();
      if (!mounted || gen != _generation) return;
      if (active == null || !profiles.any((p) => p is Map && p['id'] == active.id)) {
        final first = profiles.first;
        if (first is! Map || first['id'] is! String) throw const FormatException('Invalid profile');
        await _service.selectProfile(current, first['id'] as String);
        if (!mounted || gen != _generation) return;
      }
      _validatedId = current.sessionId;
      _state(allowed: true, checking: false);
    } catch (error) {
      if (!mounted || gen != _generation) return;
      if (error is AccountRequestException && (error.status == 401 || error.status == 403)) {
        _validatedId = null;
        _state(allowed: false, checking: false);
        if (current != null) {
          try { await _service.forgetLocalSession(current); } catch (_) {}
        }
      } else if (!_allowed || _validatedId != current?.sessionId) {
        // No validated session on cold start: show retry, never enter as guest.
        _state(allowed: false, checking: false, connectionError: true);
      }
      // A transient network failure during an already validated session does
      // not eject someone in the middle of playback. Actual revocation does.
    }
  }

  Future<void> _switchAccount() async {
    final current = _candidate;
    if (current == null) {
      await _check();
      return;
    }
    try {
      await _service.forgetLocalSession(current);
      await _check();
    } catch (_) {
      if (mounted) _state(allowed: false, checking: false, connectionError: true);
    }
  }

  @override
  void dispose() {
    AccountGate.accessGranted = false;
    _timer?.cancel();
    AccountService.changes.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_allowed) return widget.child;
    return AccountWelcomeScreen(
      service: _service, tv: widget.tv, desktop: widget.desktop,
      onLocaleChanged: widget.onLocaleChanged,
      checking: _checking, connectionError: _connectionError,
      retry: () => _check(force: true),
      switchAccount: _candidate == null ? null : _switchAccount,
    );
  }
}

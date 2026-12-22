import 'dart:async';
import 'package:flutter/material.dart';
import 'account_service.dart';
import 'account_welcome_screen.dart';
import 'profile_picker_screen.dart';
import 'profile_sync.dart';

/// The production root owns access. The catalog is not mounted until a saved
/// session has been checked against the accounts Worker.
class AccountGate extends StatefulWidget {
  const AccountGate({super.key, required this.child, this.service, this.tv = false, this.showProfilePicker = false});
  final Widget child;
  final AccountService? service;
  final bool tv, showProfilePicker;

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
  String? _selected;
  List<ProfileChoice> _profiles = const [];
  bool _selecting = false;

  @override
  void initState() {
    super.initState();
    AccountGate.accessGranted = false;
    WidgetsBinding.instance.addObserver(this);
    AccountService.changes.addListener(_changed);
    unawaited(_check());
    _timer = Timer.periodic(const Duration(minutes: 2), (_) {
      if (_validatedId != null && !_selecting) unawaited(_check(force: true));
    });
  }

  void _changed() { if (!_selecting) unawaited(_check()); }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _validatedId != null && !_selecting) unawaited(_check(force: true));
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
    if (_selecting) return;
    final gen = ++_generation;
    AccountSession? current;
    try {
      current = await _service.session();
      if (!mounted || gen != _generation) return;
      _candidate = current;
      if (current == null) {
        _validatedId = null;
        _selected = null;
        _profiles = const [];
        _state(allowed: false, checking: false);
        return;
      }
      final same = _validatedId == current.sessionId;
      if (same && !force) {
        if (widget.showProfilePicker && _allowed) {
          final active = await _service.activeProfile();
          if (!mounted || gen != _generation) return;
          if (active?.id != _selected) {
            _selected = null;
            _state(allowed: false, checking: false);
          }
        }
        return;
      }
      if (!same) {
        _selected = null;
        _profiles = const [];
        _state(allowed: false, checking: true);
      }
      final info = await _service.me(current);
      if (!mounted || gen != _generation) return;
      final profiles = ProfileChoice.parse(info['profiles']);
      if (profiles.isEmpty) throw const FormatException('No account profile');
      if (widget.showProfilePicker) {
        _profiles = profiles;
        final active = await _service.activeProfile();
        if (!mounted || gen != _generation) return;
        _validatedId = current.sessionId;
        final keep = same && _allowed && active?.id == _selected &&
            profiles.any((p) => p.id == _selected);
        if (!keep) _selected = null;
        _state(allowed: keep, checking: false);
        return;
      }
      final active = await _service.activeProfile();
      if (!mounted || gen != _generation) return;
      if (active == null || !profiles.any((p) => p.id == active.id)) {
        await _service.selectProfile(current, profiles.first.id);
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
        _validatedId = null;
        _profiles = const [];
        // No validated session on cold start: show retry, never enter as guest.
        _state(allowed: false, checking: false, connectionError: true);
      }
      // A transient network failure during an already validated session does
      // not eject someone in the middle of playback. Actual revocation does.
    }
  }

  void _openPicker() {
    if (!mounted || !_allowed || !widget.showProfilePicker) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    _selected = null;
    _state(allowed: false, checking: false);
    unawaited(_check(force: true));
  }

  Future<void> _select(String id) async {
    final current = _candidate;
    if (_selecting || current == null || _validatedId != current.sessionId ||
        !_profiles.any((p) => p.id == id)) throw const FormatException('Invalid profile');
    _selecting = true;
    ++_generation;
    try {
      await _service.selectProfile(current, id);
      final active = await _service.activeProfile();
      if (!mounted) return;
      if (active?.session.sessionId != current.sessionId || active?.session.endpoint != current.endpoint || active?.id != id) {
        throw const FormatException('Session changed');
      }
      _selected = id;
      _state(allowed: true, checking: false);
      if (widget.service == null) unawaited(ProfileSync.shared.syncAll());
    } catch (_) {
      _selecting = false;
      await _check(force: true);
      rethrow;
    } finally { _selecting = false; }
  }

  Future<void> _create(String name) async {
    final current = _candidate;
    if (current == null || _validatedId != current.sessionId) throw const FormatException('Invalid session');
    await _service.createProfile(current, name);
    await _check(force: true);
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
    if (_allowed) {
      if (!widget.showProfilePicker) return widget.child;
      return ProfilePickerAccess(open: _openPicker,
        child: KeyedSubtree(key: ValueKey(_selected), child: widget.child));
    }
    if (widget.showProfilePicker && _validatedId != null &&
        !_checking && !_connectionError && _profiles.isNotEmpty) {
      return ProfilePickerScreen(profiles: _profiles, tv: widget.tv,
        artwork: widget.service == null, onSelect: _select, onCreate: _create,
        onSwitchAccount: _switchAccount);
    }
    return AccountWelcomeScreen(
      service: _service, tv: widget.tv,
      checking: _checking, connectionError: _connectionError,
      retry: () => _check(force: true),
      switchAccount: _candidate == null ? null : _switchAccount,
    );
  }
}

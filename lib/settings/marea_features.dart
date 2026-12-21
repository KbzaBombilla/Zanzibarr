import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Switches for the 2.5 features, so each one can be turned off from
/// Ajustes without reinstalling. Off restores the previous behaviour.
///
/// - [smartIntro]: «Saltar intro» only with high confidence, marks per
///   episode, undo. Off: the old season-wide manual marks.
/// - [sagaProgress]: saga progress, full collection and per-film state.
///   Off: the previous saga list (available titles only).
/// - [desktopHome]: Windows/macOS/Linux open the iPhone's Cloud catalogue
///   home with its destinations as top tabs. Off: the previous centred home.
class MareaFeatures {
  MareaFeatures._(this._storage);

  static final shared = MareaFeatures._(const FlutterSecureStorage());

  @visibleForTesting
  factory MareaFeatures.forTest() => MareaFeatures._(null);

  final FlutterSecureStorage? _storage;
  final smartIntro = ValueNotifier<bool>(true);
  final sagaProgress = ValueNotifier<bool>(true);
  final desktopHome = ValueNotifier<bool>(true);
  Future<void>? _loading;

  static const _kSmartIntro = 'marea.feature.smart_intro';
  static const _kSagaProgress = 'marea.feature.saga_progress';
  static const _kDesktopHome = 'marea.feature.desktop_home';

  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    final storage = _storage;
    if (storage == null) return;
    try {
      smartIntro.value = await storage.read(key: _kSmartIntro) != 'off';
      sagaProgress.value = await storage.read(key: _kSagaProgress) != 'off';
      desktopHome.value = await storage.read(key: _kDesktopHome) != 'off';
    } catch (_) {
      // Unreadable storage keeps the defaults.
    }
  }

  Future<void> setSmartIntro(bool on) => _set(_kSmartIntro, smartIntro, on);
  Future<void> setSagaProgress(bool on) => _set(_kSagaProgress, sagaProgress, on);
  Future<void> setDesktopHome(bool on) => _set(_kDesktopHome, desktopHome, on);

  Future<void> _set(String key, ValueNotifier<bool> flag, bool on) async {
    flag.value = on;
    try {
      await _storage?.write(key: key, value: on ? 'on' : 'off');
    } catch (_) {}
  }
}

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'addon_catalog_cache.dart';
import 'addon_catalog_preference.dart';
import 'addon_catalog_client.dart';
import 'addon_vps_catalog.dart';

const addonManifestStorageKey = 'marea.addons.private_manifest.v1';

class _Browse {
  _Browse(this.catalog);
  AddonCatalog catalog;
  final Map<String, AddonTitle> items = {};
  // Sanitized maps built once for each changed title, not re-encoded for
  // both media types on every page.
  final Map<String, Map<String,dynamic>> cached = {};
  final Set<String> seen = {};
  int? cursor = 0;
  int completedAt = 0;
  bool capped = false;
  bool capacityMigrationPending = false;
  String? serverVersion;
  String? serverFingerprint;

  void expandCapacity() {
    // Older builds normally persisted a null cursor at the cap. A retained
    // cursor can only be resumed if every cached title was recorded as seen
    // in the same traversal; otherwise restart from the declared first page.
    if (cursor != null && cursor! > 0 && seen.length == items.length) {
      capped = false;
      capacityMigrationPending = false;
    } else {
      restart();
    }
  }

  void restart() {
    cursor = 0;
    serverVersion = null;
    serverFingerprint = null;
    capped = false;
    capacityMigrationPending = false;
    seen.clear();
    // Keep the last snapshot visible until the replacement finishes.
  }
}

/// One active source, catalog metadata only. Explicit sync advances only
/// manifest-declared browse pages, sequentially and at a bounded rate.
class AddonCatalogSession extends ChangeNotifier {
  AddonCatalogSession({
    AddonCatalogClient? client,
    FlutterSecureStorage? storage,
    AddonCatalogCache? cache,
    AddonVpsCatalogClient? vpsClient,
    Duration pageInterval = const Duration(milliseconds: 750),
    Duration refreshAfter = const Duration(hours: 12),
    int maxPagesPerSync = 200,
  }) : client = client ?? AddonCatalogClient(),
       _ownsClient = client == null,
       _storage = storage ?? const FlutterSecureStorage(),
       _cache = cache ?? AddonCatalogCache(),
       _vpsClient = vpsClient ?? AddonVpsCatalogClient(),
       _ownsVpsClient = vpsClient == null,
       _pageInterval = pageInterval, _refreshAfter = refreshAfter,
       _maxPagesPerSync = maxPagesPerSync {
    AddonCatalogPreference.changes.addListener(_preferenceChanged);
  }

  final AddonCatalogClient client;
  final bool _ownsClient;
  final FlutterSecureStorage _storage;
  final AddonCatalogCache _cache;
  final AddonVpsCatalogClient _vpsClient;
  final bool _ownsVpsClient;
  bool _checkingVps = false;
  bool _vpsConfigured = false;
  AddonVpsConfig? _vpsConfig;
  DateTime? _lastVpsCheck;
  String? _lastVpsFingerprint;
  final Duration _pageInterval, _refreshAfter;
  final int _maxPagesPerSync;

  Uri? uri;
  AddonManifest? manifest;
  bool connecting = false;
  bool syncing = false;
  bool searching = false;
  String? connectionError;
  String? cacheWarning;
  String? _scope;
  String? get scopeKey => _scope;
  bool _verified = false;
  bool _enabled = true;
  bool get enabled => _enabled;
  Future<void>? _reenableTask;
  bool _accessDenied = false;
  bool _paused = false;
  int _notBefore = 0;
  bool _rateCheckpointed = false;
  final Set<String> _dirtyCache = {};
  int _generation = 0;
  bool _disposed = false;
  int _searchEpoch = 0;
  bool _resumeAfterSearch = false;
  Completer<void>? _idleSignal;
  DateTime? _lastCatalogFinished;
  final Map<String, AddonCatalog> _searchSources = {};
  final Map<String, AddonCatalog> selected = {};
  final Map<String, List<AddonTitle>> titles = {};
  final Map<String, _Browse> _browse = {};
  final Map<String, Map<String, AddonTitle>> _searchKnown = {};
  final Map<String, List<AddonTitle>> _known = {};
  final Map<String, int?> next = {};
  final Map<String, String> errors = {};
  final Set<String> busy = {};
  final Map<String, String> searches = {};

  List<AddonTitle> knownTitles(String type) => _known[type] ?? const [];
  bool isCapped(String type) => _browse[type]?.capped ?? false;
  bool _current(int generation) => !_disposed && generation == _generation;
  void _wakeIdle() {
    final signal = _idleSignal;
    _idleSignal = null;
    if (signal != null && !signal.isCompleted) signal.complete();
  }

  void _changed() {
    if (busy.isEmpty && !connecting) _wakeIdle();
    if (!_disposed) notifyListeners();
  }

  Future<void> _waitForIdle(int generation, int ticket) async {
    while (_current(generation) && ticket == _searchEpoch && !_paused &&
        (connecting || busy.isNotEmpty)) {
      final signal = _idleSignal ??= Completer<void>();
      await signal.future;
    }
  }

  Future<void> _waitCatalogPace() async {
    final last = _lastCatalogFinished;
    if (last == null) return;
    final remaining = _pageInterval - DateTime.now().difference(last);
    if (remaining > Duration.zero) await Future<void>.delayed(remaining);
  }

  String _identity(AddonTitle item) {
    final imdb = item.identityImdb;
    if (imdb != null && RegExp(r'^tt[0-9]+$').hasMatch(imdb)) return imdb;
    final tmdb = item.identityTmdb;
    return tmdb != null && tmdb > 0 ? 'tmdb:$tmdb' : 'addon:${item.id}';
  }

  Future<(Uri?, String?)> _configuredSource() async {
    final value = await _storage.read(key: addonManifestStorageKey);
    if (value == null || value.isEmpty) return (null, null);
    final parsed = AddonCatalogClient.parseManifestUrl(value);
    return (parsed, await addonLocalScope(parsed, _storage));
  }

  // Stop future requests and ignore any in-flight response. Keep the saved
  // URL and on-disk catalog; reenabling restores the existing checkpoint.
  void _disableCatalog() {
    _enabled = false;
    _generation++;
    _paused = true;
    connecting = false;
    connectionError = null;
    _clear();
    _changed();
  }

  void _preferenceChanged() {
    if (_disposed) return;
    if (AddonCatalogPreference.changes.value == false) {
      _disableCatalog();
    } else if (AddonCatalogPreference.changes.value == true && !_enabled) {
      // A settings sheet can be dismissed while its secure write completes.
      // Resume even then, without requiring the user to reopen Settings.
      final task = restore();
      _reenableTask = task;
      unawaited(() async {
        await task;
        if (identical(_reenableTask, task)) _reenableTask = null;
        if (!_disposed && _enabled) await syncCatalogs();
      }());
    }
  }

  void _clear() {
    uri = null;
    _checkingVps = false;
    _vpsConfigured = false;
    _vpsConfig = null;
    _lastVpsCheck = null;
    _lastVpsFingerprint = null;
    manifest = null;
    _verified = false;
    _accessDenied = false;
    _scope = null;
    syncing = false;
    searching = false;
    _resumeAfterSearch = false;
    _searchEpoch++;
    _searchSources.clear();
    _wakeIdle();
    selected.clear();
    titles.clear();
    _browse.clear();
    _known.clear();
    _searchKnown.clear();
    next.clear();
    busy.clear();
    errors.clear();
    searches.clear();
    _notBefore = 0;
    _rateCheckpointed = false;
    _dirtyCache.clear();
    cacheWarning = null;
  }

  void _publish(String type, {bool contentChanged = true}) {
    final browse = _browse[type];
    if (contentChanged || !_known.containsKey(type)) {
      _known[type] = List.unmodifiable(<String, AddonTitle>{
        if (browse != null) ...browse.items,
        ...?_searchKnown[type],
      }.values);
    }
    if ((searches[type] ?? '').isEmpty && browse != null) {
      if (contentChanged || !titles.containsKey(type)) {
        titles[type] = List.unmodifiable(browse.items.values);
      }
      next[type] = browse.cursor;
      searches[type] = '';
    }
  }

  bool _sameTitle(AddonTitle a, AddonTitle b) {
    if (a.id != b.id || a.type != b.type || a.name != b.name ||
        a.poster != b.poster || a.description != b.description ||
        a.releaseInfo != b.releaseInfo || a.imdbId != b.imdbId ||
        a.tmdbId != b.tmdbId || a.episodes.length != b.episodes.length) return false;
    for (var i = 0; i < a.episodes.length; i++) {
      final left = a.episodes[i], right = b.episodes[i];
      if (left.id != right.id || left.title != right.title ||
          left.season != right.season || left.episode != right.episode) return false;
    }
    return true;
  }

  static const _capMessage =
      'Límite local del catálogo alcanzado. Se conservan los títulos cargados.';

  Future<void> _hydrate(String scope, int generation) async {
    try {
      final raw = await _cache.read(scope);
      if (!_current(generation) || raw == null) return;
      final rate = raw['notBefore'];
      if (rate is int && rate >= 0) _notBefore = rate;
      _rateCheckpointed = raw['v2Rate'] == true;
      final catalogs = raw['catalogs'];
      if (catalogs is! Map) return;
      for (final type in ['movie', 'series']) {
        final row = catalogs[type];
        if (row is! Map) continue;
        final catalog = decodeCachedCatalog(row['catalog'], type);
        if (catalog == null || row['items'] is! List) continue;
        final state = _Browse(catalog);
        var decoded = 0;
        for (final rawTitle in (row['items'] as List).take(AddonCatalogCache.restoreLimitFor(type))) {
          final title = decodeCachedTitle(rawTitle, type);
          if (title != null) {
            final key = _identity(title);
            state.items[key] = title;
            final safe = encodeCachedTitle(title);
            if (safe != null) state.cached[key] = safe;
          }
          // Avoid monopolizing the main isolate when restoring 29k titles
          // on a TV or phone. The metadata is already on disk, no request.
          if (++decoded % 512 == 0) {
            await Future<void>.delayed(Duration.zero);
            if (!_current(generation)) return;
          }
        }
        final cursor = row['cursor'];
        state.cursor = cursor is int && cursor >= 0 && (catalog.skip || cursor == 0) ? cursor : null;
        final completed = row['completedAt'];
        if (completed is int && completed >= 0) state.completedAt = completed;
        // V1 did not distinguish a hard cap from a completed traversal.
        // Infer it conservatively only for an old full-limit snapshot.
        state.capped = row['capped'] == true || (!row.containsKey('capped') &&
            state.cursor == null && state.items.length >= AddonCatalogCache.legacyMaxTitles);
        final storedLimit = row['limit'] is int ? row['limit'] as int : AddonCatalogCache.legacyMaxTitles;
        // Previous releases stopped movies at 20k and discarded the cursor.
        // One new verified scan starts from the declared first page, retaining
        // the old titles. Subsequent checkpoints carry the new limit/cursor.
        state.capacityMigrationPending = type == 'movie' && state.capped &&
            storedLimit < AddonCatalogCache.maxMovies && catalog.skip;
        // A lowered series limit never discards previously loaded metadata.
        // Do not continue a partially loaded snapshot beyond the new limit.
        if (type == 'series' && (state.items.length > AddonCatalogCache.maxSeries ||
            (state.items.length == AddonCatalogCache.maxSeries && state.cursor != null))) {
          state.capped = true;
          state.cursor = null;
        }
        if (AddonVpsCatalogClient.validVersion(row['serverVersion']) &&
            row['serverFingerprint'] is String &&
            RegExp(r'^[a-f0-9]{64}$').hasMatch(row['serverFingerprint'] as String)) {
          state.serverVersion = row['serverVersion'] as String;
          state.serverFingerprint = row['serverFingerprint'] as String;
        }
        if (state.capped) errors[type] = _capMessage;
        if (row['seen'] is List) {
          state.seen.addAll((row['seen'] as List).whereType<String>()
              .where(state.items.containsKey).take(AddonCatalogCache.restoreLimitFor(type)));
        }
        _browse[type] = state;
        selected[type] = catalog;
        _publish(type);
        // Cached declarations only, never cached playback permissions.
        // Publish each restored category as soon as its local data is ready.
        manifest = AddonManifest('Addon', List.unmodifiable(selected.values));
        _changed();
      }
    } catch (_) {
      if (_current(generation)) cacheWarning = 'No se pudo leer el catálogo guardado.';
    }
  }

  Future<void> _persistType(String type, int generation) async {
    final scope = _scope;
    final state = _browse[type];
    if (scope == null || state == null || !_current(generation)) return;
    final catalog = encodeCachedCatalog(state.catalog);
    if (catalog == null) return;
    try {
      final compact = await _cache.writeType(scope, type, {
        'catalog': catalog,
        'items': state.cached.values.toList(growable:false),
        'cursor': state.cursor,
        'completedAt': state.completedAt,
        'capped': state.capped,
        'limit': AddonCatalogCache.maxTitlesFor(type),
        'seen': state.seen.where(state.cached.containsKey).toList(growable:false),
        if (state.serverVersion != null) 'serverVersion': state.serverVersion,
        if (state.serverFingerprint != null) 'serverFingerprint': state.serverFingerprint,
      });
      if (!_current(generation)) return;
      if (!_rateCheckpointed) {
        await _cache.writeRateLimit(scope, _notBefore);
        if (!_current(generation)) return;
        _rateCheckpointed = true;
      }
      _dirtyCache.remove(type);
      cacheWarning = _dirtyCache.isNotEmpty
          ? 'No se pudo guardar el catálogo en este dispositivo.'
          : compact ? 'Se guardó el catálogo con fichas resumidas para ahorrar espacio.' : null;
    } catch (_) {
      if (_current(generation)) {
        _dirtyCache.add(type);
        cacheWarning = 'No se pudo guardar el catálogo en este dispositivo.';
      }
    }
  }

  bool get _limited => DateTime.now().millisecondsSinceEpoch < _notBefore;

  Future<void> _handleFailure(AddonCatalogException error, int generation) async {
    if (!_current(generation)) return;
    if (error.failure == AddonCatalogFailure.rateLimit) {
      final delay = error.retryAfter ?? const Duration(minutes: 5);
      // A zero-second hint still cannot cause a request loop.
      _notBefore = DateTime.now().add(delay < const Duration(seconds: 1)
          ? const Duration(seconds: 1) : delay).millisecondsSinceEpoch;
      final scope = _scope;
      if (scope != null) {
        try {
          await _cache.writeRateLimit(scope, _notBefore);
          if (_current(generation)) _rateCheckpointed = true;
        } catch (_) {
          if (_current(generation)) cacheWarning = 'No se pudo guardar el límite del addon.';
        }
      }
    } else if (error.failure == AddonCatalogFailure.authorization) {
      // The provider explicitly revoked/denied access. Never display
      // its cached snapshot in a different or rejected authorization scope.
      final scope = _scope;
      _clear();
      _scope = scope;
      _accessDenied = true;
      connectionError = error.message;
      if (scope != null) {
        try { await _cache.remove(scope); } catch (_) {}
      }
    }
  }

  /// Restore the previous snapshot immediately, then validate the declared
  /// catalog resources. A transient/offline error does not erase the cache.
  Future<void> restore() async {
    final generation = ++_generation;
    _checkingVps = false;
    connecting = true;
    syncing = false;
    searching = false;
    _searchEpoch++;
    _resumeAfterSearch = false;
    _searchSources.clear();
    _wakeIdle();
    searches.clear();
    titles.clear();
    next.clear();
    _verified = false;
    connectionError = null;
    _accessDenied = false;
    busy.clear();
    _changed();
    try {
      final enabled = await AddonCatalogPreference.read(_storage);
      if (!_current(generation)) return;
      if (!enabled) {
        _disableCatalog();
        return;
      }
      _enabled = true;
      final (parsed, scope) = await _configuredSource();
      if (!_current(generation)) return;
      if (scope != _scope || parsed == null) {
        _clear();
        uri = parsed;
        _scope = scope;
        _changed(); // Never leave the previous account's content on screen.
        if (scope != null) await _hydrate(scope, generation);
      }
      if (!_current(generation) || parsed == null) return;
      if (scope != null) {
        try {
          final config = await AddonVpsConfig.read(_storage, scope);
          if (!_current(generation)) return;
          _vpsConfig = config;
          _vpsConfigured = config != null;
          if (config == null) {
            for (final state in _browse.values) {
              if (state.serverVersion != null) state.restart();
            }
          }
        } catch (_) {
          if (!_current(generation)) return;
          cacheWarning = 'No se pudo leer la configuración del servidor.';
        }
      }
      if (_limited) {
        connectionError = 'El addon ha alcanzado su límite de solicitudes. Inténtalo más tarde.';
        return;
      }
      final result = await client.manifest(parsed);
      if (!_current(generation)) return;
      uri = parsed;
      manifest = result;
      _verified = true;
      for (final type in ['movie', 'series']) {
        final options = result.catalogs.where((c) => c.type == type).toList();
        if (options.isEmpty) {
          selected.remove(type);
          _browse.remove(type);
          titles.remove(type);
          next.remove(type);
          searches.remove(type);
          _known.remove(type);
          _searchKnown.remove(type);
          continue;
        }
        final browse = options.where((c) => !c.searchRequired).toList();
        final full = browse.where((c) => RegExp(r'complet|full|^all$',
            caseSensitive: false).hasMatch(c.name)).toList();
        final old = selected[type];
        final retained = options.where((c) => c.id == old?.id).firstOrNull;
        final catalog = retained ?? (full.isNotEmpty ? full.first :
            (browse.isNotEmpty ? browse.first : options.first));
        selected[type] = catalog;
        final state = _browse[type];
        if (state != null && (state.catalog.id != catalog.id || catalog.searchRequired)) {
          _browse.remove(type);
          titles.remove(type);
          next.remove(type);
          searches.remove(type);
          _searchKnown.remove(type);
        } else if (state != null) {
          if (state.capacityMigrationPending && !catalog.skip) {
            state.capacityMigrationPending = false;
          } else if ((!state.capped || state.capacityMigrationPending) && (state.catalog.skip != catalog.skip ||
              state.catalog.skipRequired != catalog.skipRequired ||
              !listEquals(state.catalog.skipOptions, catalog.skipOptions))) state.restart();
          state.catalog = catalog;
        }
        _publish(type);
      }
    } on AddonCatalogException catch (error) {
      if (_current(generation)) {
        connectionError = error.message;
        await _handleFailure(error, generation);
      }
    } catch (_) {
      if (_current(generation)) {
        // An unknown secure-storage/account scope cannot safely reuse data.
        _clear();
        connectionError = 'No se pudo restaurar el addon.';
      }
    } finally {
      if (_current(generation)) {
        connecting = false;
        _changed();
      }
    }
  }

  Future<void> restoreIfChanged() async {
    // The preference listener may already be restoring. Recheck the account
    // scope after it finishes rather than issuing a duplicate manifest call.
    await _reenableTask;
    final generation = _generation;
    try {
      final enabled = await AddonCatalogPreference.read(_storage);
      if (!_current(generation)) return;
      if (!enabled) {
        if (_enabled) _disableCatalog();
        return;
      }
      if (!_enabled) {
        await restore();
        return;
      }
      final (_, scope) = await _configuredSource();
      if (!_current(generation)) return;
      AddonVpsConfig? config;
      try {
        if (scope != null) config = await AddonVpsConfig.read(_storage, scope);
      } catch (_) {
        config = _vpsConfig;
      }
      if (!_current(generation)) return;
      if (scope != _scope || config?.fingerprint != _vpsConfig?.fingerprint ||
          (connectionError != null && !_limited && !_accessDenied)) {
        await restore();
      }
    } catch (_) {
      if (_current(generation)) {
        _disableCatalog();
        connectionError = 'No se pudo restaurar el addon.';
        _changed();
      }
    }
  }

  Future<void> select(String type, AddonCatalog catalog) async {
    if (!_verified || searching || busy.isNotEmpty || catalog.type != type ||
        !(manifest?.catalogs.contains(catalog) ?? false)) return;
    selected[type] = catalog;
    _browse.remove(type);
    titles.remove(type);
    _searchKnown.remove(type);
    _searchSources.remove(type);
    _known.remove(type);
    next.remove(type);
    errors.remove(type);
    searches.remove(type);
    _changed();
    if (!catalog.searchRequired) await load(type);
  }

  /// Stop issuing new background page requests when the app is not active.
  /// An in-flight declared page may finish and persist before the loop exits.
  void pauseSync() {
    _paused = true;
    _wakeIdle();
  }

  Set<String> _vpsEligibleTypes() {
    final result = <String>{};
    for (final type in ['movie', 'series']) {
      final choices = manifest?.catalogs.where((c) => c.type == type && !c.searchRequired).toList();
      if (choices == null || choices.isEmpty) continue;
      final primary = choices.where((c) => RegExp(r'complet|full|^all$',
          caseSensitive: false).hasMatch(c.name)).firstOrNull ?? choices.first;
      if (selected[type]?.id == primary.id) result.add(type);
    }
    return result;
  }

  /// A private shared snapshot is optional. Failed or incomplete responses
  /// never replace usable local data; only a verified complete snapshot
  /// suppresses a fresh traversal when no local catalog is available.
  Future<Set<String>> _syncVps(int generation, {bool refresh = false}) async {
    final scope = _scope;
    final source = uri;
    if (scope == null || source == null || !_current(generation)) return {};
    final eligible = _vpsEligibleTypes();
    if (eligible.isEmpty) return {};
    if (_checkingVps) return eligible;
    Set<String> usable() => eligible.where((type) =>
        (_browse[type]?.items.isNotEmpty ?? false) ||
        _browse[type]?.serverVersion != null).toSet();
    _checkingVps = true;
    try {
      final config = _vpsConfig;
      if (!_current(generation)) return eligible;
      _vpsConfigured = config != null;
      if (config == null) {
        _lastVpsCheck = null;
        _lastVpsFingerprint = null;
        return {};
      }
      final fingerprint = config.fingerprint;
      if (_lastVpsFingerprint == fingerprint && _lastVpsCheck != null &&
          !refresh && DateTime.now().difference(_lastVpsCheck!) < const Duration(minutes: 5)) {
        return usable();
      }
      _lastVpsCheck = DateTime.now();
      _lastVpsFingerprint = fingerprint;
      String? version;
      final movies = _browse['movie'], series = _browse['series'];
      if (eligible.length == 2 && movies != null && series != null &&
          movies.serverFingerprint == fingerprint &&
          series.serverFingerprint == fingerprint && movies.serverVersion == series.serverVersion &&
          _dirtyCache.isEmpty) version = movies.serverVersion;
      final snapshot = await _vpsClient.fetch(config, source, version: version);
      if (!_current(generation)) return eligible;
      if (snapshot == null) {
        if (cacheWarning == 'Servidor de catálogo no disponible. Se conserva el catálogo local.') {
          cacheWarning = null;
        }
        return eligible;
      }
      final replacement = <String, _Browse>{};
      for (final type in eligible) {
        final catalog = selected[type];
        final incoming = snapshot.titles[type]!;
        if (catalog == null || catalog.searchRequired ||
            catalog.id != snapshot.catalogIds[type]) {
          continue;
        }
        final state = _Browse(catalog);
        final old = _browse[type];
        // Never discard the extra titles retained from the old 20k series limit.
        if (type == 'series' && old != null &&
            old.items.length > AddonCatalogCache.maxSeries) {
          state.items.addAll(old.items);
          state.cached.addAll(old.cached);
        }
        var decoded = 0;
        for (final item in incoming) {
          if (++decoded % 512 == 0) {
            await Future<void>.delayed(Duration.zero);
            if (!_current(generation)) return eligible;
            if (searching || busy.isNotEmpty || _paused) {
              _lastVpsCheck = null;
              return eligible;
            }
          }
          final key = _identity(item);
          if (!state.items.containsKey(key) &&
              state.items.length >= AddonCatalogCache.maxTitlesFor(type)) continue;
          state.items[key] = item;
          final safe = encodeCachedTitle(item);
          if (safe == null) throw const FormatException('Ficha del servidor no válida.');
          state.cached[key] = safe;
        }
        state.cursor = null;
        state.completedAt = DateTime.now().millisecondsSinceEpoch;
        state.capped = state.items.length >= AddonCatalogCache.maxTitlesFor(type);
        state.serverVersion = snapshot.version;
        state.serverFingerprint = fingerprint;
        replacement[type] = state;
      }
      if (!_current(generation)) return eligible;
      if (searching || busy.isNotEmpty || _paused ||
          replacement.entries.any((entry) => selected[entry.key] != entry.value.catalog)) {
        _lastVpsCheck = null;
        return eligible;
      }
      for (final entry in replacement.entries) {
        _browse[entry.key] = entry.value;
        errors.remove(entry.key);
        if (entry.value.capped) errors[entry.key] = _capMessage;
        _publish(entry.key);
      }
      _changed();
      for (final type in replacement.keys) {
        if (!_current(generation)) return eligible;
        await _persistType(type, generation);
      }
      return {...replacement.keys, ...usable()};
    } catch (_) {
      if (_current(generation)) {
        cacheWarning = 'Servidor de catálogo no disponible. Se conserva el catálogo local.';
      }
      return !_current(generation) ? eligible : usable();
    } finally {
      if (_current(generation)) {
        _checkingVps = false;
        _changed();
      }
    }
  }

  /// Continue from the persisted cursor, or refresh an older complete snapshot
  /// without replacing it until a valid traversal reaches its declared end.
  Future<void> syncCatalogs({bool refresh = false}) async {
    if (!_enabled || _disposed) return;
    _paused = false;
    if (searching) {
      _resumeAfterSearch = true;
      return;
    }
    if (_disposed || !_verified || connecting || syncing || busy.isNotEmpty || _checkingVps ||
        (_limited && !_vpsConfigured)) return;
    final generation = _generation;
    final serverTypes = _vpsConfigured
        ? await _syncVps(generation, refresh: refresh) : <String>{};
    if (!_current(generation) || _limited || searching || busy.isNotEmpty || syncing || _paused) return;
    if (refresh && _dirtyCache.isNotEmpty) {
      // Retrying a failed local save needs no provider traffic.
      for (final type in _dirtyCache.toList(growable:false)) {
        if (!_current(generation)) return;
        await _persistType(type,generation);
      }
    }
    if (!_current(generation) || searching || syncing || busy.isNotEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final type in ['movie', 'series']) {
      if (serverTypes.contains(type)) continue;
      final catalog = selected[type];
      if (catalog == null || catalog.searchRequired) continue;
      final state = _browse.putIfAbsent(type, () => _Browse(catalog));
      // A routine refresh or explicit retry must not replay a fresh,
      // finished catalog. Only age expiry starts a new traversal, and a
      // capped state stays bounded instead of repeatedly hitting the cap.
      if (state.capacityMigrationPending && catalog.skip) {
        state.expandCapacity();
      }
      if (state.cursor == null && !state.capped &&
          now - state.completedAt >= _refreshAfter.inMilliseconds) {
        state.restart();
      }
      if (refresh && state.cursor != null) errors.remove(type);
    }
    if (!_browse.entries.any((entry) => !serverTypes.contains(entry.key) &&
        entry.value.cursor != null)) return;
    syncing = true;
    _changed();
    var count = 0;
    try {
      while (_current(generation) && !_paused && !_limited && !searching && count < _maxPagesPerSync) {
        var advanced = false;
        for (final type in ['movie', 'series']) {
          if (serverTypes.contains(type)) continue;
          if (!_current(generation) || _paused || _limited || searching ||
              count >= _maxPagesPerSync || busy.isNotEmpty) return;
          final state = _browse[type];
          if (state == null || state.cursor == null) continue;
          advanced = true;
          await _waitCatalogPace();
          if (!_current(generation) || _paused || _limited || searching ||
              busy.isNotEmpty) return;
          count++;
          final error = await _fetchBrowse(type, generation);
          if (!_current(generation) || _paused || searching) return;
          if (error != null) {
            if (error.failure != AddonCatalogFailure.transient || count >= _maxPagesPerSync) return;
            await Future<void>.delayed(_pageInterval + const Duration(seconds: 2));
            if (!_current(generation) || _paused || _limited || searching || busy.isNotEmpty) return;
            count++;
            if (await _fetchBrowse(type, generation) != null) return;
          }
          if (_current(generation) && !_paused) await Future<void>.delayed(_pageInterval);
        }
        if (!advanced) break;
      }
    } finally {
      if (_current(generation)) {
        syncing = false;
        _changed();
      }
    }
  }

  Future<AddonCatalogException?> _fetchBrowse(String type, int generation) async {
    final state = _browse[type];
    final currentUri = uri;
    if (state == null || currentUri == null || state.cursor == null ||
        !_verified || busy.isNotEmpty || _limited) {
      return const AddonCatalogException('Catálogo no disponible');
    }
    final cursor = state.cursor!;
    state.serverVersion = null;
    state.serverFingerprint = null;
    busy.add(type);
    errors.remove(type);
    _changed();
    try {
      final page = await client.page(currentUri, state.catalog, skip: cursor);
      if (!_current(generation) || _browse[type] != state) return null;
      final before = state.seen.length;
      var contentChanged = false;
      var capHit = false;
      for (final item in page.titles) {
        final key = _identity(item);
        final previous = state.items[key];
        if (previous == null && state.items.length >= AddonCatalogCache.maxTitlesFor(type)) {
          capHit = true;
          break;
        }
        if (previous == null || !_sameTitle(previous, item)) {
          state.items[key] = item;
          final cached = encodeCachedTitle(item);
          if (cached == null) {
            state.cached.remove(key);
          } else {
            state.cached[key] = cached;
          }
          contentChanged = true;
        }
        state.seen.add(key);
      }
      final stalled = page.nextSkip != null &&
          (page.nextSkip! <= cursor || state.seen.length == before);
      final capped = capHit || (state.items.length >= AddonCatalogCache.maxTitlesFor(type) &&
          page.nextSkip != null);
      if (page.nextSkip == null || stalled || capped) {
        if (page.nextSkip == null && !capped) {
          // A true end of a new scan validates replacement of stale titles.
          final priorCount = state.items.length;
          state.items.removeWhere((key, _) => !state.seen.contains(key));
          state.cached.removeWhere((key, _) => !state.seen.contains(key));
          contentChanged = contentChanged || state.items.length != priorCount;
        }
        state.cursor = null;
        state.completedAt = DateTime.now().millisecondsSinceEpoch;
        state.seen.clear();
        state.capped = capped;
        if (capped) errors[type] = _capMessage;
      } else {
        state.cursor = page.nextSkip;
      }
      _publish(type, contentChanged: contentChanged);
      await _persistType(type, generation);
      return null;
    } on AddonCatalogException catch (error) {
      if (_current(generation)) {
        errors[type] = error.message;
        await _handleFailure(error, generation);
      }
      return error;
    } finally {
      if (_current(generation)) {
        _lastCatalogFinished = DateTime.now();
        busy.remove(type);
        _changed();
      }
    }
  }

  AddonCatalog? _searchCatalog(String type) {
    final options = manifest?.catalogs
        .where((catalog) => catalog.type == type && catalog.search)
        .toList() ?? const <AddonCatalog>[];
    if (options.isEmpty) return null;
    final full = options.where((catalog) => RegExp(r'complet|full|^all$',
        caseSensitive: false).hasMatch(catalog.name)).firstOrNull;
    final preferred = selected[type];
    return full ??
        options.where((catalog) => catalog.id == preferred?.id).firstOrNull ??
        options.where((catalog) => catalog.searchRequired).firstOrNull ??
        options.first;
  }

  /// A user may explicitly search the provider even before a browse scan is
  /// complete. Yield between requests, wait for the in-flight page, and give
  /// the latest submitted query priority over automatic browse pagination.
  /// Only one page of each advertised search resource is requested here.
  Future<void> searchCatalogs(String value) =>
      _queueSearch(value, const ['movie', 'series']);

  bool canSearch(String type) => _verified && _searchCatalog(type) != null;

  Future<void> _queueSearch(String value, List<String> types, {bool append = false}) async {
    final query = value.trim();
    if (_disposed || query.isEmpty || _paused) return;
    final generation = _generation;
    final ticket = ++_searchEpoch;
    bool current() => _current(generation) && ticket == _searchEpoch && !_paused;
    _resumeAfterSearch = _resumeAfterSearch || syncing;
    searching = true;
    _changed();
    try {
      await _waitForIdle(generation, ticket);
      if (!current() || !_verified || uri == null) return;
      if (_limited) {
        for (final type in types) {
          if (_searchCatalog(type) != null) {
            errors[type] = 'El addon ha alcanzado su límite de solicitudes. Inténtalo más tarde.';
          }
        }
        return;
      }
      for (final type in types) {
        if (!current() || _limited || !_verified) return;
        final recorded = _searchSources[type];
        final catalog = append
            ? manifest?.catalogs.where((c) => c.type == type &&
                c.id == recorded?.id && c.search).firstOrNull
            : _searchCatalog(type);
        if (catalog == null || (append && (searches[type] != query || next[type] == null))) continue;
        await _waitCatalogPace();
        if (!current() || _limited || busy.isNotEmpty) return;
        final error = await _fetchSearch(type, catalog, query, generation,
            ticket: ticket, append: append);
        if (error != null) {
          if (current()) _resumeAfterSearch = false;
          return;
        }
      }
    } finally {
      if (_current(generation) && ticket == _searchEpoch) {
        final resume = _resumeAfterSearch;
        _resumeAfterSearch = false;
        searching = false;
        _changed();
        // Keep the existing persisted browse cursor. Resume only if the
        // foreground scan was actually interrupted by this search.
        if (resume && !_paused && !_limited && _verified) {
          unawaited(syncCatalogs());
        }
      }
    }
  }

  Future<void> load(String type, {bool append = false, String search = ''}) async {
    final query = append ? (searches[type] ?? '') : search.trim();
    if (query.isNotEmpty) {
      await _queueSearch(query, [type], append: append);
      return;
    }
    final catalog = selected[type];
    if (catalog == null || uri == null || !_verified || searching || busy.isNotEmpty ||
        _limited || (append && next[type] == null) || catalog.searchRequired) return;
    final generation = _generation;
    if (_vpsConfigured && _vpsEligibleTypes().contains(type) &&
        (_checkingVps || _browse[type]?.serverVersion != null ||
            (_browse[type]?.items.isNotEmpty ?? false))) return;
    final state = _browse.putIfAbsent(type, () => _Browse(catalog));
    searches[type] = '';
    _searchSources.remove(type);
    if (!append && state.capacityMigrationPending && catalog.skip) state.expandCapacity();
    if (!append && state.cursor == null) {
      final fresh = DateTime.now().millisecondsSinceEpoch -
          state.completedAt < _refreshAfter.inMilliseconds;
      if (state.capped || fresh) return;
      state.restart();
    }
    await _fetchBrowse(type, generation);
  }

  Future<AddonCatalogException?> _fetchSearch(String type,
      AddonCatalog catalog, String query, int generation,
      {required int ticket, required bool append}) async {
    final currentUri = uri;
    if (currentUri == null || !_verified || !catalog.search || busy.isNotEmpty ||
        _limited || ticket != _searchEpoch) {
      return const AddonCatalogException('Catálogo no disponible');
    }
    final skip = append ? next[type] : 0;
    if (skip == null) return null;
    busy.add(type);
    errors.remove(type);
    _changed();
    try {
      final page = await client.page(currentUri, catalog, skip: skip, search: query);
      if (!_current(generation) || ticket != _searchEpoch) return null;
      final unique = <String, AddonTitle>{
        if (append) for (final item in titles[type] ?? const <AddonTitle>[]) _identity(item): item,
      };
      final before = unique.length;
      for (final item in page.titles) { unique.putIfAbsent(_identity(item), () => item); }
      titles[type] = List.unmodifiable(unique.values);
      final known = _searchKnown.putIfAbsent(type, () => {});
      var contentChanged = false;
      for (final item in page.titles) {
        final key = _identity(item);
        if (!known.containsKey(key) && known.length >= AddonCatalogCache.maxTitlesFor(type)) {
          known.remove(known.keys.first);
        }
        final previous = known[key];
        if (previous == null || !_sameTitle(previous, item)) {
          known[key] = item;
          contentChanged = true;
        }
      }
      _searchSources[type] = catalog;
      searches[type] = query;
      next[type] = append && unique.length == before ? null : page.nextSkip;
      _publish(type, contentChanged: contentChanged);
      return null;
    } on AddonCatalogException catch (error) {
      if (_current(generation)) {
        // A superseded query must not display an old query's error, but any
        // real provider cooldown/authorization denial applies to the source.
        if (ticket == _searchEpoch) errors[type] = error.message;
        await _handleFailure(error, generation);
      }
      return error;
    } finally {
      if (_current(generation)) {
        _lastCatalogFinished = DateTime.now();
        busy.remove(type);
        _changed();
      }
    }
  }

  @override
  void dispose() {
    AddonCatalogPreference.changes.removeListener(_preferenceChanged);
    _disposed = true;
    _generation++;
    _searchEpoch++;
    _wakeIdle();
    if (_ownsClient) client.close();
    if (_ownsVpsClient) _vpsClient.close();
    super.dispose();
  }
}

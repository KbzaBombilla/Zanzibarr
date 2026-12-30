import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../accounts/account_service.dart';
import 'addon_catalog_cache.dart';
import 'addon_catalog_client.dart';

const addonManifestStorageKey = 'marea.addons.private_manifest.v1';

class _Browse {
  _Browse(this.catalog);
  AddonCatalog catalog;
  final Map<String, AddonTitle> items = {};
  final Set<String> seen = {};
  int? cursor = 0;
  int completedAt = 0;

  void restart() {
    cursor = 0;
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
    Duration pageInterval = const Duration(milliseconds: 750),
    Duration refreshAfter = const Duration(hours: 12),
    int maxPagesPerSync = 200,
  }) : client = client ?? AddonCatalogClient(),
       _ownsClient = client == null,
       _storage = storage ?? const FlutterSecureStorage(),
       _cache = cache ?? AddonCatalogCache(),
       _pageInterval = pageInterval, _refreshAfter = refreshAfter,
       _maxPagesPerSync = maxPagesPerSync;

  final AddonCatalogClient client;
  final bool _ownsClient;
  final FlutterSecureStorage _storage;
  final AddonCatalogCache _cache;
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
  bool _accessDenied = false;
  bool _paused = false;
  int _notBefore = 0;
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
    // Session ID changes on another account/login; never include the token
    // itself in storage. Profiles within one account share the same catalog.
    final account = await AccountService(storage: _storage).session();
    final digest = sha256.convert(utf8.encode(jsonEncode([
      parsed.toString(), account?.endpoint.origin, account?.sessionId,
    ]))).toString();
    return (parsed, digest);
  }

  void _clear() {
    uri = null;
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
    cacheWarning = null;
  }

  void _publish(String type) {
    final browse = _browse[type];
    _known[type] = List.unmodifiable(<String, AddonTitle>{
      if (browse != null) ...browse.items,
      ...?_searchKnown[type],
    }.values);
    if ((searches[type] ?? '').isEmpty && browse != null) {
      titles[type] = List.unmodifiable(browse.items.values);
      next[type] = browse.cursor;
      searches[type] = '';
    }
  }

  Future<void> _hydrate(String scope, int generation) async {
    try {
      final raw = await _cache.read(scope);
      if (!_current(generation) || raw == null) return;
      final rate = raw['notBefore'];
      if (rate is int && rate >= 0) _notBefore = rate;
      final catalogs = raw['catalogs'];
      if (catalogs is! Map) return;
      for (final type in ['movie', 'series']) {
        final row = catalogs[type];
        if (row is! Map) continue;
        final catalog = decodeCachedCatalog(row['catalog'], type);
        if (catalog == null || row['items'] is! List) continue;
        final state = _Browse(catalog);
        for (final rawTitle in (row['items'] as List).take(AddonCatalogCache.maxTitles)) {
          final title = decodeCachedTitle(rawTitle, type);
          if (title != null) state.items[_identity(title)] = title;
        }
        final cursor = row['cursor'];
        state.cursor = cursor is int && cursor >= 0 && (catalog.skip || cursor == 0) ? cursor : null;
        final completed = row['completedAt'];
        if (completed is int && completed >= 0) state.completedAt = completed;
        if (row['seen'] is List) {
          state.seen.addAll((row['seen'] as List).whereType<String>()
              .where(state.items.containsKey).take(AddonCatalogCache.maxTitles));
        }
        _browse[type] = state;
        selected[type] = catalog;
        _publish(type);
      }
      if (selected.isNotEmpty) {
        // Cached declarations only, never cached playback permissions.
        manifest = AddonManifest('Addon', List.unmodifiable(selected.values));
        _changed();
      }
    } catch (_) {
      if (_current(generation)) cacheWarning = 'No se pudo leer el catálogo guardado.';
    }
  }

  Future<void> _persist(int generation) async {
    final scope = _scope;
    if (scope == null || !_current(generation)) return;
    final rows = <String, dynamic>{};
    for (final entry in _browse.entries) {
      final state = entry.value;
      final catalog = encodeCachedCatalog(state.catalog);
      if (catalog == null) continue;
      final cached = <String, dynamic>{};
      for (final item in state.items.entries) {
        final value = encodeCachedTitle(item.value);
        if (value != null) cached[item.key] = value;
      }
      rows[entry.key] = {
        'catalog': catalog,
        'items': cached.values.toList(growable: false),
        'cursor': state.cursor,
        'completedAt': state.completedAt,
        'seen': state.seen.where(cached.containsKey).toList(growable: false),
      };
    }
    try {
      await _cache.write(scope, {
        'version': 1, 'notBefore': _notBefore, 'catalogs': rows,
      });
      if (_current(generation)) cacheWarning = null;
    } catch (_) {
      if (_current(generation)) cacheWarning = 'No se pudo guardar el catálogo en este dispositivo.';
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
      await _persist(generation);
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
          if (state.catalog.skip != catalog.skip ||
              state.catalog.skipRequired != catalog.skipRequired ||
              !listEquals(state.catalog.skipOptions, catalog.skipOptions)) state.restart();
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
    try {
      final (_, scope) = await _configuredSource();
      if (_disposed) return;
      if (scope != _scope || (connectionError != null && !_limited && !_accessDenied)) {
        await restore();
      }
    } catch (_) {
      if (!_disposed) {
        _generation++;
        _clear();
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

  /// Continue from the persisted cursor, or refresh an older complete snapshot
  /// without replacing it until a valid traversal reaches its declared end.
  Future<void> syncCatalogs({bool refresh = false}) async {
    _paused = false;
    if (searching) {
      _resumeAfterSearch = true;
      return;
    }
    if (_disposed || !_verified || connecting || syncing || busy.isNotEmpty || _limited) return;
    final generation = _generation;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final type in ['movie', 'series']) {
      final catalog = selected[type];
      if (catalog == null || catalog.searchRequired) continue;
      final state = _browse.putIfAbsent(type, () => _Browse(catalog));
      if (state.cursor == null &&
          (refresh || now - state.completedAt >= _refreshAfter.inMilliseconds)) {
        state.restart();
      }
    }
    if (!_browse.values.any((state) => state.cursor != null)) return;
    syncing = true;
    _changed();
    var count = 0;
    try {
      while (_current(generation) && !_paused && !_limited && !searching && count < _maxPagesPerSync) {
        var advanced = false;
        for (final type in ['movie', 'series']) {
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
    busy.add(type);
    errors.remove(type);
    _changed();
    try {
      final page = await client.page(currentUri, state.catalog, skip: cursor);
      if (!_current(generation) || _browse[type] != state) return null;
      final before = state.seen.length;
      for (final item in page.titles) {
        final key = _identity(item);
        if (!state.items.containsKey(key) && state.items.length >= AddonCatalogCache.maxTitles) break;
        state.items[key] = item;
        state.seen.add(key);
      }
      final stalled = page.nextSkip != null &&
          (page.nextSkip! <= cursor || state.seen.length == before);
      final capped = state.items.length >= AddonCatalogCache.maxTitles;
      if (page.nextSkip == null || stalled || capped) {
        if (page.nextSkip == null && !capped) {
          // A true end of a new scan validates replacement of stale titles.
          state.items.removeWhere((key, _) => !state.seen.contains(key));
        }
        state.cursor = null;
        state.completedAt = DateTime.now().millisecondsSinceEpoch;
        state.seen.clear();
        if (capped) errors[type] = 'Se alcanzó el límite local del catálogo.';
      } else {
        state.cursor = page.nextSkip;
      }
      _publish(type);
      await _persist(generation);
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
    final state = _browse.putIfAbsent(type, () => _Browse(catalog));
    searches[type] = '';
    _searchSources.remove(type);
    if (!append) state.restart();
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
      for (final item in page.titles) {
        final key = _identity(item);
        if (!known.containsKey(key) && known.length >= AddonCatalogCache.maxTitles) {
          known.remove(known.keys.first);
        }
        known[key] = item;
      }
      _searchSources[type] = catalog;
      searches[type] = query;
      next[type] = append && unique.length == before ? null : page.nextSkip;
      _publish(type);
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
    _disposed = true;
    _generation++;
    _searchEpoch++;
    _wakeIdle();
    if (_ownsClient) client.close();
    super.dispose();
  }
}

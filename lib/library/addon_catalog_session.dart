import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'addon_catalog_client.dart';

const addonManifestStorageKey = 'marea.addons.private_manifest.v1';

/// A session scoped to the mobile catalog. No background crawl or R2 writes.
class AddonCatalogSession extends ChangeNotifier {
  AddonCatalogSession({AddonCatalogClient? client, FlutterSecureStorage? storage})
      : client = client ?? AddonCatalogClient(),
        _ownsClient = client == null,
        _storage = storage ?? const FlutterSecureStorage();

  final AddonCatalogClient client;
  final bool _ownsClient;
  final FlutterSecureStorage _storage;
  Uri? uri;
  AddonManifest? manifest;
  bool connecting = false;
  String? connectionError;
  final Map<String, AddonCatalog> selected = {};
  final Map<String, List<AddonTitle>> titles = {};
  final Map<String, Map<String, AddonTitle>> _known = {};
  List<AddonTitle> knownTitles(String type) =>
      _known[type]?.values.toList(growable: false) ?? const [];
  final Map<String, int?> next = {};
  final Map<String, String> errors = {};
  final Set<String> busy = {};
  final Map<String, String> searches = {};
  int _generation = 0;
  bool _disposed = false;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// Restore when the app opens its catalog or returns from addon settings.
  Future<void> restore() async {
    final generation = ++_generation;
    connecting = true;
    connectionError = null;
    uri = null;
    manifest = null;
    selected.clear();
    titles.clear();
    _known.clear();
    next.clear();
    busy.clear();
    errors.clear();
    searches.clear();
    _changed();
    try {
      final value = await _storage.read(key: addonManifestStorageKey);
      if (_disposed || generation != _generation) return;
      if (value == null || value.isEmpty) return;
      final parsed = AddonCatalogClient.parseManifestUrl(value);
      final result = await client.manifest(parsed);
      if (_disposed || generation != _generation) return;
      uri = parsed;
      manifest = result;
      for (final type in ['movie', 'series']) {
        final options = result.catalogs.where((c) => c.type == type).toList();
        if (options.isEmpty) continue;
        // Prefer a complete catalog when it is advertised; otherwise the
        // provider's first browseable catalog. Users can choose another.
        final browse = options.where((c) => !c.searchRequired).toList();
        final full = browse.where((c) => RegExp(r'complet|full|^all$',
            caseSensitive: false).hasMatch(c.name)).toList();
        selected[type] = full.isNotEmpty ? full.first :
            (browse.isNotEmpty ? browse.first : options.first);
      }
    } on AddonCatalogException catch (error) {
      if (!_disposed && generation == _generation) connectionError = error.message;
    } catch (_) {
      if (!_disposed && generation == _generation) {
        connectionError = 'No se pudo restaurar el addon.';
      }
    } finally {
      if (!_disposed && generation == _generation) {
        connecting = false;
        _changed();
      }
    }
  }

  Future<void> restoreIfChanged() async {
    try {
      final saved = await _storage.read(key: addonManifestStorageKey);
      if (_disposed) return;
      if (saved != uri?.toString() || connectionError != null) {
        await restore();
      }
    } catch (_) {
      // Preserve current catalog if secure storage temporarily fails.
    }
  }

  Future<void> select(String type, AddonCatalog catalog) async {
    if (busy.isNotEmpty || catalog.type != type ||
        !(manifest?.catalogs.contains(catalog) ?? false)) return;
    selected[type] = catalog;
    titles.remove(type);
    next.remove(type);
    errors.remove(type);
    searches.remove(type);
    _changed();
    if (!catalog.searchRequired) await load(type);
  }

  String _identity(AddonTitle item) => item.identityImdb ??
      (item.identityTmdb == null ? 'addon:${item.id}' : 'tmdb:${item.identityTmdb}');

  Future<void> load(String type, {bool append = false, String search = ''}) async {
    final catalog = selected[type];
    final currentUri = uri;
    if (catalog == null || currentUri == null || busy.isNotEmpty ||
        (append && next[type] == null)) return;
    final query = append ? (searches[type] ?? '') : search.trim();
    if (catalog.searchRequired && query.isEmpty) return;
    final generation = _generation;
    final skip = append ? next[type]! : 0;
    busy.add(type);
    errors.remove(type);
    _changed();
    try {
      final page = await client.page(currentUri, catalog, skip: skip, search: query);
      if (_disposed || generation != _generation) return;
      final unique = <String, AddonTitle>{
        if (append) for (final item in titles[type] ?? const <AddonTitle>[]) _identity(item): item,
      };
      final before = unique.length;
      for (final item in page.titles) {
        unique.putIfAbsent(_identity(item), () => item);
      }
      titles[type] = unique.values.toList(growable: false);
      final known = _known.putIfAbsent(type, () => {});
      for (final item in page.titles) { known[_identity(item)] = item; }
      // A server ignoring pagination must not cause an endless duplicate loop.
      next[type] = append && unique.length == before ? null : page.nextSkip;
      searches[type] = query;
    } on AddonCatalogException catch (error) {
      if (!_disposed && generation == _generation) errors[type] = error.message;
    } finally {
      if (!_disposed && generation == _generation) {
        busy.remove(type);
        _changed();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    if (_ownsClient) client.close();
    super.dispose();
  }
}

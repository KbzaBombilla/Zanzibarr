import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../storage/off_thread.dart';
import 'addon_catalog_client.dart';

/// Local catalog metadata only, in the app's private support directory.
/// The filename is an opaque SHA-256 scope; neither the installation URL nor
/// an account credential, stream URI, proxy header or search query is written.
class AddonCatalogCache {
  AddonCatalogCache({Directory? directory}) : _directory = directory;
  final Directory? _directory;

  static final Map<String, Future<void>> _pending = {};
  static const maxBytes = 24 * 1024 * 1024;
  static const maxTitles = 20000;

  Future<File> _file(String scope) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(scope)) {
      throw const FormatException('Invalid catalog cache scope');
    }
    final root = _directory ?? await getApplicationSupportDirectory();
    return File('${root.path}/marea_addon_catalog/v1/$scope.json');
  }

  Future<Map<String, dynamic>?> read(String scope) async {
    final file = await _file(scope);
    try { await _pending[file.path]; } catch (_) {}
    if (!await file.exists()) return null;
    if (await file.length() > maxBytes) return null;
    final value = await jsonDecodeOffThread(await file.readAsString());
    if (value is! Map<String, dynamic> || value['version'] != 1) return null;
    return value;
  }

  Future<void> write(String scope, Map<String, dynamic> value) async {
    final file = await _file(scope);
    await _serialize(file.path, () async {
    await file.parent.create(recursive: true);
    final encoded = await jsonEncodeOffThread(value);
    if (encoded.length > maxBytes) throw const FormatException('Catalog cache limit');
    final temp = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
    try {
      await temp.writeAsString(encoded, flush: true);
      if (await temp.length() > maxBytes) throw const FormatException('Catalog cache limit');
      await temp.rename(file.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
    });
  }

  static Future<void> _serialize(String path, Future<void> Function() action) async {
    final previous = _pending[path];
    final next = previous == null ? Future<void>.sync(action) : previous.then((_) => action(), onError: (Object _, StackTrace __) => action());
    _pending[path] = next;
    try { await next; } finally {
      if (identical(_pending[path], next)) _pending.remove(path);
    }
  }

  Future<void> remove(String scope) async {
    final file = await _file(scope);
    await _serialize(file.path, () async {
      if (await file.exists()) await file.delete();
    });
  }
}

bool _idSafe(String value) => value.isNotEmpty && value.length <= 300 &&
    value != '.' && value != '..' &&
    !value.contains(RegExp(r'[/\\?#&=\s]'));

String? _safeText(Object? value, int length) {
  if (value is! String || value.isEmpty ||
      value.contains(RegExp(r'://|[?&](?:token|key|auth|password)=', caseSensitive: false))) return null;
  return value.length > length ? value.substring(0, length) : value;
}

/// Only persist strictly known public art shapes, not arbitrary addon URLs.
/// On a live refresh the original poster remains available in memory.
Uri? _publicPoster(Uri? uri) {
  if (uri == null || uri.scheme != 'https' || uri.hasQuery ||
      uri.hasFragment || uri.userInfo.isNotEmpty || uri.hasPort) return null;
  if (uri.host == 'image.tmdb.org' &&
      RegExp(r'^/t/p/(?:w[0-9]+|original)/[A-Za-z0-9_-]+\.(?:jpg|jpeg|png|webp)$').hasMatch(uri.path)) {
    return uri;
  }
  if (uri.host == 'images.metahub.space' &&
      RegExp(r'^/poster/(?:small|medium|large)/tt[0-9]+/img$').hasMatch(uri.path)) return uri;
  return null;
}

Map<String, dynamic>? encodeCachedTitle(AddonTitle item) {
  if (!_idSafe(item.id) || (item.type != 'movie' && item.type != 'series')) return null;
  final name = _safeText(item.name, 300);
  if (name == null) return null;
  final poster = _publicPoster(item.poster);
  final imdb = item.identityImdb;
  final release = _safeText(item.releaseInfo, 80);
  final description = _safeText(item.description, 1000);
  // Episode metadata is resolved on demand from the live manifest. Only
  // bounded, URL-free descriptive text is persisted.
  return {
    'id': item.id, 'type': item.type, 'name': name,
    if (poster != null) 'poster': poster.toString(),
    if (release != null) 'releaseInfo': release,
    if (description != null) 'description': description,
    if (imdb != null && RegExp(r'^tt[0-9]+$').hasMatch(imdb)) 'imdbId': imdb,
    if ((item.identityTmdb ?? 0) > 0) 'tmdbId': item.identityTmdb,
  };
}

AddonTitle? decodeCachedTitle(Object? raw, String type) {
  if (raw is! Map || raw['type'] != type || raw['id'] is! String ||
      !_idSafe(raw['id'] as String)) return null;
  final name = _safeText(raw['name'], 300);
  if (name == null) return null;
  final imdb = raw['imdbId'];
  final tmdb = raw['tmdbId'];
  final poster = raw['poster'];
  return AddonTitle(id: raw['id'] as String, type: type, name: name,
    poster: poster is String ? _publicPoster(Uri.tryParse(poster)) : null,
    releaseInfo: _safeText(raw['releaseInfo'], 80),
    description: _safeText(raw['description'], 1000),
    imdbId: imdb is String && RegExp(r'^tt[0-9]+$').hasMatch(imdb) ? imdb : null,
    tmdbId: tmdb is int && tmdb > 0 ? tmdb : null);
}

Map<String, dynamic>? encodeCachedCatalog(AddonCatalog catalog) {
  if (!_idSafe(catalog.id) || catalog.searchRequired) return null;
  return {'id': catalog.id, 'type': catalog.type,
    'name': _safeText(catalog.name, 300) ?? 'Catálogo',
    'search': catalog.search, 'skip': catalog.skip,
    'skipRequired': catalog.skipRequired, 'skipOptions': catalog.skipOptions};
}

AddonCatalog? decodeCachedCatalog(Object? raw, String type) {
  if (raw is! Map || raw['type'] != type || raw['id'] is! String ||
      !_idSafe(raw['id'] as String)) return null;
  return AddonCatalog(id: raw['id'] as String, type: type,
    name: _safeText(raw['name'], 300) ?? 'Catálogo',
    search: raw['search'] == true, skip: raw['skip'] == true, searchRequired: false,
    skipRequired: raw['skipRequired'] == true,
    skipOptions: raw['skipOptions'] is List ? List.unmodifiable((raw['skipOptions'] as List).whereType<int>().where((n) => n >= 0)) : const []);
}

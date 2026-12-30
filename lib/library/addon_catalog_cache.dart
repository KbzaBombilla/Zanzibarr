import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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
  static const maxBytes = 24 * 1024 * 1024; // Legacy combined JSON size.
  static const legacyMaxTitles = 20000;
  static const maxMovies = 35000;
  static const maxSeries = 15000;
  static int maxTitlesFor(String type) => type == 'movie' ? maxMovies : maxSeries;
  // Retain already downloaded series from the old, higher series cap.
  static int restoreLimitFor(String type) => type == 'movie' ? maxMovies : legacyMaxTitles;
  static const maxCompressedBytes = 24 * 1024 * 1024;
  static const maxDecodedBytes = 64 * 1024 * 1024;

  Future<Directory> _root(String scope) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(scope)) {
      throw const FormatException('Invalid catalog cache scope');
    }
    return _directory ?? await getApplicationSupportDirectory();
  }

  Future<File> _legacy(String scope) async =>
      File('${(await _root(scope)).path}/marea_addon_catalog/v1/$scope.json');

  Future<Directory> _directoryV2(String scope) async =>
      Directory('${(await _root(scope)).path}/marea_addon_catalog/v2/$scope');

  /// Existing valid v1 data remains readable during migration (including
  /// a type not yet written in v2). V2 replaces only the matching type.
  Future<Map<String, dynamic>?> read(String scope) async {
    final directory = await _directoryV2(scope);
    try { await _pending[directory.path]; } catch (_) {}
    final legacy = await _legacy(scope);
    final catalogs = <String, dynamic>{};
    var notBefore = 0;
    var sawFile = false;
    var valid = false;
    var rateV2 = false;

    for (final type in ['movie','series','rate']) {
      final file = File('${directory.path}/$type.json.gz');
      if (!await file.exists()) continue;
      sawFile = true;
      try {
        if (await file.length() > maxCompressedBytes) continue;
        final row = await runOffThread(_decodeSnapshot, await file.readAsBytes());
        if (row['version'] != 2 || row['type'] != type) continue;
        if (type == 'rate') {
          if (row['notBefore'] is int) {
            notBefore = row['notBefore'] as int;
            rateV2 = true;
            valid = true;
          }
        } else if (row['row'] is Map && row['row']['items'] is List) {
          catalogs[type] = row['row'];
          valid = true;
        }
      } catch (_) {
        // Keep the valid legacy type if v2 could not be decoded.
      }
    }

    // Once both independent type snapshots exist, no need to parse the
    // old combined JSON on every startup. A v2 page is only written after
    // the previous provider cooldown has elapsed. Keep v1 on disk intact.
    if (!rateV2 || !catalogs.containsKey('movie') || !catalogs.containsKey('series')) {
      if (await legacy.exists()) {
        sawFile = true;
        try {
          if (await legacy.length() <= maxBytes) {
            final raw = await jsonDecodeOffThread(await legacy.readAsString());
            if (raw is Map<String, dynamic> && raw['version'] == 1) {
              final rows = raw['catalogs'];
              if (rows is Map) {
                for (final type in ['movie', 'series']) {
                  if (!catalogs.containsKey(type) && rows[type] is Map) catalogs[type] = rows[type];
                }
              }
              if (!rateV2 && raw['notBefore'] is int) notBefore = raw['notBefore'] as int;
              valid = true;
            }
          }
        } catch (_) {
          // A bad old file must not prevent use of independent valid v2 files.
        }
      }
  
    }
    if (sawFile && !valid) throw const FormatException('Unreadable catalog cache');
    if (!valid) return null;
    return {'version': 2, 'notBefore': notBefore, 'catalogs': catalogs, 'v2Rate':rateV2};
  }

  /// Each page changes only one type. Compression and JSON encoding both
  /// run outside the UI isolate; atomic replacement preserves the previous
  /// valid checkpoint if the app closes or storage fails during a write.
  /// Returns true only if a rare oversized row needed reduced descriptions.
  Future<bool> writeType(String scope, String type, Map<String, dynamic> row) async {
    if (type != 'movie' && type != 'series') throw const FormatException('Invalid catalog type');
    final directory = await _directoryV2(scope);
    var compact = false;
    await _serialize(directory.path, () async {
      final packed = await runOffThread(_encodeSnapshot,
          <String, dynamic>{'version':2,'type':type,'row':row});
      compact = packed.compact;
      await _atomicWrite(File('${directory.path}/$type.json.gz'), packed.bytes);
    });
    return compact;
  }

  /// Cooldown is source-wide and does not rewrite either catalog snapshot.
  Future<void> writeRateLimit(String scope, int notBefore) async {
    final directory = await _directoryV2(scope);
    await _serialize(directory.path, () async {
      final packed = await runOffThread(_encodeSnapshot,
          <String, dynamic>{'version':2, 'type':'rate','notBefore':notBefore});
      await _atomicWrite(File('${directory.path}/rate.json.gz'), packed.bytes);
    });
  }

  static Future<void> _atomicWrite(File file, Uint8List bytes) async {
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
    try {
      await temp.writeAsBytes(bytes, flush:true);
      await temp.rename(file.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  static Future<void> _serialize(String path, Future<void> Function() action) async {
    final previous = _pending[path];
    final next = previous == null ? Future<void>.sync(action) :
        previous.then((_) => action(), onError: (Object _, StackTrace __) => action());
    _pending[path] = next;
    try { await next; } finally {
      if (identical(_pending[path], next)) _pending.remove(path);
    }
  }

  Future<void> remove(String scope) async {
    final directory = await _directoryV2(scope);
    final legacy = await _legacy(scope);
    await _serialize(directory.path, () async {
      if (await legacy.exists()) await legacy.delete();
      if (await directory.exists()) await directory.delete(recursive:true);
    });
  }
}

/// Fast compression is sufficient because catalog field names/title text are
/// repetitive. If an unusually large metadata payload exceeds either bound,
/// retain IDs/titles and cursor with shorter details rather than lose progress.
({Uint8List bytes, bool compact}) _encodeSnapshot(Map<String, dynamic> value) {
  Uint8List? pack(Map<String,dynamic> input) {
    final raw = utf8.encode(jsonEncode(input));
    if (raw.length > AddonCatalogCache.maxDecodedBytes) return null;
    final compressed = GZipCodec(level:1).encode(raw);
    if (compressed.length > AddonCatalogCache.maxCompressedBytes) return null;
    return Uint8List.fromList(compressed);
  }

  final full = pack(value);
  if (full != null) return (bytes:full,compact:false);
  final row = value['row'];
  if (row is! Map || row['items'] is! List) throw const FormatException('Catalog cache limit');
  for (final detailLevel in [0,1,2]) {
    final items = [
      for (final raw in row['items'] as List)
        if (raw is Map)
          <String,dynamic>{
            for (final entry in raw.entries)
              if (entry.key is String && entry.key != 'description' &&
                  (detailLevel == 0 || (entry.key != 'poster' && entry.key != 'releaseInfo')))
                (entry.key as String): detailLevel == 2 && entry.key == 'name' &&
                    entry.value is String && (entry.value as String).length > 96
                    ? (entry.value as String).substring(0,96) : entry.value,
          },
    ];
    final compact = pack({...value, 'row':{...row,'items':items}});
    if (compact != null) return (bytes:compact,compact:true);
  }
  throw const FormatException('Catalog cache limit');
}

class _BoundedDecodeSink implements Sink<List<int>> {
  final bytes = BytesBuilder(copy:false);
  @override
  void add(List<int> data) {
    if (bytes.length + data.length > AddonCatalogCache.maxDecodedBytes) {
      throw const FormatException('Catalog cache limit');
    }
    bytes.add(data);
  }
  @override
  void close() {}
}

Map<String,dynamic> _decodeSnapshot(Uint8List input) {
  final sink = _BoundedDecodeSink();
  final decoder = gzip.decoder.startChunkedConversion(sink);
  decoder.add(input);
  decoder.close();
  final value = jsonDecode(utf8.decode(sink.bytes.takeBytes()));
  if (value is! Map<String,dynamic>) throw const FormatException('Invalid catalog cache');
  return value;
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

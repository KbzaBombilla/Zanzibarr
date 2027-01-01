import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../accounts/account_service.dart';
import '../storage/off_thread.dart';
import 'addon_catalog_cache.dart';
import 'addon_catalog_client.dart';

Future<String> addonLocalScope(Uri parsed, FlutterSecureStorage storage) async {
  final account = await AccountService(storage: storage).session();
  return sha256.convert(utf8.encode(jsonEncode([
    parsed.toString(), account?.endpoint.origin, account?.sessionId,
  ]))).toString();
}

class AddonVpsConfig {
  AddonVpsConfig(String address, String value)
      : base = _base(address), token = _token(value);
  final Uri base;
  final String token;
  static Uri _base(String value) {
    final parsed = Uri.tryParse(value.trim());
    if (parsed == null || parsed.scheme != 'https' || parsed.host.isEmpty ||
        parsed.userInfo.isNotEmpty || parsed.hasFragment || parsed.hasQuery ||
        (parsed.path.isNotEmpty && parsed.path != '/')) {
      throw const FormatException('Introduce la dirección HTTPS del servidor, sin ruta.');
    }
    return Uri.parse(parsed.origin);
  }
  static String _token(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty || normalized.length > 4096 ||
        !RegExp(r'^[A-Za-z0-9._~+/-]+=*$').hasMatch(normalized)) {
      throw const FormatException('Token del servidor no válido.');
    }
    return normalized;
  }

  String get fingerprint => sha256.convert(utf8.encode(jsonEncode([
    base.toString(), token,
  ]))).toString();

  static String storageKey(String scope) => 'marea.addons.vps.v1.$scope';

  static Future<AddonVpsConfig?> read(FlutterSecureStorage storage, String scope) async {
    final raw = await storage.read(key: storageKey(scope));
    if (raw == null) return null;
    final data = jsonDecode(raw);
    if (data is! Map || data['base'] is! String || data['token'] is! String) {
      throw const FormatException('Configuración del servidor no válida.');
    }
    return AddonVpsConfig(data['base'] as String, data['token'] as String);
  }

  Future<void> save(FlutterSecureStorage storage, String scope) =>
      storage.write(key: storageKey(scope), value: jsonEncode({
        'base': base.toString(), 'token': token,
      }));
}

class AddonVpsSnapshot {
  const AddonVpsSnapshot(this.version, this.titles, this.catalogIds);
  final String version;
  final Map<String, List<AddonTitle>> titles;
  final Map<String, String?> catalogIds;
}

class AddonVpsCatalogClient {
  AddonVpsCatalogClient({http.Client? client})
      : _client = client ?? http.Client(), _owned = client == null;
  final http.Client _client;
  final bool _owned;
  static const _maxBytes = 64 * 1024 * 1024;

  static String sourceKey(Uri manifest) =>
      sha256.convert(utf8.encode(manifest.toString())).toString();
  static bool validVersion(Object? value) =>
      value is String && RegExp(r'^[A-Za-z0-9._-]{1,128}$').hasMatch(value);

  /// Returns null exclusively for a validated not-modified response.
  Future<AddonVpsSnapshot?> fetch(AddonVpsConfig config, Uri manifest, {String? version}) async {
    final source = sourceKey(manifest);
    final request = http.Request('GET', config.base.replace(
      path: '/v1/catalog/$source/snapshot',
    ))..followRedirects = false;
    request.headers['Authorization'] = 'Bearer ${config.token}';
    request.headers['Accept'] = 'application/json';
    if (validVersion(version)) request.headers['If-None-Match'] = '"$version"';
    final response = await _client.send(request).timeout(const Duration(seconds: 30));
    if (response.statusCode == 304 && validVersion(version)) {
      await response.stream.drain<void>().timeout(const Duration(seconds: 30));
      return null;
    }
    if (response.statusCode != 200) {
      // Cancel instead of following redirects or accepting login/error pages.
      final sub = response.stream.listen((_) {});
      await sub.cancel();
      throw const FormatException('Catálogo del servidor no disponible.');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(const Duration(seconds: 30))) {
      if (bytes.length + chunk.length > _maxBytes) {
        throw const FormatException('Catálogo del servidor demasiado grande.');
      }
      bytes.add(chunk);
    }
    return runOffThread(_decodeVpsSnapshot, (
      bytes: bytes.takeBytes(), source: source, etag: response.headers['etag'],
    ));
  }

  void close() {
    if (_owned) _client.close();
  }
}

AddonVpsSnapshot _decodeVpsSnapshot(({Uint8List bytes, String source, String? etag}) input) {
    final raw = jsonDecode(utf8.decode(input.bytes));
    final source = input.source;
    if (raw is! Map || raw['sourceKey'] != source || !AddonVpsCatalogClient.validVersion(raw['version']) ||
        input.etag != '"${raw['version']}"' ||
        DateTime.tryParse('${raw['updatedAt']}') == null ||
        raw['complete'] is! Map || raw['complete']['movies'] != true ||
        raw['complete']['series'] != true) {
      throw const FormatException('Catálogo del servidor incompleto o no válido.');
    }
    final titles = <String, List<AddonTitle>>{};
    for (final type in ['movie', 'series']) {
      final rows = raw[type == 'movie' ? 'movies' : 'series'];
      if (rows is! List || rows.length > AddonCatalogCache.maxTitlesFor(type)) {
        throw const FormatException('Catálogo del servidor fuera del límite local.');
      }
      final items = <AddonTitle>[];
      for (final row in rows) {
        if (row is! Map) throw const FormatException('Ficha del servidor no válida.');
        final title = decodeCachedTitle({
          ...row,
          'imdbId': row['imdbId'] ?? row['imdb_id'],
          'tmdbId': int.tryParse('${row['tmdbId'] ?? row['tmdb_id'] ?? ''}'),
        }, type);
        if (title == null) throw const FormatException('Ficha del servidor no válida.');
        items.add(title);
      }
      titles[type] = items;
    }
    final catalogIds = raw['catalogIds'];
    if (catalogIds is! Map ||
        catalogIds['movies'] is! String || catalogIds['series'] is! String) {
      throw const FormatException('Catálogos del servidor no válidos.');
    }
    return AddonVpsSnapshot(raw['version'] as String, titles, {
      'movie': catalogIds['movies'] as String, 'series': catalogIds['series'] as String,
    });
}

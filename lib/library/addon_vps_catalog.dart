import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../network/trusted_http_client.dart';
import '../storage/off_thread.dart';
import 'addon_catalog_cache.dart';
import 'addon_catalog_client.dart';

String vpsSourceKey(Uri manifest) => sha256.convert(utf8.encode(manifest.toString())).toString();

class VpsCatalogConfig {
  VpsCatalogConfig(String address, this.token) : base = _parse(address) {
    if (token.length < 16 || token.length > 512 || token.contains(RegExp(r'[^\x21-\x7e]'))) {
      throw const FormatException('Token privado no válido.');
    }
  }
  final Uri base;
  final String token;
  static const _prefix = 'marea.addons.vps_catalog.v1.';
  String get binding => sha256.convert(utf8.encode(jsonEncode([base.toString(), token]))).toString();

  static Uri _parse(String address) {
    final uri = Uri.tryParse(address.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
        uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const FormatException('Introduce la dirección HTTPS del servidor, sin ruta.');
    }
    return Uri.parse(uri.origin);
  }
  static Future<VpsCatalogConfig?> read(FlutterSecureStorage storage, String scope) async {
    final value = await storage.read(key: '$_prefix$scope');
    if (value == null) return null;
    final row = jsonDecode(value);
    if (row is! Map || row['base'] is! String || row['token'] is! String) {
      throw const FormatException('Configuración privada no válida.');
    }
    return VpsCatalogConfig(row['base'] as String, row['token'] as String);
  }
  Future<void> save(FlutterSecureStorage storage, String scope) =>
      storage.write(key: '$_prefix$scope', value: jsonEncode({'base':base.toString(),'token':token}));
  static Future<void> remove(FlutterSecureStorage storage, String scope) =>
      storage.delete(key: '$_prefix$scope');
}

class VpsCatalogSnapshot {
  const VpsCatalogSnapshot(this.etag, this.titles, this.catalogIds);
  final String etag;
  final Map<String,List<AddonTitle>> titles;
  final Map<String,String?> catalogIds;
}

class VpsCatalogClient {
  VpsCatalogClient({http.Client? client})
      : _client = client ?? createMareaHttpClient(), _owns = client == null;
  final http.Client _client;
  final bool _owns;
  static bool validEtag(String? v) => v != null && RegExp(r'^"[A-Za-z0-9._-]{1,128}"$').hasMatch(v);

  Future<VpsCatalogSnapshot?> snapshot(VpsCatalogConfig config, Uri manifest, {String? etag}) async {
    final key = vpsSourceKey(manifest);
    final request = http.Request('GET', config.base.replace(path:'/v1/catalog/$key/snapshot'))
        ..followRedirects = false
        ..headers['Authorization'] = 'Bearer ${config.token}'
        ..headers['Accept'] = 'application/json';
    if (validEtag(etag)) request.headers['If-None-Match'] = etag!;
    try {
      final result = await _client.send(request).timeout(const Duration(seconds: 30));
      if (result.statusCode == 304 && validEtag(etag)) {
        await result.stream.drain<void>().timeout(const Duration(seconds: 30));
        return null;
      }
      if (result.statusCode != 200) throw const FormatException('Respuesta VPS no válida.');
      final tag = result.headers['etag'];
      if (!validEtag(tag)) throw const FormatException('Versión VPS no válida.');
      final bytes = BytesBuilder(copy:false);
      await for (final part in result.stream.timeout(const Duration(seconds:30))) {
        if (bytes.length + part.length > AddonCatalogCache.maxDecodedBytes) {
          throw const FormatException('Catálogo VPS demasiado grande.');
        }
        bytes.add(part);
      }
      return await runOffThread(_decode, (bytes:bytes.takeBytes(), key:key, etag:tag!));
    } catch (_) {
      throw const FormatException('No se pudo consultar el catálogo privado.');
    }
  }
  void close() { if (_owns) _client.close(); }
}

VpsCatalogSnapshot _decode(({Uint8List bytes,String key,String etag}) input) {
  final raw = jsonDecode(utf8.decode(input.bytes));
  if (raw is! Map || raw['sourceKey'] != input.key ||
      raw['version'] is! String || '"${raw['version']}"' != input.etag ||
      raw['updatedAt'] is! String || DateTime.tryParse(raw['updatedAt'] as String) == null ||
      raw['complete'] is! Map || raw['complete']['movies'] != true ||
      raw['complete']['series'] != true) throw const FormatException('Catálogo incompleto.');
  final rawIds = raw['catalogIds'];
  if (rawIds is! Map) throw const FormatException('Identificadores VPS no válidos.');
  final ids = <String,String?>{};
  final titles = <String,List<AddonTitle>>{};
  for (final type in ['movie','series']) {
    final plural = type == 'movie' ? 'movies' : 'series';
    final id = rawIds[plural];
    if (!rawIds.containsKey(plural) || (id != null && id is! String)) {
      throw const FormatException('Identificador VPS no válido.');
    }
    ids[type] = id as String?;
    final values = raw[plural];
    if (values is! List || values.length > AddonCatalogCache.maxTitlesFor(type)) {
      throw const FormatException('Límite VPS no válido.');
    }
    final list = <AddonTitle>[];
    for (final item in values) {
      if (item is! Map) throw const FormatException('Ficha VPS no válida.');
      final title = decodeCachedTitle({
        ...item,
        'imdbId':item['imdbId'] ?? item['imdb_id'],
        'tmdbId':int.tryParse('${item['tmdbId'] ?? item['tmdb_id'] ?? ''}'),
      },type);
      if (title == null) throw const FormatException('Ficha VPS no válida.');
      list.add(title);
    }
    titles[type] = list;
  }
  return VpsCatalogSnapshot(input.etag,titles,ids);
}

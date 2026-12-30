import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Read-only Stremio manifest/catalog negotiation. No video, NZB, stream
/// endpoints, credentials extraction, bulk enumeration or automatic retries.
class AddonCatalogException implements Exception {
  const AddonCatalogException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AddonCatalog {
  const AddonCatalog({
    required this.type, required this.id, required this.name,
    required this.search, required this.skip, required this.searchRequired,
  });
  final String type;
  final String id;
  final String name;
  final bool search;
  final bool skip;
  final bool searchRequired;
}

class AddonManifest {
  const AddonManifest(this.name, this.catalogs);
  final String name;
  final List<AddonCatalog> catalogs;
}

class AddonTitle {
  const AddonTitle({
    required this.id, required this.type, required this.name,
    this.poster, this.description, this.releaseInfo,
  });
  final String id;
  final String type;
  final String name;
  final Uri? poster;
  final String? description;
  final String? releaseInfo;
}

class AddonPage {
  const AddonPage(this.titles, this.nextSkip);
  final List<AddonTitle> titles;
  final int? nextSkip;
}

class AddonCatalogClient {
  AddonCatalogClient({http.Client? client})
      : _client = client ?? http.Client(), _ownsClient = client == null;
  final http.Client _client;
  final bool _ownsClient;

  static Uri parseManifestUrl(String value) {
    final cleaned = value.trim().replaceFirst(RegExp(r'^stremio://', caseSensitive: false), 'https://');
    final uri = Uri.tryParse(cleaned);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
        uri.userInfo.isNotEmpty || uri.hasFragment ||
        uri.pathSegments.isEmpty || uri.pathSegments.last != 'manifest.json') {
      throw const AddonCatalogException('Introduce una URL HTTPS de instalación que termine en manifest.json.');
    }
    return uri;
  }

  static String? _text(Object? value, {int limit = 300}) {
    if (value is! String || value.trim().isEmpty) return null;
    final text = value.trim();
    return text.length > limit ? text.substring(0, limit) : text;
  }

  Future<Map<String, dynamic>> _get(Uri uri) async {
    try {
      final request = http.Request('GET', uri)..followRedirects = false;
      request.headers['Accept'] = 'application/json';
      final response = await _client.send(request).timeout(const Duration(seconds: 15));
      if (response.statusCode == 429) {
        throw const AddonCatalogException('El addon ha alcanzado su límite de solicitudes. Inténtalo más tarde.');
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const AddonCatalogException('El addon no autoriza esta consulta. Revisa tu acceso.');
      }
      if (response.statusCode != 200) {
        throw const AddonCatalogException('No se pudo consultar el addon.');
      }
      const max = 2 * 1024 * 1024;
      if ((response.contentLength ?? 0) > max) {
        throw const AddonCatalogException('La respuesta del addon es demasiado grande.');
      }
      final bytes = <int>[];
      await for (final part in response.stream.timeout(const Duration(seconds: 15))) {
        if (bytes.length + part.length > max) {
          throw const AddonCatalogException('La respuesta del addon es demasiado grande.');
        }
        bytes.addAll(part);
      }
      final json = jsonDecode(utf8.decode(bytes));
      if (json is! Map<String, dynamic>) {
        throw const AddonCatalogException('Formato de respuesta no válido.');
      }
      return json;
    } on AddonCatalogException {
      rethrow;
    } catch (_) {
      // Do not surface exceptions containing a private installation URL.
      throw const AddonCatalogException('No se pudo conectar al addon o la respuesta no es válida.');
    }
  }

  Future<AddonManifest> manifest(Uri uri) async {
    final data = await _get(uri);
    final name = _text(data['name']) ?? 'Addon';
    final resources = data['resources'];
    final declaresCatalog = resources is List && resources.any((r) =>
      r == 'catalog' || (r is Map && r['name'] == 'catalog'));
    final catalogs = <AddonCatalog>[];
    if (declaresCatalog && data['catalogs'] is List) {
      for (final item in (data['catalogs'] as List).take(100)) {
        if (item is! Map) continue;
        final type = item['type'];
        final id = _text(item['id']);
        if ((type != 'movie' && type != 'series') || id == null ||
            id == '.' || id == '..' || id.contains('/') || id.contains('\\')) continue;
        final extra = item['extra'];
        final options = extra is List ? extra.whereType<Map>().toList() : const <Map>[];
        final search = options.any((e) => e['name'] == 'search') ||
            (item['extraSupported'] is List && (item['extraSupported'] as List).contains('search'));
        final skip = options.any((e) => e['name'] == 'skip') ||
            (item['extraSupported'] is List && (item['extraSupported'] as List).contains('skip'));
        final searchRequired = options.any((e) => e['name'] == 'search' && e['isRequired'] == true);
        final anyOtherRequired = options.any((e) => e['isRequired'] == true && e['name'] != 'search' && e['name'] != 'skip');
        if (anyOtherRequired) continue;
        catalogs.add(AddonCatalog(type: type as String, id: id,
          name: _text(item['name']) ?? id, search: search, skip: skip,
          searchRequired: searchRequired));
      }
    }
    return AddonManifest(name, List.unmodifiable(catalogs));
  }

  Future<AddonPage> page(Uri uri, AddonCatalog catalog,
      {int skip = 0, String search = ''}) async {
    if (skip < 0 || (skip != 0 && !catalog.skip)) {
      throw const AddonCatalogException('Este catálogo no ofrece paginación.');
    }
    final query = search.trim();
    if (catalog.searchRequired && query.isEmpty) {
      throw const AddonCatalogException('Escribe un título para buscar en este catálogo.');
    }
    if (query.isNotEmpty && !catalog.search) {
      throw const AddonCatalogException('Este catálogo no ofrece búsqueda.');
    }
    final extra = [
      if (query.isNotEmpty) 'search=${Uri.encodeQueryComponent(query)}',
      if (skip != 0) 'skip=$skip',
    ].join('&');
    final base = uri.pathSegments.take(uri.pathSegments.length - 1).toList();
    // Only the standardized manifest-declared catalog resource is requested,
    // from the same origin. Additional pages require an explicit user action.
    final path = [
      ...base.map(Uri.encodeComponent), 'catalog', Uri.encodeComponent(catalog.type),
      if (extra.isEmpty) '${Uri.encodeComponent(catalog.id)}.json'
      else Uri.encodeComponent(catalog.id),
      if (extra.isNotEmpty) '$extra.json',
    ].join('/');
    final request = Uri.parse('${uri.origin}/$path${uri.hasQuery ? '?'+uri.query : ''}');
    final data = await _get(request);
    final metas = data['metas'];
    if (metas is! List) throw const AddonCatalogException('El addon no devolvió un catálogo válido.');
    final results = <String, AddonTitle>{};
    for (final item in metas.take(200)) {
      if (item is! Map) continue;
      final id = _text(item['id']), name = _text(item['name']);
      final type = item['type'];
      if (id == null || name == null || type != catalog.type) continue;
      final p = Uri.tryParse(_text(item['poster'], limit: 2048) ?? '');
      final poster = p != null && p.scheme == 'https' && p.host.isNotEmpty &&
          p.userInfo.isEmpty ? p : null;
      results.putIfAbsent('$type:$id', () => AddonTitle(
        id: id, type: type as String, name: name, poster: poster,
        description: _text(item['description'], limit: 2000),
        releaseInfo: _text(item['releaseInfo'], limit: 80),
      ));
    }
    return AddonPage(List.unmodifiable(results.values),
      catalog.skip && metas.isNotEmpty ? skip + metas.length : null);
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}

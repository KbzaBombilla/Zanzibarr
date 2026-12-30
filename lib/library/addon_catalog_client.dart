import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../network/trusted_http_client.dart';

/// Standard Stremio catalog, metadata and direct HTTPS playback negotiation.
/// No NZB exports, credential extraction, undeclared discovery or stream prefetch.
/// The foreground catalog session may advance manifest-declared pages.
enum AddonCatalogFailure { transient, rateLimit, authorization, other }

class AddonCatalogException implements Exception {
  const AddonCatalogException(this.message, {this.failure = AddonCatalogFailure.other, this.retryAfter});
  final String message;
  final AddonCatalogFailure failure;
  final Duration? retryAfter;
  @override
  String toString() => message;
}

class AddonCatalog {
  const AddonCatalog({
    required this.type, required this.id, required this.name,
    required this.search, required this.skip, required this.searchRequired,
    this.skipRequired = false, this.skipOptions = const [],
  });
  final String type;
  final String id;
  final String name;
  final bool search;
  final bool skip;
  final bool searchRequired;
  final bool skipRequired;
  final List<int> skipOptions;
}

class AddonManifest {
  const AddonManifest(this.name, this.catalogs, {this.resources = const [], this.id});
  final String name;
  /// Stable public manifest identity when explicitly declared.
  final String? id;
  final List<AddonCatalog> catalogs;
  final List<AddonResource> resources;

  bool supports(String resource, String type, String id) => resources.any((r) =>
      r.name == resource && (r.types.isEmpty || r.types.contains(type)) &&
      (r.prefixes.isEmpty || r.prefixes.any(id.startsWith)));
}

class AddonResource {
  const AddonResource(this.name, this.types, this.prefixes);
  final String name;
  final List<String> types;
  final List<String> prefixes;
}

class AddonEpisode {
  const AddonEpisode(this.id, this.title, this.season, this.episode, {
    this.thumbnail, this.overview, this.airDate, this.runtimeMinutes,
    this.titleAnnounced = true,
  });
  final String id;
  final String title;
  final int season;
  final int episode;
  final Uri? thumbnail;
  final String? overview;
  final String? airDate;
  final int? runtimeMinutes;
  final bool titleAnnounced;
}

class AddonStream {
  const AddonStream(this.uri, this.label, {this.announcedSizeBytes});
  final Uri uri;
  final String label;

  /// Standard addon behaviorHints.videoSize, when explicitly provided.
  /// It is metadata only; never probe the media URL to discover its size.
  final int? announcedSizeBytes;

  bool _mentions(String expression) {
    final text = label.replaceAllMapped(
      RegExp(r'((?:2160|1080|720|480)[pi]|4k)(?=(?:hdr|dovi|dv|hevc|[xh][. ]?26[45]))',
          caseSensitive: false),
      (m) => '${m.group(1)} ',
    );
    return RegExp(expression, caseSensitive: false).hasMatch(text);
  }

  int get quality {
    if (_mentions(r'\b(?:2160\s*[pi]|4\s*k|u\s*hd|ultra\s*hd)\b|\b(?:3840|4096)\s*[x×]\s*2160\b')) return 2160;
    if (_mentions(r'\b(?:1080\s*[pi]|fhd|full\s*hd)\b|\b1920\s*[x×]\s*1080\b')) return 1080;
    if (_mentions(r'\b720\s*[pi]\b|\b1280\s*[x×]\s*720\b')) return 720;
    if (_mentions(r'\b(?:480\s*[pi]|sd)\b')) return 480;
    return 0;
  }

  /// Announced dynamic range only: a codec or a high resolution doesn't
  /// imply HDR, and a provider may omit these details entirely.
  String? get hdrLabel {
    if (_mentions(r'\b(?:dv|dovi|dolby\s*vision)\b')) return 'DV';
    if (_mentions(r'\bhdr10\+|\bhdr10plus\b')) return 'HDR10+';
    if (_mentions(r'\bhdr10\b')) return 'HDR10';
    if (_mentions(r'\bhdr\b')) return 'HDR';
    if (_mentions(r'\bhlg\b')) return 'HLG';
    return null;
  }

  String? get codecLabel {
    if (_mentions(r'\b(?:hevc|[xh][. ]?\s*265)\b')) return 'HEVC';
    if (_mentions(r'\b(?:avc|[xh][. ]?\s*264)\b')) return 'H.264';
    if (_mentions(r'\bav1\b')) return 'AV1';
    return null;
  }

  /// Keep the number/unit exactly as advertised rather than silently
  /// converting GB to GiB; the UI may localize the decimal separator.
  String? get announcedSizeLabel {
    final match = RegExp(r'\b(\d{1,6}(?:[.,]\d{1,3})?)\s*([tgm]i?b)\b',
        caseSensitive: false).firstMatch(label);
    return match == null ? null :
        '${match.group(1)} ${match.group(2)}';
  }

  String get qualityCategory => '$quality:${hdrLabel == null ? 'standard' : 'hdr'}';
}

class AddonTitle {
  const AddonTitle({
    required this.id, required this.type, required this.name,
    this.poster, this.description, this.releaseInfo,
    this.imdbId, this.tmdbId, this.episodes = const [],
  });
  final String id;
  final String type;
  final String name;
  final Uri? poster;
  final String? description;
  final String? releaseInfo;
  final String? imdbId;
  final int? tmdbId;
  final List<AddonEpisode> episodes;

  String? get identityImdb => imdbId ??
      (RegExp(r'^tt[0-9]+$').hasMatch(id) ? id : null);
  int? get identityTmdb => tmdbId ??
      (id.startsWith('tmdb:') ? int.tryParse(id.substring(5)) : null);

  /// Only merge verified IDs within the same media type. No title-only matches.
  bool matches({required String mediaType, String? imdb, int? tmdb}) {
    if (mediaType != type) return false;
    if (identityImdb != null && imdb != null) return identityImdb == imdb;
    return identityTmdb != null && tmdb != null && identityTmdb == tmdb;
  }
}

/// Library wins ties and unlabelled links; never guess a resolution from URL.
AddonStream? higherResolutionAddon(List<AddonStream> streams, int libraryResolution) {
  AddonStream? best;
  for (final stream in streams) {
    if (stream.quality > libraryResolution &&
        (best == null || stream.quality > best.quality)) best = stream;
  }
  return best;
}

class AddonPage {
  const AddonPage(this.titles, this.nextSkip);
  final List<AddonTitle> titles;
  final int? nextSkip;
}

class AddonCatalogClient {
  AddonCatalogClient({http.Client? client})
      : _client = client ?? createMareaHttpClient(), _ownsClient = client == null;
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

  static Duration _retryAfter(String? value) {
    final seconds = int.tryParse(value ?? '');
    if (seconds != null && seconds >= 0) return Duration(seconds: seconds);
    // Retry-After also permits an IMF-fixdate. Use a conservative fallback
    // for missing/invalid hints; never advance pagination during a rate limit.
    final match = RegExp(r'^\w{3}, (\d{2}) ([A-Za-z]{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) GMT$').firstMatch(value ?? '');
    final months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    if (match != null && months.contains(match.group(2))) {
      final date = DateTime.utc(int.parse(match.group(3)!), months.indexOf(match.group(2)!) + 1,
          int.parse(match.group(1)!), int.parse(match.group(4)!), int.parse(match.group(5)!), int.parse(match.group(6)!));
      final remaining = date.difference(DateTime.now().toUtc());
      return remaining.isNegative ? Duration.zero : remaining;
    }
    return const Duration(minutes: 5);
  }

  Future<Map<String, dynamic>> _get(Uri uri) async {
    try {
      final request = http.Request('GET', uri)..followRedirects = false;
      request.headers['Accept'] = 'application/json';
      final response = await _client.send(request).timeout(const Duration(seconds: 15));
      if (response.statusCode == 429) {
        throw AddonCatalogException('El addon ha alcanzado su límite de solicitudes. Inténtalo más tarde.',
            failure: AddonCatalogFailure.rateLimit, retryAfter: _retryAfter(response.headers['retry-after']));
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const AddonCatalogException('El addon no autoriza esta consulta. Revisa tu acceso.',
            failure: AddonCatalogFailure.authorization);
      }
      if (response.statusCode != 200) {
        throw AddonCatalogException('No se pudo consultar el addon.',
            failure: response.statusCode >= 500 ? AddonCatalogFailure.transient : AddonCatalogFailure.other);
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
    } on TimeoutException {
      throw const AddonCatalogException('El addon ha tardado demasiado en responder.', failure: AddonCatalogFailure.transient);
    } on http.ClientException {
      throw const AddonCatalogException('No se pudo conectar al addon.', failure: AddonCatalogFailure.transient);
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
        final legacyRequired = item['extraRequired'] is List
            ? (item['extraRequired'] as List).whereType<String>().toSet()
            : <String>{};
        final searchRequired = legacyRequired.contains('search') ||
            options.any((e) => e['name'] == 'search' && e['isRequired'] == true);
        final skipRequired = legacyRequired.contains('skip') ||
            options.any((e) => e['name'] == 'skip' && e['isRequired'] == true);
        final anyOtherRequired = legacyRequired.any((name) => name != 'search' && name != 'skip') ||
            options.any((e) => e['isRequired'] == true && e['name'] != 'search' && e['name'] != 'skip');
        if (anyOtherRequired || (skipRequired && !skip) || (searchRequired && !search)) continue;
        final declaredSkip = options.where((e) => e['name'] == 'skip').firstOrNull;
        final rawSkip = declaredSkip?['options'];
        final skipOptions = rawSkip is List
            ? rawSkip.map((value) => int.tryParse('$value')).whereType<int>().where((value) => value >= 0).toSet().toList()
            : <int>[];
        final usableSkip = skip && (rawSkip is! List || rawSkip.isEmpty || skipOptions.isNotEmpty);
        if (skipRequired && (!usableSkip || (skipOptions.isNotEmpty && !skipOptions.contains(0)))) continue;
        catalogs.add(AddonCatalog(type: type as String, id: id,
          name: _text(item['name']) ?? id, search: search, skip: usableSkip,
          searchRequired: searchRequired, skipRequired: skipRequired,
          skipOptions: List.unmodifiable(skipOptions)));
      }
    }
    List<String> strings(Object? value) => value is List
        ? value.whereType<String>().toList(growable: false) : const [];
    final types = strings(data['types']);
    final prefixes = strings(data['idPrefixes']);
    final declarations = <AddonResource>[
      if (resources is List)
        for (final resource in resources)
          if (resource is String)
            AddonResource(resource, types, prefixes)
          else if (resource is Map && resource['name'] is String)
            AddonResource(resource['name'] as String,
                resource['types'] == null ? types : strings(resource['types']),
                resource['idPrefixes'] == null ? prefixes : strings(resource['idPrefixes'])),
    ];
    final rawId = data['id'];
    final id = rawId is String && RegExp(r'^[A-Za-z0-9._-]{1,250}$').hasMatch(rawId)
        ? rawId : null;
    return AddonManifest(name, List.unmodifiable(catalogs),
        resources: List.unmodifiable(declarations), id: id);
  }

  Future<AddonPage> page(Uri uri, AddonCatalog catalog,
      {int skip = 0, String search = ''}) async {
    if (skip < 0 || (skip != 0 && (!catalog.skip ||
        (catalog.skipOptions.isNotEmpty && !catalog.skipOptions.contains(skip))))) {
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
      if (skip != 0 || catalog.skipRequired) 'skip=$skip',
    ].join('&');
    final base = uri.pathSegments.take(uri.pathSegments.length - 1).toList();
    // Only the standardized manifest-declared catalog resource is requested,
    // from the same origin. Only the declared skip parameter advances pages.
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
    for (final item in metas) {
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
        imdbId: _text(item['imdb_id'] ?? item['imdbId']),
        tmdbId: int.tryParse('${item['tmdb_id'] ?? item['tmdbId'] ?? ''}'),
        episodes: _episodes(item['videos']),
      ));
    }
    final candidate = skip + metas.length;
    return AddonPage(List.unmodifiable(results.values),
      catalog.skip && metas.isNotEmpty &&
          (catalog.skipOptions.isEmpty || catalog.skipOptions.contains(candidate))
          ? candidate : null);
  }


  List<AddonEpisode> _episodes(Object? value) {
    if (value is! List) return const [];
    final episodes = <String, AddonEpisode>{};
    for (final entry in value.take(5000)) {
      if (entry is! Map) continue;
      final id = _text(entry['id'], limit: 300);
      final season = int.tryParse('${entry['season']}');
      final episode = int.tryParse('${entry['episode']}');
      if (id == null || season == null || season < 0 ||
          episode == null || episode < 1) continue;
      final title = _text(entry['title']) ?? _text(entry['name']);
      final rawThumbnail = entry['thumbnail'];
      final parsedThumbnail = rawThumbnail is String && rawThumbnail.length <= 2048
          ? Uri.tryParse(rawThumbnail) : null;
      final thumbnail = parsedThumbnail != null && parsedThumbnail.scheme == 'https' &&
          parsedThumbnail.host.isNotEmpty && parsedThumbnail.userInfo.isEmpty &&
          !parsedThumbnail.hasFragment ? parsedThumbnail : null;
      final released = _text(entry['released'] ?? entry['airDate'] ?? entry['air_date']);
      final date = released == null ? null : RegExp(r'^\d{4}-\d{2}-\d{2}').firstMatch(released)?.group(0);
      final parsedDate = date == null ? null : DateTime.tryParse(date);
      final airDate = date != null && parsedDate != null &&
          parsedDate.toIso8601String().startsWith(date) ? date : null;
      final rawRuntime = entry['runtimeMinutes'] ?? entry['runtime'];
      final runtime = rawRuntime is int ? rawRuntime :
          (rawRuntime is String
              ? int.tryParse(RegExp(r'^(\d{1,4})\s*(?:min)?$', caseSensitive: false)
                  .firstMatch(rawRuntime.trim())?.group(1) ?? '') : null);
      episodes.putIfAbsent(id, () => AddonEpisode(id,
          title ?? 'Episodio $episode', season, episode,
          titleAnnounced: title != null, thumbnail: thumbnail,
          overview: _text(entry['overview'], limit: 4000) ??
              _text(entry['description'], limit: 4000),
          airDate: airDate,
          runtimeMinutes: runtime != null && runtime > 0 && runtime <= 1440 ? runtime : null));
    }
    return episodes.values.toList()
      ..sort((a,b) => a.season != b.season
          ? a.season.compareTo(b.season) : a.episode.compareTo(b.episode));
  }

  Uri _resourceUri(Uri uri, String resource, String type, String id) {
    if (id.isEmpty || id == '.' || id == '..' || id.length > 300 ||
        id.contains('/') || id.contains('\\')) {
      throw const AddonCatalogException('Identificador de contenido no válido.');
    }
    final base = uri.pathSegments.take(uri.pathSegments.length - 1);
    final path = [...base.map(Uri.encodeComponent), resource,
      Uri.encodeComponent(type), '${Uri.encodeComponent(id)}.json'].join('/');
    return Uri.parse('${uri.origin}/$path${uri.hasQuery ? '?'+uri.query : ''}');
  }

  Future<List<AddonEpisode>> episodes(Uri uri, AddonManifest manifest,
      AddonTitle title) async {
    if (title.episodes.isNotEmpty) return title.episodes;
    if (!manifest.supports('meta', title.type, title.id)) return const [];
    final data = await _get(_resourceUri(uri, 'meta', title.type, title.id));
    final meta = data['meta'];
    if (meta is! Map || meta['id'] != title.id || meta['type'] != title.type) {
      throw const AddonCatalogException('El addon devolvió una ficha no compatible.');
    }
    return _episodes(meta['videos']);
  }

  /// Resolve only the selected item, through a declared resource. Accept
  /// direct HTTPS media, not torrent, NZB, external apps or proxy credentials.
  Future<List<AddonStream>> streams(Uri uri, AddonManifest manifest,
      String type, String videoId) async {
    if (!manifest.supports('stream', type, videoId)) {
      throw const AddonCatalogException('Este addon no anuncia reproducción para este contenido.');
    }
    final data = await _get(_resourceUri(uri, 'stream', type, videoId));
    final values = data['streams'];
    if (values is! List) return const [];
    final streams = <Uri, AddonStream>{};
    for (final entry in values.take(100)) {
      if (entry is! Map) continue;
      final url = Uri.tryParse(_text(entry['url'], limit: 8192) ?? '');
      if (url == null || url.scheme != 'https' || url.host.isEmpty ||
          url.userInfo.isNotEmpty || url.hasFragment) continue;
      final hints = entry['behaviorHints'];
      if (hints is Map && hints['proxyHeaders'] != null) continue;
      final label = [_text(entry['name']), _text(entry['title'] ?? entry['description'], limit: 500)]
          .whereType<String>().join(' · ');
      final rawSize = hints is Map ? hints['videoSize'] : null;
      final size = rawSize is int && rawSize > 0 && rawSize <= (1 << 50)
          ? rawSize : null;
      streams.putIfAbsent(url, () => AddonStream(url,
          label.isEmpty ? 'Enlace directo' : label, announcedSizeBytes: size));
    }
    return streams.values.toList()..sort((a,b) => b.quality.compareTo(a.quality));
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}

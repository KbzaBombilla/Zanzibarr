import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../settings/http_user_agent.dart';
import '../network/trusted_http_client.dart';

import '../storage/off_thread.dart';

/// TMDB + OMDb metadata ayarları.
///
/// API anahtarları yalnızca OS secure storage'da (Keychain/Keystore) tutulur;
/// hiçbir sır kaynak koda, düz metin dosyaya veya loga yazılmaz
/// (AGENTS.md §4.1).
class MetadataSettings {
  const MetadataSettings({
    this.tmdbApiKey = '',
    this.omdbApiKey = '',
    this.enabled = true,
  });

  /// TMDB v3 API anahtarı ya da v4 "read access token" (Bearer).
  final String tmdbApiKey;

  /// OMDb anahtarı (opsiyonel): IMDb puanı/kadrosu için.
  final String omdbApiKey;

  /// Kullanıcı metadata'yı tamamen kapatabilir.
  final bool enabled;

  bool get hasTmdb => tmdbApiKey.trim().isNotEmpty;

  bool get hasOmdb => omdbApiKey.trim().isNotEmpty;

  /// Sorgu yalnızca açık ve TMDB anahtarı varken yapılır; aksi hâlde hiç ağ
  /// trafiği oluşmaz (anahtar girilmeden arama ekranı sessiz kalır).
  bool get isActive => enabled && hasTmdb;
}

/// [MetadataSettings] için OS secure storage üzerinde kalıcı depo.
class MetadataSettingsStore {
  MetadataSettingsStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _kEnabled = 'metadata.enabled';
  static const _kTmdbApiKey = 'metadata.tmdbApiKey';
  static const _kOmdbApiKey = 'metadata.omdbApiKey';

  Future<MetadataSettings> load() async {
    final defaults = const MetadataSettings();
    return MetadataSettings(
      enabled: (await _storage.read(key: _kEnabled)) != 'false',
      tmdbApiKey: await _storage.read(key: _kTmdbApiKey) ?? defaults.tmdbApiKey,
      omdbApiKey: await _storage.read(key: _kOmdbApiKey) ?? defaults.omdbApiKey,
    );
  }

  Future<void> save(MetadataSettings settings) async {
    await _storage.write(
      key: _kEnabled,
      value: settings.enabled ? 'true' : 'false',
    );
    // Blank optional keys mean absence. Some TV secure-storage providers
    // cannot persist an empty encrypted value.
    final tmdb = settings.tmdbApiKey.trim();
    final omdb = settings.omdbApiKey.trim();
    if (tmdb.isEmpty) {
      if ((await _storage.read(key: _kTmdbApiKey))?.isNotEmpty == true) {
        await _storage.delete(key: _kTmdbApiKey);
      }
    } else {
      await _storage.write(key: _kTmdbApiKey, value: tmdb);
    }
    if (omdb.isEmpty) {
      if ((await _storage.read(key: _kOmdbApiKey))?.isNotEmpty == true) {
        await _storage.delete(key: _kOmdbApiKey);
      }
    } else {
      await _storage.write(key: _kOmdbApiKey, value: omdb);
    }
  }

  Future<void> clear() async {
    for (final key in [_kEnabled, _kTmdbApiKey, _kOmdbApiKey]) {
      await _storage.delete(key: key);
    }
  }
}

/// Bir film/dizi için TMDB + OMDb'dan derlenen metadata.
class MediaMetadata {
  const MediaMetadata({
    this.tmdbId,
    this.collectionId,
    this.collectionName,
    this.releaseDate,
    this.imdbId,
    this.title,
    this.overview,
    this.posterPath,
    this.backdropPath,
    this.year,
    this.tmdbRating,
    this.tmdbVotes,
    this.imdbRating,
    this.imdbVotes,
    this.metascore,
    this.genres = const [],
    this.runtimeMinutes,
    this.director,
    this.cast = const [],
    this.mediaType = 'movie',
  });

  final String? tmdbId;
  final int? collectionId;
  final String? collectionName;
  final String? releaseDate;
  final String? imdbId;

  /// TMDB'nin seçili dildeki adı.
  final String? title;
  final String? overview;

  /// TMDB göreli yolu (/abc.jpg) ya da OMDb'nin tam poster adresi.
  final String? posterPath;
  final int? year;
  final double? tmdbRating;
  final int? tmdbVotes;
  final double? imdbRating;
  final int? imdbVotes;
  final int? metascore;
  final List<String> genres;
  final int? runtimeMinutes;
  final String? director;
  final List<String> cast;

  /// "movie" | "tv".
  final String mediaType;

  /// Official TMDB backdrop (16:9) used by "Continue watching" and detail
  /// screens when no captured frame exists. Null for OMDb-only data and for
  /// cache entries written by earlier builds.
  final String? backdropPath;

  String? backdropUrl({int width = 780}) {
    final path = backdropPath;
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('https://')) return path;
    return 'https://image.tmdb.org/t/p/w$width$path';
  }

  /// Poster adresi; TMDB yolu seçilen genişlikte mutlak adrese çevrilir.
  String? posterUrl({int width = 92}) {
    final path = posterPath;
    if (path == null || path.isEmpty || path == 'N/A') return null;
    // OMDb afişleri hâlâ http:// dönebiliyor; Android/iOS cleartext'i bloklar.
    if (path.startsWith('http://')) return 'https://${path.substring(7)}';
    if (path.startsWith('https://')) return path;
    return 'https://image.tmdb.org/t/p/w$width$path';
  }

  MediaMetadata copyWith({
    String? imdbId,
    String? title,
    String? overview,
    String? posterPath,
    int? year,
    double? tmdbRating,
    double? imdbRating,
    int? imdbVotes,
    int? metascore,
    List<String>? genres,
    int? runtimeMinutes,
    String? director,
    List<String>? cast,
  }) {
    return MediaMetadata(
      tmdbId: tmdbId,
      collectionId: collectionId,
      collectionName: collectionName,
      releaseDate: releaseDate,
      imdbId: imdbId ?? this.imdbId,
      title: title ?? this.title,
      overview: overview ?? this.overview,
      posterPath: posterPath ?? this.posterPath,
      backdropPath: backdropPath,
      year: year ?? this.year,
      tmdbRating: tmdbRating ?? this.tmdbRating,
      tmdbVotes: tmdbVotes,
      imdbRating: imdbRating ?? this.imdbRating,
      imdbVotes: imdbVotes ?? this.imdbVotes,
      metascore: metascore ?? this.metascore,
      genres: genres ?? this.genres,
      runtimeMinutes: runtimeMinutes ?? this.runtimeMinutes,
      director: director ?? this.director,
      cast: cast ?? this.cast,
      mediaType: mediaType,
    );
  }

  /// TMDB detay yanıtını (append_to_response=external_ids) çözer.
  factory MediaMetadata.fromTmdb(
    Map<String, dynamic> json, {
    required String mediaType,
    String language = 'en-US',
  }) {
    final external = json['external_ids'];
    final collection = json['belongs_to_collection'];
    final genresJson = json['genres'];
    final genres = <String>[
      if (genresJson is List)
        for (final genre in genresJson)
          if (genre is Map && genre['name'] is String) genre['name'] as String,
    ];
    final episodeRuntimes = json['episode_run_time'];
    final runtime =
        _toInt(json['runtime']) ??
        (episodeRuntimes is List && episodeRuntimes.isNotEmpty
            ? _toInt(episodeRuntimes.first)
            : null);
    final rating = _toDouble(json['vote_average']);
    return MediaMetadata(
      tmdbId: json['id']?.toString(),
      collectionId: collection is Map ? _toInt(collection['id']) : null,
      collectionName: collection is Map ? _nonEmpty(collection['name']) : null,
      releaseDate: _nonEmpty(json['release_date'] ?? json['first_air_date']),
      imdbId: external is Map && external['imdb_id'] is String
          ? external['imdb_id'] as String
          : null,
      title:
          _nonEmpty(json['title']) ??
          _nonEmpty(json['name']) ??
          _nonEmpty(json['original_title']) ??
          _nonEmpty(json['original_name']),
      overview: _nonEmpty(json['overview']),
      posterPath: _preferredPoster(json, language),
      backdropPath: _nonEmpty(json['backdrop_path']),
      year: _yearOf(json['release_date'] ?? json['first_air_date']),
      // Oy yoksa TMDB 0 döner; puan olarak gösterilmez.
      tmdbRating: rating == null || rating <= 0 ? null : rating,
      tmdbVotes: _toInt(json['vote_count']),
      genres: genres,
      runtimeMinutes: runtime == null || runtime <= 0 ? null : runtime,
      mediaType: mediaType,
    );
  }

  Map<String, Object?> toJson() => {
    'tmdbId': tmdbId,
    'collectionId': collectionId,
    'collectionName': collectionName,
    'releaseDate': releaseDate,
    'imdbId': imdbId,
    'title': title,
    'overview': overview,
    'posterPath': posterPath,
    'backdropPath': backdropPath,
    'year': year,
    'tmdbRating': tmdbRating,
    'tmdbVotes': tmdbVotes,
    'imdbRating': imdbRating,
    'imdbVotes': imdbVotes,
    'metascore': metascore,
    'genres': genres,
    'runtimeMinutes': runtimeMinutes,
    'director': director,
    'cast': cast,
    'mediaType': mediaType,
  };

  static MediaMetadata? fromJson(Object? value) {
    if (value is! Map) return null;
    final map = Map<String, dynamic>.from(value);
    final genres = map['genres'];
    final cast = map['cast'];
    return MediaMetadata(
      tmdbId: map['tmdbId']?.toString(),
      collectionId: _toInt(map['collectionId']),
      collectionName: _nonEmpty(map['collectionName']),
      releaseDate: _nonEmpty(map['releaseDate']),
      imdbId: map['imdbId']?.toString(),
      title: _nonEmpty(map['title']),
      overview: _nonEmpty(map['overview']),
      posterPath: _nonEmpty(map['posterPath']),
      backdropPath: _nonEmpty(map['backdropPath']),
      year: _toInt(map['year']),
      tmdbRating: _toDouble(map['tmdbRating']),
      tmdbVotes: _toInt(map['tmdbVotes']),
      imdbRating: _toDouble(map['imdbRating']),
      imdbVotes: _toInt(map['imdbVotes']),
      metascore: _toInt(map['metascore']),
      genres: genres is List
          ? [
              for (final genre in genres)
                if (genre is String) genre,
            ]
          : const [],
      runtimeMinutes: _toInt(map['runtimeMinutes']),
      director: _nonEmpty(map['director']),
      cast: cast is List
          ? [
              for (final name in cast)
                if (name is String) name,
            ]
          : const [],
      mediaType: _nonEmpty(map['mediaType']) ?? 'movie',
    );
  }
}

/// Sahne adından (release name) TMDB sorgusuna giden metadata katmanı.
///
/// Akış: release adı → (başlık, yıl) → TMDB arama → en iyi eşleşmenin detayı
/// (imdb_id dahil) → varsa OMDb ile IMDb puanı/kadro birleştirmesi. Sonuçlar
/// bellek + disk önbelleğinde tutulur; aynı film için tekrar sorgu atılmaz.
class MetadataService {
  MetadataService({
    MetadataSettingsStore? store,
    http.Client? client,
    this.cacheDir,
    this.persistCache = true,
  }) : _store = store ?? MetadataSettingsStore(),
       _client = client ?? createMareaHttpClient(),
       _ownsClient = client == null;

  /// Process-wide instance for widgets that only read metadata (history
  /// cards, library). Sharing it avoids loading the disk cache once per
  /// widget and, more importantly, several instances overwriting each
  /// other's cache file. Never dispose it.
  static final MetadataService shared = MetadataService();

  final MetadataSettingsStore _store;
  final http.Client _client;
  final bool _ownsClient;

  /// Testlerde geçici dizin vermek için; null ise uygulama destek dizini.
  final Directory? cacheDir;

  /// false ise diske hiç yazılmaz (testler).
  final bool persistCache;

  /// Aynı anda en fazla üç istek: TMDB sınırına takılmadan kart akışı
  /// ilerler, sonuçlar geldikçe yerleşir.
  final _Semaphore _semaphore = _Semaphore(3);

  final Map<String, _CacheEntry> _memory = {};
  final Map<String, Future<MediaMetadata?>> _inflight = {};
  // Large enough for a 30 000-title library (movies + series + by-id keys).
  static const _maxEntries = 60000;

  MetadataSettings _settings = const MetadataSettings();
  Future<void>? _ready;
  Timer? _persistTimer;
  bool _disposed = false;

  bool get isActive => _settings.isActive;

  /// Ayarları ve disk önbelleğini bir kez yükler.
  Future<void> ensureReady() => _ready ??= _init();

  Future<void> _init() async {
    await reloadSettings();
    await _loadCache();
  }

  /// Ayarlar ekranından dönüldüğünde çağrılır: anahtar yeni girilmiş olabilir.
  Future<void> reloadSettings() async {
    final previous = _settings;
    try {
      _settings = await _store.load();
    } catch (_) {
      // Secure storage erişilemezse metadata kapalı kalır (sessiz düşüş).
      _settings = const MetadataSettings();
    }
    // Anahtar değiştiyse eski sonuçlar o anahtarla üretildi: özellikle
    // "bulunamadı" kayıtları yeni anahtarla yeniden denenmeli.
    if (previous.tmdbApiKey != _settings.tmdbApiKey ||
        previous.omdbApiKey != _settings.omdbApiKey) {
      _memory.clear();
    }
  }

  /// Bir arama sonucu için metadata döner; eşleşme yoksa null.
  Future<MediaMetadata?> lookup({
    required String releaseTitle,
    int? year,
    String mediaType = 'movie',
    String language = 'en-US',
  }) async {
    await ensureReady();
    if (!_settings.isActive) return null;
    if (language.toLowerCase() == 'es') language = 'es-ES';
    final parsed = parseRelease(releaseTitle, year: year);
    if (parsed.title.isEmpty) return null;
    final type = _mediaTypeFor(mediaType, releaseTitle);
    final key = _cacheKey(
      releaseTitle: releaseTitle,
      mediaType: mediaType,
      year: parsed.year,
      language: language,
    );
    final cached = _memory[key];
    if (cached != null && !cached.isStale) return cached.data;
    final pending = _inflight[key];
    if (pending != null) return pending;
    final future = () async {
      try {
        final data = await _semaphore.run(
          () => _fetch(parsed.title, parsed.year, type, language),
        );
        _remember(key, data);
        return data;
      } catch (error) {
        _logMetadataFailure(error);
        // Ağ/kota hatası önbelleğe yazılmaz: geçici bir 429/401 kartı bir gün
        // boyunca boş bırakmasın (anahtar düzeltilince hemen yeniden denenir).
        return null;
      }
    }();
    _inflight[key] = future;
    try {
      return await future;
    } finally {
      _inflight.remove(key);
    }
  }

  /// TMDB kimliği zaten bilinen kayıt (ör. Reborn adlarındaki
  /// `[tmdbid=…]`): arama yapılmaz, doğrudan ayrıntı uç noktası sorulur.
  /// Önbellek ve eşzamanlılık sınırı [lookup] ile ortaktır.
  Future<MediaMetadata?> lookupById({
    required int tmdbId,
    String mediaType = 'movie',
    String language = 'en-US',
    bool requirePoster = false,
  }) async {
    await ensureReady();
    if (!_settings.isActive) return null;
    if (language.toLowerCase() == 'es') language = 'es-ES';
    final type = mediaType == 'tv' ? 'tv' : 'movie';
    final key = 'id|$type|$tmdbId|$language';
    final cached = _memory[key];
    if (cached != null && !cached.isStale &&
        (!requirePoster || (cached.data?.posterUrl() != null &&
            cached.data?.tmdbId == '$tmdbId' &&
            cached.data?.mediaType == type))) {
      return cached.data;
    }
    final pending = _inflight[key];
    if (pending != null) return pending;
    final future = () async {
      try {
        final details = await _semaphore.run(
          () => _getJson(
            _tmdbUri('$type/$tmdbId', {
              'language': language,
              'append_to_response': 'external_ids,images',
              'include_image_language': '${language.split('-').first},null,en',
            }),
          ),
        );
        final data = details == null
            ? null
            : MediaMetadata.fromTmdb(
                details,
                mediaType: type,
                language: language,
              );
        _remember(key, data);
        return data;
      } catch (error) {
        _logMetadataFailure(error);
        // [lookup] ile aynı: geçici hatalar önbelleğe yazılmaz.
        return null;
      }
    }();
    _inflight[key] = future;
    try {
      return await future;
    } finally {
      _inflight.remove(key);
    }
  }


  /// Exact IMDb-to-TMDB lookup for an external catalog item. No title guesses.
  Future<MediaMetadata?> lookupByImdbId({
    required String imdbId,
    String mediaType = 'movie',
    String language = 'en-US',
  }) async {
    if (!RegExp(r'^tt[0-9]+$').hasMatch(imdbId)) return null;
    await ensureReady();
    if (!_settings.isActive) return null;
    if (language.toLowerCase() == 'es') language = 'es-ES';
    final type = mediaType == 'tv' ? 'tv' : 'movie';
    final key = 'imdb|$type|$imdbId|$language';
    final cached = _memory[key];
    if (cached != null && !cached.isStale) return cached.data;
    final pending = _inflight[key];
    if (pending != null) return pending;
    final future = () async {
      try {
        final response = await _semaphore.run(() => _getJson(
          _tmdbUri('find/$imdbId', {
            'external_source': 'imdb_id', 'language': language,
          }),
        ));
        final results = response?[type == 'movie' ? 'movie_results' : 'tv_results'];
        if (results is! List || results.length != 1 || results.first is! Map) {
          if (response != null) _remember(key, null);
          return null;
        }
        final id = (results.first as Map)['id'];
        if (id is! int || id <= 0) return null;
        final data = await lookupById(tmdbId: id, mediaType: type, language: language);
        if (data == null || (data.imdbId != null && data.imdbId != imdbId)) return null;
        _remember(key, data);
        return data;
      } catch (error) {
        _logMetadataFailure(error);
        return null;
      }
    }();
    _inflight[key] = future;
    try {
      return await future;
    } finally {
      _inflight.remove(key);
    }
  }

  // Saga summaries are stored separately from full by-ID details: a
  // collection's lightweight record must not replace a complete film record.
  static bool isSagaMovie(MediaMetadata? data, int id) =>
      data != null &&
      data.mediaType == 'movie' &&
      data.tmdbId == '$id' &&
      (data.title?.trim().isNotEmpty ?? false);

  /// Existing exact-ID metadata, with no I/O or network. Call ensureReady
  /// once before bulk projection and use ordinary lookups only for visible
  /// titles. No title-only matching is introduced for external catalogs.
  MediaMetadata? cachedExactTitle({
    int? tmdbId,
    String? imdbId,
    String mediaType = 'movie',
    String language = 'en-US',
  }) {
    if (!_settings.isActive) return null;
    if (language.toLowerCase() == 'es') language = 'es-ES';
    final type = mediaType == 'tv' ? 'tv' : 'movie';
    final String key;
    if (tmdbId != null && tmdbId > 0) {
      key = 'id|$type|$tmdbId|$language';
    } else if (imdbId != null && RegExp(r'^tt[0-9]+$').hasMatch(imdbId)) {
      key = 'imdb|$type|$imdbId|$language';
    } else {
      return null;
    }
    final entry = _memory[key];
    final data = entry == null || entry.isStale ? null : entry.data;
    if (data == null || (imdbId != null && data.imdbId != null &&
        data.imdbId != imdbId)) return null;
    return data;
  }

  /// Read already cached exact-ID details without requesting the network.
  /// Call ensureReady first; locale and movie identity are part of the key.
  MediaMetadata? cachedSagaMovie(int id, {required String language}) {
    if (!_settings.enabled || id <= 0) return null;
    final details = _memory['id|movie|$id|$language'];
    final summary = _memory['saga|movie|$id|$language'];
    MediaMetadata? valid(_CacheEntry? entry) =>
        entry != null && !entry.isStale && isSagaMovie(entry.data, id)
            ? entry.data
            : null;
    final full = valid(details);
    final brief = valid(summary);
    if (full?.posterUrl() != null) return full;
    return brief ?? full;
  }

  /// Persist successful collection summaries in the existing local metadata
  /// cache, with the same expiry and size cap. Never cache a failed response.
  void rememberSagaMovie(MediaMetadata data, {required String language}) {
    final id = int.tryParse(data.tmdbId ?? '');
    if (!_settings.isActive || id == null || id <= 0 ||
        !isSagaMovie(data, id) || data.posterUrl() == null) {
      return;
    }
    _remember('saga|movie|$id|$language', data);
  }

  // Public, non-personal movie/series posters for the sign-in screen.
  // Never read a user's library, favorites, watch history or NZB paths here.
  static const welcomeFallbackPaths = <String>[
    '/gEU2QniE6E77NI6lCU6MxlNBvIx.jpg', // Interstellar
    '/kyeqWdyUXW608qlYkRqosgbbJyK.jpg', // Avatar
    '/hr0L2aueqlP2BYUblTTjmtn0hw4.jpg', // The Dark Knight Rises
    '/cWYK5KEe6MqHvbfp5cvCXAmkGLx.jpg', // Tangled
    '/4ssDuvEDkSArWEdyBl2X5EHvYKU.jpg', // Avengers: Age of Ultron
    '/z7uo9zmQdQwU5ZJHFpv2Upl30i1.jpg', // Harry Potter
    '/tvSlBzAdRE29bZe5yYWrJ2ds137.jpg', // Star Wars
    '/1yeVJox3rjo2jBKrrihIMj7uoS9.jpg', // Breaking Bad
    '/vNJ95BMCzIBJZhW0IEoxzOoW53P.jpg', // Stranger Things
    '/igwIPNClQpGVzb61QlGqcpT5zUy.jpg', // The Last of Us
  ];

  Future<List<String>> welcomePosterUrls() async {
    // Loading only settings avoids visiting the private metadata cache at login.
    await reloadSettings();
    if (!_settings.enabled) return const [];
    final paths = <String>{...welcomeFallbackPaths};
    if (_settings.isActive) {
      // Separate public lists ensure both films and series are represented.
      Future<List<String>> trending(String type) async {
        try {
          final data = await _semaphore.run(() => _getJson(
            _tmdbUri('trending/$type/week', {'language':'es-ES'}),
          ));
          final results = data?['results'];
          if (results is! List) return const [];
          return [
            for (final item in results)
              if (item is Map && item['adult'] != true &&
                  item['poster_path'] is String &&
                  RegExp(r'^/[a-zA-Z0-9_-]+\.jpg$').hasMatch(item['poster_path'] as String))
                item['poster_path'] as String,
          ].take(20).toList();
        } catch (_) { return const []; }
      }
      final lists = await Future.wait([trending('movie'),trending('tv')]);
      for (final list in lists) { paths.addAll(list); }
    }
    return [for (final path in paths) 'https://image.tmdb.org/t/p/w342$path'];
  }

  // ---- Release adı ayrıştırma ------------------------------------------

  /// Sahne etiketleri: başlık buralarda biter.
  static const _techTokens = <String>{
    '2160p',
    '1080p',
    '720p',
    '480p',
    '576p',
    '4k',
    'uhd',
    'hdr',
    'hdr10',
    'hdr10plus',
    'dv',
    'dolby',
    'vision',
    'sdr',
    'web',
    'webrip',
    'webdl',
    'web-dl',
    'web-rip',
    'bluray',
    'bdrip',
    'brrip',
    'dvdrip',
    'dvd',
    'hdtv',
    'hdrip',
    'remux',
    'x264',
    'x265',
    'h264',
    'h265',
    'hevc',
    'avc',
    'xvid',
    'divx',
    'aac',
    'ac3',
    'eac3',
    'dts',
    'truehd',
    'atmos',
    'flac',
    'mp3',
    'ddp5',
    'dd5',
    '10bit',
    '8bit',
    'repack',
    'proper',
    'extended',
    'unrated',
    'remastered',
    'multi',
    'subbed',
    'dubbed',
    'internal',
    'limited',
    'complete',
    'season',
  };

  static final _yearPattern = RegExp(r'^(19|20)\d{2}$');
  static final _episodeToken = RegExp(r'^s\d{1,2}(e\d{1,3})?$');
  static final _groupPattern = RegExp(r'[-_]([A-Za-z0-9]{2,20})$');
  static final _extensionPattern = RegExp(
    r'\.(nzb|mkv|mp4|avi|rar|zip|7z)$',
    caseSensitive: false,
  );

  /// "Bir.Film.2024.2160p.WEB-DL.DV-GRP" → ("Bir Film", 2024).
  ///
  /// [year] verilirse ayrıştırılan yıl yerine o kullanılır (Rust tarafı
  /// sonucun yılını zaten biliyorsa).
  static ({String title, int? year}) parseRelease(String release, {int? year}) {
    var text = release.trim();
    if (text.isEmpty) return (title: '', year: year);
    text = text.replaceAll(_extensionPattern, '');
    text = text.replaceAll(RegExp(r'[\[\](){}]'), ' ');
    // Sondaki sahne grubu etiketi ("-GRP") başlığa karışmasın.
    final group = _groupPattern.firstMatch(text);
    // `start > 0` şartı: başlık tamamen grup etiketinden ibaretse (ör.
    // "-GRP") boş başlık üretip sorguyu boşa çıkarmayalım.
    if (group != null && group.start > 0 && !_looksLikeYear(group.group(1)!)) {
      text = text.substring(0, group.start);
    }
    final tokens = text
        .split(RegExp(r'[._\s]+'))
        .where((token) => token.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return (title: '', year: year);

    // Yıl: sondan geriye ilk yıl adayı. "1917.2019.1080p" gibi adlarda
    // başlıktaki sayı değil, gerçek yıl seçilir.
    var cut = -1;
    int? parsedYear;
    for (var index = tokens.length - 1; index >= 0; index--) {
      if (_looksLikeYear(tokens[index])) {
        cut = index;
        parsedYear = int.tryParse(tokens[index]);
        break;
      }
    }
    if (cut < 0) {
      cut = tokens.indexWhere(_isStopToken);
      if (cut < 0) cut = tokens.length;
    }
    final titleTokens = tokens.sublist(0, cut);
    final title = (titleTokens.isEmpty ? tokens : titleTokens).join(' ');
    return (title: title, year: year ?? parsedYear);
  }

  static bool _looksLikeYear(String token) {
    if (!_yearPattern.hasMatch(token)) return false;
    final value = int.tryParse(token);
    if (value == null) return false;
    final limit = DateTime.now().year + 2;
    return value >= 1900 && value <= limit;
  }

  static bool _isStopToken(String token) {
    final lower = token.toLowerCase();
    return _techTokens.contains(lower) || _episodeToken.hasMatch(lower);
  }

  // ---- TMDB / OMDb sorguları -------------------------------------------

  Future<MediaMetadata?> _fetch(
    String title,
    int? year,
    String type,
    String language,
  ) async {
    Future<Map<String, dynamic>?> search(String query, String locale) async {
      final response = await _getJson(
        _tmdbUri('search/$type', {
          'query': query,
          'language': locale,
          'include_adult': 'false',
          if (year != null)
            (type == 'tv' ? 'first_air_date_year' : 'year'): '$year',
        }),
      );
      final results = response?['results'];
      if (results is! List || results.isEmpty) return null;
      return _bestMatch(results, title, year, isTv: type == 'tv');
    }

    // Verified catalog alias: some recent releases are indexed only under
    // their original English title. Match the complete title AND year.
    Map<String, dynamic>? best;
    if (type == 'movie' && year == 2026 &&
        _normalize(title) == 'el unico carterista vivo de nueva york') {
      best = {'id': 1458099};
    } else {
      best = await search(title, language);
    }
    if (best == null && type == 'tv') {
      // Some TV titles are indexed using punctuated initials, e.g.
      // SWAT / S.W.A.T. Keep this fallback bounded to avoid excessive calls.
      final dotted = title.replaceAllMapped(
        RegExp(r'\b[A-Z]{3,5}\b'),
        (match) => '${match.group(0)!.split('').join('.')}.',
      );
      if (dotted != title) best = await search(dotted, language);
      if (best == null && !language.toLowerCase().startsWith('en')) {
        best = await search(title, 'en-US');
      }
    }
    if (best == null) return null;
    final id = best['id'];
    if (id == null) return null;

    final details = await _getJson(
      _tmdbUri('$type/$id', {
        'language': language,
        'append_to_response': 'external_ids,images',
        'include_image_language': '${language.split('-').first},null,en',
      }),
    );
    // An ID-only alias is not metadata: retry if the details are unavailable.
    if (details == null && best.length == 1) return null;
    var metadata = MediaMetadata.fromTmdb(
      details ?? best,
      mediaType: type,
      language: language,
    );
    if (!_settings.hasOmdb || metadata.imdbId == null) return metadata;

    // OMDb kotası/anahtarı TMDB sonucunu düşürmesin: hata TMDB verisiyle döner.
    final Map<String, dynamic>? omdb;
    try {
      omdb = await _getJson(
        Uri.https('www.omdbapi.com', '/', {
          'apikey': _settings.omdbApiKey.trim(),
          'i': metadata.imdbId!,
          'plot': 'short',
        }),
        isTmdb: false,
      );
    } on Exception {
      return metadata;
    }
    if (omdb == null || omdb['Response'] == 'False') return metadata;
    metadata = _mergeOmdb(metadata, omdb);
    return metadata;
  }

  /// Arama sonuçlarından başlık + yıl uyumuna göre en iyi adayı seçer.
  static Map<String, dynamic>? _bestMatch(
    List<dynamic> results,
    String title,
    int? year, {
    required bool isTv,
  }) {
    final wanted = _normalize(title);
    Map<String, dynamic>? best;
    var bestScore = -1.0;
    for (final entry in results) {
      if (entry is! Map) continue;
      final candidate = Map<String, dynamic>.from(entry);
      // TMDB may return a translated title with a subtitle and the original
      // name separately. Score both instead of discarding the original.
      final names = <String>{
        for (final field in ['title', 'name', 'original_title', 'original_name'])
          if (_nonEmpty(candidate[field]) case final String name)
            _normalize(name),
      };
      var titleScore = 0.0;
      for (final name in names) {
        if (name.isEmpty) continue;
        var score = 0.0;
        if (name == wanted) {
          score = 10;
        } else if (isTv) {
          // A shorter parent show (SWAT) is not the requested spin-off.
          // Accept a longer title with an exact title prefix (a subtitle).
          if (name.startsWith('$wanted ')) score = 6;
        } else if (name.startsWith(wanted) || wanted.startsWith(name)) {
          score = 6;
        } else if (name.contains(wanted) || wanted.contains(name)) {
          score = 3;
        }
        if (score > titleScore) titleScore = score;
      }
      if (titleScore == 0) continue;
      var score = titleScore;
      final candidateYear = _yearOf(
        candidate['release_date'] ?? candidate['first_air_date'],
      );
      if (year != null && candidateYear != null) {
        final diff = (candidateYear - year).abs();
        if (diff == 0) {
          score += 5;
        } else if (diff <= 1) {
          score += 3;
        } else {
          score -= 4;
        }
      }
      final popularity = _toDouble(candidate['popularity']) ?? 0;
      score += popularity.clamp(0, 100) / 100;
      if (score > bestScore) {
        bestScore = score;
        best = candidate;
      }
    }
    // Başlık hiç tutmuyorsa yanlış film göstermektense hiç göstermemek iyidir.
    return bestScore >= 3 ? best : null;
  }

  static MediaMetadata _mergeOmdb(
    MediaMetadata metadata,
    Map<String, dynamic> omdb,
  ) {
    final runtime = _minutes(_nonEmpty(omdb['Runtime']));
    return metadata.copyWith(
      imdbRating: _toDouble(omdb['imdbRating']),
      imdbVotes: _toInt(_nonEmpty(omdb['imdbVotes'])?.replaceAll(',', '')),
      metascore: _toInt(omdb['Metascore']),
      genres: metadata.genres.isNotEmpty
          ? metadata.genres
          : _splitList(_nonEmpty(omdb['Genre'])),
      runtimeMinutes: metadata.runtimeMinutes ?? runtime,
      director: _nonEmpty(omdb['Director']),
      cast: _splitList(_nonEmpty(omdb['Actors'])),
      posterPath: metadata.posterPath ?? _nonEmpty(omdb['Poster']),
      overview: metadata.overview ?? _nonEmpty(omdb['Plot']),
    );
  }

  Uri _tmdbUri(String path, Map<String, String> query) {
    final key = _settings.tmdbApiKey.trim();
    final params = <String, String>{
      ...query,
      if (!_isBearerToken(key)) 'api_key': key,
    };
    return Uri.https('api.themoviedb.org', '/3/$path', params);
  }

  /// TMDB v4 read access token (JWT) Bearer başlığıyla, v3 anahtarı
  /// sorgu parametresiyle gider. İkisi de desteklenir.
  static bool _isBearerToken(String key) => key.startsWith('eyJ');

  Future<Map<String, dynamic>?> _getJson(Uri uri, {bool isTmdb = true}) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      ...httpUserAgentHeaders,
      if (isTmdb && _isBearerToken(_settings.tmdbApiKey.trim()))
        'Authorization': 'Bearer ${_settings.tmdbApiKey.trim()}',
    };
    final response = await _client
        .get(uri, headers: headers)
        .timeout(const Duration(seconds: 10));
    // 404 "böyle bir kayıt yok" demektir; diğer kodlar (401/429/5xx) geçici
    // sayılır ve önbelleğe yazılmaz.
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) throw _HttpFailure(response.statusCode);
    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  // ---- Önbellek ---------------------------------------------------------

  // A confirmed "no match" is cached for one day (see [_CacheEntry.isStale]),
  // otherwise every unmatched title is searched again on each catalog load.
  // Network/quota failures never reach here (they are not cached).
  void _remember(String key, MediaMetadata? data) {
    _memory.remove(key);
    _memory[key] = _CacheEntry(data, DateTime.now());
    if (_memory.length > _maxEntries) {
      final oldest = _memory.keys.first;
      _memory.remove(oldest);
    }
    if (persistCache) _schedulePersist();
  }

  Future<void> _loadCache() async {
    if (!persistCache) return;
    try {
      final file = await _cacheFile();
      if (!await file.exists()) return;
      final text = await file.readAsString();
      // Large caches (tens of MB for big libraries) are decoded off the UI
      // isolate to avoid a frozen first frame.
      final decoded = text.length > 256 * 1024
          ? await jsonDecodeOffThread(text)
          : jsonDecode(text);
      if (decoded is! Map) return;
      decoded.forEach((key, value) {
        if (key is! String || value is! Map) return;
        final entry = _CacheEntry.fromJson(value);
        // Old negative entries predate accent-insensitive matching. Preserve
        // successful metadata and retry old misses once on the new version.
        if (entry != null && !entry.isStale &&
            (entry.data != null || value['matcher'] == 2)) {
          _memory[key] = entry;
        }
      });
    } catch (_) {
      // Bozuk/okunamayan önbellek sessizce yok sayılır.
    }
  }

  void _schedulePersist() {
    // dispose'tan sonra biten bir lookup yeni Timer kurup yazmaya devam etmesin.
    if (_disposed) return;
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(seconds: 2), _persist);
  }

  Future<void> _persist() async {
    try {
      final file = await _cacheFile();
      final payload = <String, Object?>{
        for (final entry in _memory.entries)
          if (!entry.value.isStale) entry.key: entry.value.toJson(),
      };
      final text = payload.length > 500
          ? await jsonEncodeOffThread(payload)
          : jsonEncode(payload);
      // Atomic replace: a crash mid-write must not destroy the whole cache.
      final temp = File(
        '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      await temp.writeAsString(text, flush: true);
      await temp.rename(file.path);
    } catch (_) {
      // Yazma hatası önbelleği bellekte bırakır.
    }
  }

  Future<File> _cacheFile() async {
    final dir =
        cacheDir ??
        Directory('${(await getApplicationSupportDirectory()).path}/metadata');
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}/tmdb_cache_v2.json');
  }

  /// Önbellek anahtarı: medya tipi + normalize başlık + yıl + dil.
  /// `lookup` ve `invalidate` aynı anahtarı üretmek zorunda.
  String _cacheKey({
    required String releaseTitle,
    required String mediaType,
    required int? year,
    required String language,
  }) {
    final parsed = parseRelease(releaseTitle);
    final type = _mediaTypeFor(mediaType, releaseTitle);
    // Retry old TV negative/wrong-title cache entries after the matcher fix.
    final cacheType = type == 'tv' ? 'tv2' : type;
    return '$cacheType'
        '|${parsed.title.toLowerCase()}|${year ?? parsed.year ?? ''}|$language';
  }

  /// TMDB uç noktası: DTO 'tv'/'movie' verir; 'other' başlıktaki bölüm
  /// etiketinden çıkarılır.
  String _mediaTypeFor(String mediaType, String releaseTitle) {
    if (mediaType == 'tv' || mediaType == 'movie') return mediaType;
    // Bölüm etiketi tek bir token'dır; tam ada uygulanan ^...$ deseni hiç
    // eşleşmezdi (her "other" yayın film sayılırdı).
    final tokens = releaseTitle.toLowerCase().split(RegExp(r'[._\s]+'));
    return tokens.any(_episodeToken.hasMatch) ? 'tv' : 'movie';
  }

  /// Tek bir kaydı (ör. yanlış eşleşme) önbellekten düşürür.
  Future<void> invalidate({
    required String releaseTitle,
    int? year,
    String mediaType = 'movie',
    String language = 'en-US',
  }) async {
    if (language.toLowerCase() == 'es') language = 'es-ES';
    final parsed = parseRelease(releaseTitle, year: year);
    _memory.remove(
      _cacheKey(
        releaseTitle: releaseTitle,
        mediaType: mediaType,
        year: parsed.year,
        language: language,
      ),
    );
    if (persistCache) await _persist();
  }

  void dispose() {
    _disposed = true;
    _persistTimer?.cancel();
    if (_ownsClient) _client.close();
  }
}

class _CacheEntry {
  _CacheEntry(this.data, this.storedAt);

  final MediaMetadata? data;
  final DateTime storedAt;

  /// İsabet 30 gün, ıska 1 gün önbellekte kalır: bulunamayan bir film
  /// sonradan TMDB'ye eklenmiş olabilir.
  bool get isStale {
    final age = DateTime.now().difference(storedAt);
    final ttl = data == null
        ? const Duration(days: 1)
        : const Duration(days: 30);
    return age > ttl;
  }

  Map<String, Object?> toJson() => {
    'at': storedAt.toIso8601String(),
    'data': data?.toJson(),
    'matcher': 2,
  };

  static _CacheEntry? fromJson(Map<dynamic, dynamic> json) {
    final at = DateTime.tryParse(json['at']?.toString() ?? '');
    if (at == null) return null;
    return _CacheEntry(MediaMetadata.fromJson(json['data']), at);
  }
}

/// TMDB/OMDb'nin 200 dışı yanıtı: sonuç önbelleğe yazılmaz, kart boş kalır.
class _HttpFailure implements Exception {
  const _HttpFailure(this.statusCode);

  final int statusCode;
}

/// Basit eşzamanlılık sınırlayıcı (aynı anda en fazla [max] iş).
class _Semaphore {
  _Semaphore(this.max);

  final int max;
  int _active = 0;
  final List<Completer<void>> _queue = [];

  Future<T> run<T>(Future<T> Function() task) async {
    if (_active >= max) {
      final completer = Completer<void>();
      _queue.add(completer);
      await completer.future;
    } else {
      _active++;
    }
    try {
      return await task();
    } finally {
      // Slot doğrudan sıradakine devredilir: önce serbest bırakıp sonra
      // uyandırmak, araya giren yeni çağrıyla birlikte sınırı aşardı.
      if (_queue.isNotEmpty) {
        _queue.removeAt(0).complete();
      } else {
        _active--;
      }
    }
  }
}

// ---- küçük yardımcılar --------------------------------------------------

String? _nonEmpty(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty || trimmed == 'N/A') return null;
  return trimmed;
}

int? _yearOf(Object? value) {
  if (value is! String || value.length < 4) return null;
  return int.tryParse(value.substring(0, 4));
}

double? _toDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.replaceAll(',', ''));
  return null;
}

int? _toInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.replaceAll(',', '').trim());
  return null;
}

List<String> _splitList(String? value) {
  if (value == null) return const [];
  return [
    for (final part in value.split(','))
      if (part.trim().isNotEmpty) part.trim(),
  ];
}

/// "142 min" / "48 min" → dakika.
int? _minutes(String? value) {
  if (value == null) return null;
  final match = RegExp(r'\d+').firstMatch(value);
  return match == null ? null : int.tryParse(match.group(0)!);
}

String _normalize(String value) {
  // Ignore vowel accents (including decomposed accents) in release names.
  // Preserve Spanish ñ, a separate letter, to avoid unrelated matches.
  final normalized = value
      .toLowerCase()
      .replaceAll(RegExp('[áàâäãå]'), 'a')
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[íìîï]'), 'i')
      .replaceAll(RegExp('[óòôöõ]'), 'o')
      .replaceAll(RegExp('[úùûü]'), 'u')
      .replaceAll(RegExp(r'[\u0300\u0301\u0302\u0308]'), '')
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();
  // Fold runs of at least three initials, not arbitrary word boundaries.
  return normalized.replaceAllMapped(
    RegExp(r'\b(?:[a-z] ){2,}[a-z]\b'),
    (match) => match.group(0)!.replaceAll(' ', ''),
  );
}

// Select localized artwork explicitly, rather than relying on API order.
String? _preferredPoster(Map<String, dynamic> json, String language) {
  final images = json['images'];
  final posters = images is Map ? images['posters'] : null;
  if (posters is! List) return _nonEmpty(json['poster_path']);
  final preferred = language.split(RegExp('[-_]')).first.toLowerCase();
  String? best;
  var bestPriority = 4;
  var bestRating = -1.0;
  for (final poster in posters) {
    if (poster is! Map) continue;
    final path = _nonEmpty(poster['file_path']);
    if (path == null) continue;
    final lang = poster['iso_639_1'];
    final priority = lang == preferred
        ? 0
        : lang == null
        ? 1
        : lang == 'en'
        ? 2
        : 3;
    if (priority == 3) continue;
    final rating = _toDouble(poster['vote_average']) ?? 0.0;
    if (priority < bestPriority ||
        (priority == bestPriority && rating > bestRating)) {
      best = path;
      bestPriority = priority;
      bestRating = rating;
    }
  }
  return best ?? _nonEmpty(json['poster_path']);
}

void _logMetadataFailure(Object error) {
  final reason = error is _HttpFailure
      ? 'HTTP ${error.statusCode}'
      : error.runtimeType.toString();
  // Never log request URLs, headers, API keys or tokens.
  developer.log('Metadata lookup failed: $reason', name: 'zanzibarr.metadata');
}

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../metadata/metadata_service.dart'
    show MetadataSettings, MetadataSettingsStore;
import '../settings/http_user_agent.dart';
import '../network/trusted_http_client.dart';

/// Bir bölümün indexer sorgu kodu: `S01E02`.
String episodeCode(int season, int episode) =>
    'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}';

/// Filmin indexer sorgusu: **global (özgün) ad + yıl** — `The Matrix 1999`.
///
/// Katalog dili arayüz diline göre değişse de indexer'a her zaman özgün ad
/// gider; sahne sürümleri İngilizce adlarla yayınlanır.
String movieIndexerQuery(CatalogTitle title) => [
  title.originalTitle,
  if (title.year != null) '${title.year}',
].join(' ');

/// Dizi bölümünün indexer sorgusu: `High Potential S01E01`.
String episodeIndexerQuery(CatalogTitle title, int season, int episode) =>
    '${title.originalTitle} ${episodeCode(season, episode)}';

/// TMDB katalog öğesi: liste (trending/popüler/arama) ve ayrıntı yanıtlarının
/// ortak modeli. Ayrıntı yanıtında ek alanlar (türler, süre, kadro, sezonlar)
/// dolar; liste yanıtlarında boş kalır.
class CatalogTitle {
  const CatalogTitle({
    required this.tmdbId,
    required this.mediaType,
    required this.title,
    required this.originalTitle,
    this.year,
    this.overview,
    this.posterPath,
    this.backdropPath,
    this.rating,
    this.votes,
    this.genres = const [],
    this.runtimeMinutes,
    this.director,
    this.cast = const [],
    this.castMembers = const [],
    this.videos = const [],
    this.seasons = const [],
    this.status,
  });

  final int tmdbId;

  /// `movie` veya `tv`.
  final String mediaType;

  /// Arayüz diline göre yerelleştirilmiş ad.
  final String title;

  /// Özgün (genellikle İngilizce) ad; indexer araması bunu kullanır.
  final String originalTitle;

  final int? year;
  final String? overview;
  final String? posterPath;
  final String? backdropPath;
  final double? rating;
  final int? votes;
  final List<String> genres;
  final int? runtimeMinutes;
  final String? director;

  /// Oyuncu adları (kadro fotoğrafları için [castMembers]).
  final List<String> cast;

  /// Kadro: ad, rol, profil fotoğrafı yolu.
  final List<CatalogCastMember> castMembers;

  /// Fragman/teaser kayıtları (TMDB `videos`).
  final List<CatalogVideo> videos;

  final List<CatalogSeason> seasons;
  final String? status;

  bool get isMovie => mediaType == 'movie';

  /// Ayrıntı ekranının oynatacağı fragman: resmî fragman → fragman → teaser →
  /// herhangi bir video. YouTube dışındaki kaynaklar da dönebilir.
  CatalogVideo? get trailer {
    if (videos.isEmpty) return null;
    final trailers = videos.where((v) => v.type == 'Trailer').toList();
    final official = trailers.where((v) => v.official).toList();
    if (official.isNotEmpty) return official.first;
    if (trailers.isNotEmpty) return trailers.first;
    final teasers = videos.where((v) => v.type == 'Teaser').toList();
    if (teasers.isNotEmpty) return teasers.first;
    return videos.first;
  }

  /// Kitaplık kimliği: `movie:603` / `tv:2261`.
  String get key => '$mediaType:$tmdbId';

  String? posterUrl({int width = 342}) =>
      posterPath == null ? null : 'https://image.tmdb.org/t/p/w$width$posterPath';

  String? backdropUrl({int width = 780}) => backdropPath == null
      ? null
      : 'https://image.tmdb.org/t/p/w$width$backdropPath';

  Map<String, Object?> toJson() => <String, Object?>{
    'tmdbId': tmdbId,
    'mediaType': mediaType,
    'title': title,
    'originalTitle': originalTitle,
    'year': ?year,
    'posterPath': ?posterPath,
  };

  /// Liste/ayrıntı yanıtından çözer; kimlik ya da ad yoksa null.
  static CatalogTitle? fromTmdb(Object? value, {String? mediaTypeHint}) {
    if (value is! Map) return null;
    final id = value['id'];
    if (id is! num) return null;
    final type = (value['media_type'] as String?) ?? mediaTypeHint;
    if (type != 'movie' && type != 'tv') return null;
    final title = _text(value['title'] ?? value['name']);
    final original = _text(value['original_title'] ?? value['original_name']);
    if (title == null && original == null) return null;
    final date = _text(value['release_date'] ?? value['first_air_date']);
    return CatalogTitle(
      tmdbId: id.toInt(),
      mediaType: type!,
      title: title ?? original!,
      originalTitle: original ?? title!,
      year: date == null || date.length < 4
          ? null
          : int.tryParse(date.substring(0, 4)),
      overview: _text(value['overview']),
      posterPath: _text(value['poster_path']),
      backdropPath: _text(value['backdrop_path']),
      rating: (value['vote_average'] as num?)?.toDouble(),
      votes: (value['vote_count'] as num?)?.toInt(),
      genres: _genres(value['genres']),
      runtimeMinutes:
          (value['runtime'] as num?)?.toInt() ?? _firstInt(value['episode_run_time']),
      director: _director(value['credits']),
      cast: _cast(value['credits']),
      castMembers: _castMembers(value['credits']),
      videos: _videos(value['videos']),
      seasons: _seasons(value['seasons']),
      status: _text(value['status']),
    );
  }

  /// Kitaplık kaydından geri kurar (ayrıntı alanları boş).
  static CatalogTitle? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['tmdbId'];
    final type = value['mediaType'];
    final title = value['title'];
    if (id is! num || type is! String || title is! String) return null;
    if (type != 'movie' && type != 'tv') return null;
    return CatalogTitle(
      tmdbId: id.toInt(),
      mediaType: type,
      title: title,
      originalTitle: _text(value['originalTitle']) ?? title,
      year: (value['year'] as num?)?.toInt(),
      posterPath: _text(value['posterPath']),
    );
  }

  static int? _firstInt(Object? value) {
    if (value is! List) return null;
    for (final item in value) {
      if (item is num) return item.toInt();
    }
    return null;
  }

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  static List<String> _genres(Object? value) {
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is Map && item['name'] is String) item['name'] as String,
    ];
  }

  static String? _director(Object? credits) {
    if (credits is! Map) return null;
    final crew = credits['crew'];
    if (crew is! List) return null;
    for (final item in crew) {
      if (item is Map && item['job'] == 'Director' && item['name'] is String) {
        return item['name'] as String;
      }
    }
    return null;
  }

  static List<String> _cast(Object? credits) {
    if (credits is! Map) return const [];
    final cast = credits['cast'];
    if (cast is! List) return const [];
    return [
      for (final item in cast.take(8))
        if (item is Map && item['name'] is String) item['name'] as String,
    ];
  }

  static List<CatalogCastMember> _castMembers(Object? credits) {
    if (credits is! Map) return const [];
    final cast = credits['cast'];
    if (cast is! List) return const [];
    return [
      for (final item in cast.take(20))
        if (item is Map && item['name'] is String)
          CatalogCastMember(
            name: item['name'] as String,
            character: _text(item['character']) ?? '',
            profilePath: _text(item['profile_path']),
          ),
    ];
  }

  static List<CatalogVideo> _videos(Object? value) {
    if (value is! Map) return const [];
    final results = value['results'];
    if (results is! List) return const [];
    return [
      for (final item in results) ?CatalogVideo.fromTmdb(item),
    ];
  }

  static List<CatalogSeason> _seasons(Object? value) {
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is Map && (item['season_number'] as num?) != null)
          if ((item['season_number'] as num).toInt() > 0)
            CatalogSeason(
              seasonNumber: (item['season_number'] as num).toInt(),
              name: _text(item['name']) ?? '',
              episodeCount: (item['episode_count'] as num?)?.toInt() ?? 0,
              airDate: _text(item['air_date']),
              posterPath: _text(item['poster_path']),
            ),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is CatalogTitle &&
      tmdbId == other.tmdbId &&
      mediaType == other.mediaType;

  @override
  int get hashCode => Object.hash(tmdbId, mediaType);
}

/// Kadro üyesi (`credits.cast`): ad, canlandırdığı rol ve profil fotoğrafı.
class CatalogCastMember {
  const CatalogCastMember({
    required this.name,
    this.character = '',
    this.profilePath,
  });

  final String name;
  final String character;
  final String? profilePath;

  String? profileUrl({int width = 185}) => profilePath == null
      ? null
      : 'https://image.tmdb.org/t/p/w$width$profilePath';
}

/// Fragman/teaser kaydı (`videos.results`).
class CatalogVideo {
  const CatalogVideo({
    required this.key,
    required this.site,
    required this.type,
    this.name = '',
    this.official = false,
    this.language,
    this.country,
  });

  /// YouTube video kimliği ya da siteye özgü kimlik.
  final String key;

  /// `YouTube`, `Vimeo` …
  final String site;

  /// `Trailer`, `Teaser`, `Clip`, `Featurette` …
  final String type;

  final String name;
  final bool official;
  final String? language;

  /// TMDB `iso_3166_1`: "ES" for Spain, "MX"/"AR"… for Latin America.
  final String? country;

  bool get isYouTube => site == 'YouTube';

  /// Tarayıcıda açılacak adres (YouTube dışı siteler için de çalışır).
  String get pageUrl => isYouTube
      ? 'https://www.youtube.com/watch?v=$key'
      : 'https://vimeo.com/$key';

  static CatalogVideo? fromTmdb(Object? value) {
    if (value is! Map) return null;
    final key = value['key'];
    final site = value['site'];
    if (key is! String || key.isEmpty || site is! String) return null;
    final type = value['type'];
    return CatalogVideo(
      key: key,
      site: site,
      type: type is String && type.isNotEmpty ? type : 'Trailer',
      name: value['name'] is String ? value['name'] as String : '',
      official: value['official'] == true,
      language: value['iso_639_1'] is String
          ? value['iso_639_1'] as String
          : null,
      country: value['iso_3166_1'] is String
          ? value['iso_3166_1'] as String
          : null,
    );
  }
}

/// Dizi sezonu (ayrıntı yanıtındaki `seasons` dizisi).
class CatalogSeason {
  const CatalogSeason({
    required this.seasonNumber,
    required this.name,
    required this.episodeCount,
    this.airDate,
    this.posterPath,
  });

  final int seasonNumber;
  final String name;
  final int episodeCount;
  final String? airDate;
  final String? posterPath;
}

/// Dizi bölümü (`/tv/{id}/season/{n}` yanıtı).
class CatalogEpisode {
  const CatalogEpisode({
    required this.seasonNumber,
    required this.episodeNumber,
    required this.name,
    this.overview,
    this.airDate,
    this.stillPath,
    this.runtimeMinutes,
  });

  final int seasonNumber;
  final int episodeNumber;
  final String name;
  final String? overview;
  final String? airDate;
  final String? stillPath;
  final int? runtimeMinutes;

  String get code => episodeCode(seasonNumber, episodeNumber);

  static CatalogEpisode? fromTmdb(Object? value, int seasonNumber) {
    if (value is! Map) return null;
    final number = (value['episode_number'] as num?)?.toInt();
    if (number == null) return null;
    final name = value['name'];
    return CatalogEpisode(
      seasonNumber: (value['season_number'] as num?)?.toInt() ?? seasonNumber,
      episodeNumber: number,
      name: name is String && name.trim().isNotEmpty ? name.trim() : '',
      overview: value['overview'] is String ? value['overview'] as String : null,
      airDate: value['air_date'] is String ? value['air_date'] as String : null,
      stillPath: value['still_path'] is String ? value['still_path'] as String : null,
      runtimeMinutes: (value['runtime'] as num?)?.toInt(),
    );
  }
}

/// TMDB katalog istemcisi.
///
/// API anahtarı metadata katmanıyla **aynı** güvenli depodan okunur
/// ([MetadataSettingsStore]); anahtar yoksa [isConfigured] false döner ve
/// ekran kullanıcıyı ayarlara yönlendirir.
class CatalogService {
  CatalogService({MetadataSettingsStore? store, http.Client? client})
    : _store = store ?? MetadataSettingsStore(),
      _client = client ?? createMareaHttpClient(),
      _ownsClient = client == null;

  final MetadataSettingsStore _store;
  final http.Client _client;
  final bool _ownsClient;

  MetadataSettings _settings = const MetadataSettings();
  Future<void>? _ready;

  bool get isConfigured => _settings.hasTmdb;

  Future<void> ensureReady() => _ready ??= reloadSettings();

  /// Ayarlardan dönüldüğünde anahtar yeni girilmiş olabilir.
  Future<void> reloadSettings() async {
    try {
      _settings = await _store.load();
    } catch (_) {
      _settings = const MetadataSettings();
    }
  }

  /// Haftanın trendleri. [mediaType] `movie`, `tv` ya da `all`.
  Future<List<CatalogTitle>> trending({
    String mediaType = 'movie',
    required String language,
  }) => _list(
    'trending/$mediaType/week',
    language: language,
    mediaTypeHint: mediaType == 'all' ? null : mediaType,
  );

  /// Public weekly movie ranks, sampled once per day by Marea's monthly
  /// estimate. TMDB does not publish monthly playback counts.
  Future<List<int>> trendingMovieIds({required String language}) async {
    await ensureReady();
    if (!_settings.isActive) return const [];
    final ids = <int>{};
    for (var page = 1; page <= 5; page++) {
      final entries = await _list('trending/movie/week',
        language: language, mediaTypeHint: 'movie',
        query: {'page': '$page'});
      if (entries.isEmpty) break;
      ids.addAll(entries.map((item) => item.tmdbId));
    }
    return ids.toList();
  }

  /// Popüler filmler (katalog "Filmler" sekmesi).
  Future<List<CatalogTitle>> popularMovies({required String language}) =>
      _list('movie/popular', language: language, mediaTypeHint: 'movie');

  /// Popüler diziler (katalog "Diziler" sekmesi).
  Future<List<CatalogTitle>> popularSeries({required String language}) =>
      _list('tv/popular', language: language, mediaTypeHint: 'tv');

  /// En çok oy alan filmler.
  Future<List<CatalogTitle>> topRatedMovies({required String language}) =>
      _list('movie/top_rated', language: language, mediaTypeHint: 'movie');

  /// Sinemalarda şu an oynayan filmler.
  Future<List<CatalogTitle>> nowPlayingMovies({required String language}) =>
      _list('movie/now_playing', language: language, mediaTypeHint: 'movie');

  /// Yakında vizyona girecek filmler.
  Future<List<CatalogTitle>> upcomingMovies({required String language}) =>
      _list('movie/upcoming', language: language, mediaTypeHint: 'movie');

  /// En çok oy alan diziler.
  Future<List<CatalogTitle>> topRatedSeries({required String language}) =>
      _list('tv/top_rated', language: language, mediaTypeHint: 'tv');

  /// Bugün yayınlanan bölümü olan diziler.
  Future<List<CatalogTitle>> airingTodaySeries({required String language}) =>
      _list('tv/airing_today', language: language, mediaTypeHint: 'tv');

  /// Yayında olan diziler (son 7 gün).
  Future<List<CatalogTitle>> onTheAirSeries({required String language}) =>
      _list('tv/on_the_air', language: language, mediaTypeHint: 'tv');

  /// TMDB çok türlü arama; film ve dizi karışık döner.
  Future<List<CatalogTitle>> search(
    String query, {
    required String language,
  }) => _list(
    'search/multi',
    language: language,
    query: {'query': query, 'include_adult': 'false'},
  );

  /// Film ayrıntısı (türler, süre, kadro, yönetmen).
  Future<CatalogTitle?> movieDetails(
    int id, {
    required String language,
  }) async {
    final json = await _getJson('movie/$id', language: language, query: {
      'append_to_response': 'credits,videos',
    });
    return json == null
        ? null
        : CatalogTitle.fromTmdb(json, mediaTypeHint: 'movie');
  }

  /// Films of an official TMDB collection (`GET /collection/{id}` → `parts`),
  /// used to name and show the saga films that are not in the library.
  /// Read-only; nothing is downloaded or added.
  Future<List<CatalogTitle>> collectionParts(
    int id, {
    required String language,
  }) async {
    final json = await _getJson('collection/$id', language: language);
    final parts = json?['parts'];
    if (parts is! List) return const [];
    return [
      for (final item in parts)
        ?CatalogTitle.fromTmdb(item, mediaTypeHint: 'movie'),
    ];
  }

  /// Light movie record (no credits/videos) for saga films missing from
  /// curated sagas that are not a TMDB collection.
  Future<CatalogTitle?> movieSummary(int id, {required String language}) async {
    final json = await _getJson('movie/$id', language: language);
    return json == null ? null : CatalogTitle.fromTmdb(json, mediaTypeHint: 'movie');
  }

  /// Dizi ayrıntısı (sezon listesi, kadro, yönetmen).
  Future<CatalogTitle?> tvDetails(int id, {required String language}) async {
    final json = await _getJson('tv/$id', language: language, query: {
      'append_to_response': 'credits,videos',
    });
    return json == null ? null : CatalogTitle.fromTmdb(json, mediaTypeHint: 'tv');
  }

  /// Videos of a title in one language (`movie`/`tv`), or null when TMDB
  /// is not configured or does not answer.
  Future<List<CatalogVideo>?> videos(
    String mediaType,
    int id, {
    required String language,
  }) async {
    final json = await _getJson('$mediaType/$id/videos', language: language, query: {
      'include_video_language': language.split('-').first,
    });
    final results = json?['results'];
    if (results is! List) return null;
    return [for (final item in results) ?CatalogVideo.fromTmdb(item)];
  }

  /// Bir sezonun bölümleri (bölüm adı, tarih, özet).
  Future<List<CatalogEpisode>> seasonEpisodes(
    int tvId,
    int seasonNumber, {
    required String language,
  }) async {
    final json = await _getJson(
      'tv/$tvId/season/$seasonNumber',
      language: language,
    );
    final episodes = json?['episodes'];
    if (episodes is! List) return const [];
    return [
      for (final item in episodes) ?CatalogEpisode.fromTmdb(item, seasonNumber),
    ];
  }

  Future<List<CatalogTitle>> _list(
    String path, {
    required String language,
    String? mediaTypeHint,
    Map<String, String> query = const {},
  }) async {
    final json = await _getJson(path, language: language, query: query);
    final results = json?['results'];
    if (results is! List) return const [];
    return [
      for (final item in results)
        ?CatalogTitle.fromTmdb(item, mediaTypeHint: mediaTypeHint),
    ];
  }

  /// TMDB v3 anahtarı sorgu parametresiyle, v4 read access token (JWT)
  /// Bearer başlığıyla gider; ikisi de desteklenir.
  static bool _isBearerToken(String key) => key.startsWith('eyJ');

  Future<Map<String, dynamic>?> _getJson(
    String path, {
    required String language,
    Map<String, String> query = const {},
  }) async {
    await ensureReady();
    final key = _settings.tmdbApiKey.trim();
    if (key.isEmpty) return null;
    final uri = Uri.https('api.themoviedb.org', '/3/$path', {
      ...query,
      'language': language,
      if (!_isBearerToken(key)) 'api_key': key,
    });
    try {
      final response = await _client
          .get(uri, headers: {
            'Accept': 'application/json',
            ...httpUserAgentHeaders,
            if (_isBearerToken(key)) 'Authorization': 'Bearer $key',
          })
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      // Ağ hatası ekranda tek bir hata satırına dönüşür; uygulama düşmez.
      return null;
    }
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';

/// Secure storage'a dokunmayan sahte depo (test ortamında platform kanalı
/// yok; gerçek depo askıda kalırdı).
class _FakeStore extends MetadataSettingsStore {
  _FakeStore(this.settings);

  MetadataSettings settings;

  @override
  Future<MetadataSettings> load() async => settings;

  @override
  Future<void> save(MetadataSettings settings) async {}
}

MetadataService _service(
  MetadataSettings settings,
  MockClient client,
) => MetadataService(
  store: _FakeStore(settings),
  client: client,
  persistCache: false,
);

// MetadataSettingsStore testleri gerçek depoyu kullanır; platform kanalı
// taklit edilmezse test ortamında okuma askıda kalır.
/// MockClient gövdeyi String verince latin1 kodlar; TMDB gerçekte UTF-8 döner.
http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

const _channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
final _memoryStorage = <String, String>{};

void _mockSecureStorage() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
        final args = (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
        final key = args['key'] as String?;
        switch (call.method) {
          case 'read':
            return _memoryStorage[key];
          case 'write':
            _memoryStorage[key!] = args['value'] as String;
            return null;
          case 'delete':
            _memoryStorage.remove(key);
            return null;
          case 'deleteAll':
            _memoryStorage.clear();
            return null;
        }
        return null;
      });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('exact external IMDb lookup verifies media type and caches TMDB collection', () async {
    final calls = <String>[];
    final service = _service(const MetadataSettings(tmdbApiKey: 'fixture'), MockClient((req) async {
      calls.add(req.url.path);
      if (req.url.path == '/3/find/tt12345') {
        expect(req.url.queryParameters['external_source'], 'imdb_id');
        return _json({'movie_results':[{'id':42}], 'tv_results':[{'id':73}]});
      }
      return _json({'id':42, 'title':'Sample', 'release_date':'2020-01-01',
        'belongs_to_collection':{'id':77,'name':'Sample Collection'},
        'external_ids':{'imdb_id':'tt12345'}});
    }));
    addTearDown(service.dispose);
    final data = await service.lookupByImdbId(imdbId:'tt12345');
    expect(data?.tmdbId,'42');
    expect(data?.collectionId,77);
    expect((await service.lookupByImdbId(imdbId:'tt12345'))?.tmdbId,'42');
    expect(calls,['/3/find/tt12345','/3/movie/42']);
    expect(await service.lookupByImdbId(imdbId:'unverified'), isNull);
  });

  group('MetadataSettingsStore', () {
    setUp(() {
      _memoryStorage.clear();
      _mockSecureStorage();
    });

    test('boş depoda varsayılanlar: metadata açık, anahtar yok', () async {
      final settings = await MetadataSettingsStore().load();
      expect(settings.tmdbApiKey, isEmpty);
      expect(settings.omdbApiKey, isEmpty);
      expect(settings.enabled, isTrue);
      expect(settings.isActive, isFalse);
    });

    test('kaydedilen anahtarlar ve anahtar durumu geri okunur', () async {
      final store = MetadataSettingsStore();
      await store.save(
        const MetadataSettings(
          tmdbApiKey: 'tmdb-anahtar',
          omdbApiKey: 'omdb-anahtar',
          enabled: false,
        ),
      );
      final settings = await store.load();
      expect(settings.tmdbApiKey, 'tmdb-anahtar');
      expect(settings.omdbApiKey, 'omdb-anahtar');
      expect(settings.enabled, isFalse);
      expect(settings.isActive, isFalse);
    });

    test('TMDB anahtarı varsa servis etkin sayılır', () async {
      final store = MetadataSettingsStore();
      await store.save(const MetadataSettings(tmdbApiKey: 'tmdb-anahtar'));
      expect((await store.load()).isActive, isTrue);
    });

    test('clear tüm metadata anahtarlarını temizler', () async {
      final store = MetadataSettingsStore();
      await store.save(const MetadataSettings(tmdbApiKey: 'tmdb-anahtar'));
      await store.clear();
      final settings = await store.load();
      expect(settings.tmdbApiKey, isEmpty);
      expect(settings.enabled, isTrue);
    });
  });

  group('parseRelease', () {
    test('sahne etiketlerini ve grubu başlıktan ayıklar', () {
      final parsed = MetadataService.parseRelease(
        'Bir.Film.2024.2160p.WEB-DL.DV.HEVC-GRP',
      );
      expect(parsed.title, 'Bir Film');
      expect(parsed.year, 2024);
    });

    test('başlıktaki sayıyı yıl sanmaz', () {
      final parsed = MetadataService.parseRelease(
        '1917.2019.1080p.BluRay.x264',
      );
      expect(parsed.title, '1917');
      expect(parsed.year, 2019);
    });

    test('bölüm etiketli dizide yıl yoksa null döner', () {
      final parsed = MetadataService.parseRelease('Dizi.S01E02.1080p.WEB');
      expect(parsed.title, 'Dizi');
      expect(parsed.year, isNull);
    });

    test('verilen yıl ayrıştırılan yılı ezer', () {
      final parsed = MetadataService.parseRelease(
        'Bir.Film.2024.1080p',
        year: 1999,
      );
      expect(parsed.year, 1999);
    });
  });

  group('MediaMetadata', () {
    test('TMDB detay yanıtını çözer', () {
      final metadata = MediaMetadata.fromTmdb({
        'id': 27205,
        'title': 'Inception',
        'overview': 'Rüya içinde rüya.',
        'poster_path': '/abc.jpg',
        'release_date': '2010-07-15',
        'vote_average': 8.4,
        'vote_count': 35000,
        'runtime': 148,
        'genres': [
          {'name': 'Aksiyon'},
        ],
        'external_ids': {'imdb_id': 'tt1375666'},
      }, mediaType: 'movie');
      expect(metadata.title, 'Inception');
      expect(metadata.year, 2010);
      expect(metadata.tmdbRating, 8.4);
      expect(metadata.imdbId, 'tt1375666');
      expect(metadata.genres, ['Aksiyon']);
      expect(metadata.posterUrl(), 'https://image.tmdb.org/t/p/w92/abc.jpg');
    });

    test('OMDb http afiş adresi https e çevrilir (cleartext bloklu)', () {
      const metadata = MediaMetadata(
        posterPath: 'http://ia.media-imdb.com/p.jpg',
      );
      expect(metadata.posterUrl(), 'https://ia.media-imdb.com/p.jpg');
    });

    test('oy yoksa puan gösterilmez (TMDB 0 döner)', () {
      final metadata = MediaMetadata.fromTmdb({
        'id': 1,
        'title': 'X',
        'vote_average': 0,
      }, mediaType: 'movie');
      expect(metadata.tmdbRating, isNull);
    });

    test('JSON gidiş-dönüşü alanları korur', () {
      final original = MediaMetadata.fromTmdb({
        'id': 5,
        'title': 'Film',
        'release_date': '2001-01-01',
        'genres': [
          {'name': 'Dram'},
        ],
        'runtime': 90,
      }, mediaType: 'tv').copyWith(director: 'Yönetmen', cast: ['A', 'B']);
      final restored = MediaMetadata.fromJson(
        jsonDecode(jsonEncode(original.toJson())),
      );
      expect(restored, isNotNull);
      expect(restored!.title, 'Film');
      expect(restored.year, 2001);
      expect(restored.director, 'Yönetmen');
      expect(restored.cast, ['A', 'B']);
      expect(restored.mediaType, 'tv');
    });
  });

  group('lookup', () {
    MockClient fakeClient(void Function() onCall) => MockClient((request) async {
      onCall();
      switch (request.url.host) {
        case 'api.themoviedb.org':
          if (request.url.path.startsWith('/3/search/')) {
            return _json({
                'results': [
                  {
                    'id': 27205,
                    'title': 'Inception',
                    'release_date': '2010-07-15',
                    'popularity': 90.0,
                  },
                ],
              });
          }
          return _json({
              'id': 27205,
              'title': 'Inception',
              'overview': 'Rüya içinde rüya.',
              'poster_path': '/abc.jpg',
              'release_date': '2010-07-15',
              'vote_average': 8.4,
              'vote_count': 35000,
              'runtime': 148,
              'genres': [
                {'name': 'Aksiyon'},
              ],
              'external_ids': {'imdb_id': 'tt1375666'},
            });
        case 'www.omdbapi.com':
          return _json({
              'Response': 'True',
              'imdbRating': '8.8',
              'imdbVotes': '2,500,000',
              'Metascore': '74',
              'Director': 'Christopher Nolan',
              'Actors': 'Leonardo DiCaprio, Joseph Gordon-Levitt',
              'Genre': 'Action, Sci-Fi',
              'Runtime': '148 min',
            });
      }
      return http.Response('{}', 404);
    });

    test('TMDB + OMDb sonuçlarını birleştirir', () async {
      var calls = 0;
      final service = _service(
        const MetadataSettings(tmdbApiKey: 'KEY', omdbApiKey: 'OMDB'),
        fakeClient(() => calls++),
      );
      final metadata = await service.lookup(
        releaseTitle: 'Inception.2010.1080p.BluRay.x264-GRP',
        year: 2010,
      );
      expect(metadata, isNotNull);
      expect(metadata!.title, 'Inception');
      expect(metadata.imdbRating, 8.8);
      expect(metadata.imdbVotes, 2500000);
      expect(metadata.director, 'Christopher Nolan');
      expect(metadata.cast, ['Leonardo DiCaprio', 'Joseph Gordon-Levitt']);
      expect(metadata.genres, ['Aksiyon']);
      expect(calls, 3);

      // Aynı film ikinci kez sorulduğunda önbellekten gelir: yeni istek yok.
      final again = await service.lookup(
        releaseTitle: 'Inception.2010.1080p.BluRay.x264-GRP',
        year: 2010,
      );
      expect(again!.imdbRating, 8.8);
      expect(calls, 3);
      service.dispose();
    });

    test('movie filenames without accents match localized titles', () async {
      final service = _service(
        const MetadataSettings(tmdbApiKey: 'KEY'),
        MockClient((request) async {
          if (request.url.path == '/3/search/movie') {
            return _json({'results': [
              {'id': 42, 'title': 'La última canción', 'release_date': '2010-01-01'},
            ]});
          }
          expect(request.url.path, '/3/movie/42');
          return _json({'id': 42, 'title': 'La última canción', 'poster_path': '/poster.jpg'});
        }),
      );
      final result = await service.lookup(
        releaseTitle: 'La ultima cancion (2010) [1080p].mkv',
        language: 'es',
      );
      expect(result?.tmdbId, '42');
      expect(result?.posterPath, '/poster.jpg');
      service.dispose();
    });

    test('verified 2026 pickpocket alias uses the movie ID directly', () async {
      final service = _service(
        const MetadataSettings(tmdbApiKey: 'KEY'),
        MockClient((request) async {
          expect(request.url.path, '/3/movie/1458099');
          return _json({
            'id': 1458099,
            'title': 'The Only Living Pickpocket in New York',
            'poster_path': '/poster.jpg',
            'overview': 'Example synopsis',
          });
        }),
      );
      final result = await service.lookup(
        releaseTitle: 'El unico carterista vivo de Nueva York (2026) [4K 2160p][Esp].mkv',
        language: 'es',
      );
      expect(result?.tmdbId, '1458099');
      expect(result?.posterPath, '/poster.jpg');
      expect(result?.overview, 'Example synopsis');
      service.dispose();
    });

    test('TV title matches the original name even when localized and punctuated', () async {
      final requests = <Uri>[];
      final service = _service(
        const MetadataSettings(tmdbApiKey: 'KEY'),
        MockClient((request) async {
          requests.add(request.url);
          if (request.url.path == '/3/search/tv') {
            return _json({
              'results': [
                {'id': 8, 'name': 'S.W.A.T.', 'popularity': 100},
                {
                  'id': 9,
                  'name': 'S.W.A.T. Exiles: Nueva Generación',
                  'original_name': 'S.W.A.T. Exiles',
                  'popularity': 1,
                },
              ],
            });
          }
          expect(request.url.path, '/3/tv/9');
          return _json({
            'id': 9,
            'name': 'S.W.A.T. Exiles: Nueva Generación',
            'poster_path': '/series.jpg',
            'overview': 'Sinopsis de ejemplo',
          });
        }),
      );
      final result = await service.lookup(
        releaseTitle: 'SWAT Exiles',
        mediaType: 'tv',
        language: 'es',
      );
      expect(result?.tmdbId, '9');
      expect(result?.posterPath, '/series.jpg');
      expect(result?.overview, 'Sinopsis de ejemplo');
      expect(requests, hasLength(2));
      expect(requests.last.queryParameters['language'], 'es-ES');
      service.dispose();
    });

    test('TV retries dotted initials and never selects a shorter parent title', () async {
      final queries = <String>[];
      final service = _service(
        const MetadataSettings(tmdbApiKey: 'KEY'),
        MockClient((request) async {
          if (request.url.path == '/3/search/tv') {
            final query = request.url.queryParameters['query']!;
            queries.add(query);
            return _json({
              'results': [
                {'id': 8, 'name': 'S.W.A.T.', 'popularity': 100},
                if (query == 'S.W.A.T. Exiles')
                  {'id': 9, 'name': 'S.W.A.T. Exiles'},
              ],
            });
          }
          expect(request.url.path, '/3/tv/9');
          return _json({'id': 9, 'name': 'S.W.A.T. Exiles'});
        }),
      );
      final result = await service.lookup(
        releaseTitle: 'SWAT Exiles', mediaType: 'tv',
      );
      expect(result?.tmdbId, '9');
      expect(queries, ['SWAT Exiles', 'S.W.A.T. Exiles']);
      service.dispose();
    });

    test('TV retries English search while keeping localized details', () async {
      final languages = <String>[];
      final service = _service(
        const MetadataSettings(tmdbApiKey: 'KEY'),
        MockClient((request) async {
          final language = request.url.queryParameters['language']!;
          languages.add(language);
          if (request.url.path == '/3/search/tv') {
            return _json({
              'results': [
                if (language == 'en-US') {'id': 10, 'name': 'Example Show'},
              ],
            });
          }
          expect(request.url.path, '/3/tv/10');
          return _json({'id': 10, 'name': 'Serie Ejemplo'});
        }),
      );
      final result = await service.lookup(
        releaseTitle: 'Example Show', mediaType: 'tv', language: 'es',
      );
      expect(result?.title, 'Serie Ejemplo');
      expect(languages, ['es-ES', 'en-US', 'es-ES']);
      service.dispose();
    });

    test('anahtar yoksa hiç istek atmaz', () async {
      var calls = 0;
      final service = _service(
        const MetadataSettings(),
        fakeClient(() => calls++),
      );
      expect(
        await service.lookup(releaseTitle: 'Inception.2010.1080p'),
        isNull,
      );
      expect(calls, 0);
      service.dispose();
    });

    test('kapalıyken anahtar olsa da sorgulamaz', () async {
      var calls = 0;
      final service = _service(
        const MetadataSettings(tmdbApiKey: 'KEY', enabled: false),
        fakeClient(() => calls++),
      );
      expect(
        await service.lookup(releaseTitle: 'Inception.2010.1080p'),
        isNull,
      );
      expect(calls, 0);
      service.dispose();
    });

    test('geçici 429 ıska olarak önbelleklenmez', () async {
      var calls = 0;
      final service = _service(
        const MetadataSettings(tmdbApiKey: 'KEY'),
        MockClient((request) async {
          calls++;
          if (calls == 1) return http.Response('rate limited', 429);
          if (request.url.path.startsWith('/3/search/')) {
            return _json({
              'results': [
                {'id': 7, 'title': 'Inception', 'release_date': '2010-07-15'},
              ],
            });
          }
          return _json({
            'id': 7,
            'title': 'Inception',
            'release_date': '2010-07-15',
          });
        }),
      );
      expect(
        await service.lookup(releaseTitle: 'Inception.2010.1080p'),
        isNull,
      );
      final again = await service.lookup(releaseTitle: 'Inception.2010.1080p');
      expect(again?.title, 'Inception');
      service.dispose();
    });

    test("'other' türü bölüm etiketinden tv olarak sorgulanır", () async {
      final paths = <String>[];
      final service = _service(
        const MetadataSettings(tmdbApiKey: 'KEY'),
        MockClient((request) async {
          paths.add(request.url.path);
          return _json({'results': []});
        }),
      );
      expect(
        await service.lookup(
          releaseTitle: 'Dizi.S01E02.1080p.WEB',
          mediaType: 'other',
        ),
        isNull,
      );
      expect(paths, ['/3/search/tv']);
      service.dispose();
    });

    test('aynı film için eşzamanlı iki lookup tek istek atar', () async {
      var calls = 0;
      final service = _service(
        const MetadataSettings(tmdbApiKey: 'KEY'),
        MockClient((request) async {
          calls++;
          await Future<void>.delayed(const Duration(milliseconds: 1));
          if (request.url.path.startsWith('/3/search/')) {
            return _json({
              'results': [
                {'id': 9, 'title': 'Film', 'release_date': '2024-01-01'},
              ],
            });
          }
          return _json({'id': 9, 'title': 'Film', 'release_date': '2024-01-01'});
        }),
      );
      final results = await Future.wait([
        service.lookup(releaseTitle: 'Film.2024.1080p'),
        service.lookup(releaseTitle: 'Film.2024.1080p'),
      ]);
      expect(results.map((metadata) => metadata?.title), ['Film', 'Film']);
      expect(calls, 2);
      service.dispose();
    });

    test('anahtar değişince eski ıska önbelleği geçersiz olur', () async {
      var calls = 0;
      final store = _FakeStore(const MetadataSettings(tmdbApiKey: 'BAD'));
      final service = MetadataService(
        store: store,
        client: MockClient((request) async {
          calls++;
          return _json({'results': []});
        }),
        persistCache: false,
      );
      expect(
        await service.lookup(releaseTitle: 'Inception.2010.1080p'),
        isNull,
      );
      expect(calls, 1);
      store.settings = const MetadataSettings(tmdbApiKey: 'GOOD');
      await service.reloadSettings();
      await service.lookup(releaseTitle: 'Inception.2010.1080p');
      expect(calls, 2);
      service.dispose();
    });

    test('eşleşme yoksa null döner ve ıska önbelleklenir', () async {
      var calls = 0;
      final service = _service(
        const MetadataSettings(tmdbApiKey: 'KEY'),
        MockClient((request) async {
          calls++;
          return _json({'results': []});
        }),
      );
      expect(
        await service.lookup(releaseTitle: 'Bilinmeyen.Film.2024.1080p'),
        isNull,
      );
      expect(
        await service.lookup(releaseTitle: 'Bilinmeyen.Film.2024.1080p'),
        isNull,
      );
      expect(calls, 1);
      service.dispose();
    });
  });
  test('welcome artwork uses public fallback without a TMDB key', () async {
    var calls=0;
    final service=_service(const MetadataSettings(),MockClient((_) async {
      calls++;return _json({});
    }));
    final urls=await service.welcomePosterUrls();
    expect(calls,0);
    expect(urls.length,greaterThanOrEqualTo(8));
    expect(urls.every((url)=>url.startsWith('https://image.tmdb.org/t/p/w342/')),isTrue);
  });

  test('welcome artwork respects disabled metadata and excludes adult or unsafe paths', () async {
    var requests=<String>[];
    final disabled=_service(const MetadataSettings(enabled:false,tmdbApiKey:'sample'),MockClient((_) async {
      fail('disabled metadata must not request images');
    }));
    expect(await disabled.welcomePosterUrls(),isEmpty);
    final service=_service(const MetadataSettings(tmdbApiKey:'sample'),MockClient((request) async {
      requests.add(request.url.path);
      return _json({'results':[
        {'poster_path':request.url.path.contains('/movie/')?'/publicmovie.jpg':'/publicseries.jpg','adult':false},
        {'poster_path':'/adult.jpg','adult':true},
        {'poster_path':'https://example.com/unsafe.jpg','adult':false},
      ]});
    }));
    final urls=await service.welcomePosterUrls();
    expect(requests,unorderedEquals(['/3/trending/movie/week','/3/trending/tv/week']));
    expect(urls,contains('https://image.tmdb.org/t/p/w342/publicmovie.jpg'));
    expect(urls,contains('https://image.tmdb.org/t/p/w342/publicseries.jpg'));
    expect(urls.any((u)=>u.contains('adult.jpg')||u.contains('example.com')),isFalse);
  });

}

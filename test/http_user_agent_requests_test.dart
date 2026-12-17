import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zanzibarr/catalog/catalog_service.dart';
import 'package:zanzibarr/catalog/catalog_widgets.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';
import 'package:zanzibarr/metadata/metadata_widgets.dart';
import 'package:zanzibarr/player/media_preferences.dart';
import 'package:zanzibarr/player/opensubtitles_hash.dart';
import 'package:zanzibarr/settings/http_user_agent.dart';
import 'package:zanzibarr/update/update_service.dart';

class _SettingsStore extends MetadataSettingsStore {
  _SettingsStore(this.settings);

  final MetadataSettings settings;

  @override
  Future<MetadataSettings> load() async => settings;
}

class _MemoryPreferenceStorage implements PlayerPreferenceStorage {
  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<void> delete(String key) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const secureChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );
  const packageInfoChannel = MethodChannel(
    'dev.fluttercommunity.plus/package_info',
  );
  const ua = 'ExamplePlayer/4.2 (TV)';

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureChannel, (call) async => null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(packageInfoChannel, (call) async {
          return <String, String>{
            'appName': 'zanzibarr',
            'packageName': 'com.zanzibarr.zanzibarr',
            'version': '1.4.0',
            'buildNumber': '5',
          };
        });
    await HttpUserAgentStore(apply: (_) async {}).save(ua);
  });

  tearDown(() async {
    await HttpUserAgentStore(apply: (_) async {}).save('');
  });

  test('katalog isteğinde özel UA ve Bearer birlikte korunur', () async {
    final service = CatalogService(
      store: _SettingsStore(
        const MetadataSettings(tmdbApiKey: 'eyJhbGciOi.token'),
      ),
      client: MockClient((request) async {
        expect(request.headers['User-Agent'], ua);
        expect(request.headers['Authorization'], 'Bearer eyJhbGciOi.token');
        return http.Response(
          jsonEncode({'results': <Object>[]}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    await service.popularMovies(language: 'en-US');
  });

  test('TMDB ve OMDb metadata isteklerine aynı özel UA uygulanır', () async {
    final headers = <Map<String, String>>[];
    final service = MetadataService(
      store: _SettingsStore(
        const MetadataSettings(
          tmdbApiKey: 'eyJhbGciOi.token',
          omdbApiKey: 'OMDB',
        ),
      ),
      client: MockClient((request) async {
        headers.add(request.headers);
        final body = switch (request.url.host) {
          'api.themoviedb.org' when request.url.path.startsWith('/3/search/') =>
            {
              'results': [
                {
                  'id': 27205,
                  'title': 'Inception',
                  'release_date': '2010-07-15',
                },
              ],
            },
          'api.themoviedb.org' => {
            'id': 27205,
            'title': 'Inception',
            'release_date': '2010-07-15',
            'external_ids': {'imdb_id': 'tt1375666'},
          },
          'www.omdbapi.com' => {
            'Response': 'True',
            'imdbRating': '8.8',
            'imdbVotes': '2,500,000',
          },
          _ => <String, Object?>{},
        };
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
      persistCache: false,
    );

    await service.lookup(releaseTitle: 'Inception.2010.1080p', year: 2010);

    expect(headers.length, 3);
    for (final header in headers) {
      expect(header['User-Agent'], ua);
    }
    expect(
      headers.any(
        (header) => header['Authorization'] == 'Bearer eyJhbGciOi.token',
      ),
      isTrue,
    );
  });

  test('GitHub güncelleme kontrolü özel UA gönderir', () async {
    final service = UpdateService(
      client: MockClient((request) async {
        expect(request.headers['User-Agent'], ua);
        return http.Response(
          jsonEncode({
            'tag_name': 'v9.9.9',
            'html_url': 'https://example.com/release',
            'body': 'notes',
            'assets': <Object>[],
          }),
          200,
        );
      }),
      storage: _MemoryPreferenceStorage(),
    );

    expect(await service.checkForUpdate(), isNotNull);
  });

  test('loopback moviehash isteğinde UA ve Range korunur', () async {
    final hasher = OpenSubtitlesHasher(
      client: MockClient((request) async {
        expect(request.headers['User-Agent'], ua);
        expect(request.headers['Range'], 'bytes=0-3');
        return http.Response.bytes([1, 2, 3, 4], 206);
      }),
    );

    final hash = await hasher.hashOfStream(
      streamUrl: 'http://127.0.0.1:8123/video.mkv',
      streamSize: 4,
    );
    expect(hash, isNotNull);
  });

  testWidgets('katalog ve metadata posterleri özel UA kullanır', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            CatalogPoster(
              path: 'https://example.com/poster.jpg',
              icon: Icons.movie,
            ),
            MetadataPoster(url: 'https://example.com/detail.jpg'),
          ],
        ),
      ),
    );

    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(images.length, 2);
    for (final image in images) {
      expect((image.image as NetworkImage).headers, {'User-Agent': ua});
    }
  });
}

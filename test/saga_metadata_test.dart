import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zanzibarr/catalog/catalog_service.dart';
import 'package:zanzibarr/library/saga_metadata.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';

class _Settings extends MetadataSettingsStore {
  @override
  Future<MetadataSettings> load() async =>
      const MetadataSettings(tmdbApiKey: 'TESTPASS123');
}

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, Object?> _movie(int id, {String? language, bool poster = true}) => {
  'id': id,
  'title': 'Film $id ${language ?? 'es-ES'}',
  'original_title': 'Film $id',
  'release_date': '2020-01-01',
  'poster_path': poster ? '/film$id.jpg' : null,
};

SagaMetadataLoader _loader(MetadataService metadata, http.Client client) =>
    SagaMetadataLoader(
      metadata: metadata,
      createCatalog: () => CatalogService(store: _Settings(), client: client),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('large curated saga loads every ID progressively with bounded concurrency', () async {
    final held = Completer<void>();
    final firstStarted = Completer<void>();
    final beyondOldLimit = Completer<void>();
    var active = 0;
    var peak = 0;
    final seen = <int>[];
    final client = MockClient((request) async {
      final id = int.parse(request.url.pathSegments.last);
      seen.add(id);
      active++;
      if (active > peak) peak = active;
      if (id == 1) {
        firstStarted.complete();
        await held.future;
      }
      active--;
      return _json(_movie(id));
    });
    final metadata = MetadataService(
      store: _Settings(), client: client, persistCache: false,
    );
    addTearDown(metadata.dispose);
    final results = <int, MediaMetadata>{};
    final loader = _loader(metadata, client);
    final ids = List.generate(38, (i) => i + 1);
    final loading = loader.load(
      ids: [...ids, 38, -123],
      language: 'es-ES',
      onTitle: (id, value) {
        results[id] = value;
        if (id > 16 && !beyondOldLimit.isCompleted) beyondOldLimit.complete();
      },
    );
    await firstStarted.future;
    try {
      await beyondOldLimit.future.timeout(const Duration(seconds: 5));
      expect(results.containsKey(1), isFalse);
      expect(results.keys.any((id) => id > 16), isTrue);
    } finally {
      held.complete();
    }
    await loading;
    expect(results.keys, unorderedEquals(ids));
    expect(seen, unorderedEquals(ids));
    expect(peak, lessThanOrEqualTo(3));
    expect(results[38]!.posterUrl(), endsWith('/film38.jpg'));

    // Reopening fills every row from the shared exact-ID cache.
    seen.clear();
    results.clear();
    await loader.load(
      ids: ids, language: 'es-ES',
      onTitle: (id, value) => results[id] = value,
    );
    expect(seen, isEmpty);
    expect(results.length, 38);
  });

  test('collection gaps and incomplete posters use exact-ID fallback; retry failures', () async {
    final seen = <String>[];
    var failThree = true;
    final client = MockClient((request) async {
      final path = request.url.path;
      seen.add(path);
      if (path == '/3/collection/100') {
        return _json({'parts': [
          _movie(1), _movie(2, poster: false), _movie(999),
        ]});
      }
      final id = int.parse(request.url.pathSegments.last);
      if (id == 3 && failThree) return http.Response('{}', 503);
      if (id == 2) {
        return _json({
          ..._movie(2, poster: false),
          'images': {'posters': [
            {'file_path': '/english.jpg', 'iso_639_1': 'en', 'vote_average': 8},
          ]},
        });
      }
      return _json(_movie(id));
    });
    final metadata = MetadataService(
      store: _Settings(), client: client, persistCache: false,
    );
    addTearDown(metadata.dispose);
    final loader = _loader(metadata, client);
    final results = <int, MediaMetadata>{};
    Future<void> run() => loader.load(
      ids: [1, 2, 3], language: 'es-ES', collectionId: 100,
      onTitle: (id, value) => results[id] = value,
    );
    await run();
    expect(results.keys, unorderedEquals([1, 2]));
    expect(results[2]!.title, 'Film 2 es-ES');
    expect(results[2]!.posterPath, '/english.jpg');
    expect(seen, unorderedEquals([
      '/3/collection/100', '/3/movie/2', '/3/movie/3',
    ]));

    failThree = false;
    seen.clear();
    await run();
    expect(results.keys, unorderedEquals([1, 2, 3]));
    expect(seen, unorderedEquals(['/3/collection/100', '/3/movie/3']));
  });

  test('partial old by-ID cache is refreshed; language and exact ID are preserved', () async {
    final seen = <String>[];
    var includePoster = false;
    final client = MockClient((request) async {
      final language = request.url.queryParameters['language']!;
      seen.add(language);
      return _json(_movie(1, language: language, poster: includePoster));
    });
    final metadata = MetadataService(
      store: _Settings(), client: client, persistCache: false,
    );
    addTearDown(metadata.dispose);
    await metadata.lookupById(tmdbId: 1, language: 'es-ES');
    includePoster = true;
    final localized = <String, MediaMetadata>{};
    for (final language in ['es-ES', 'en-US']) {
      await _loader(metadata, client).load(
        ids: [1], language: language,
        onTitle: (_, value) => localized[language] = value,
      );
    }
    expect(localized['es-ES']!.posterPath, '/film1.jpg');
    expect(localized['en-US']!.title, 'Film 1 en-US');
    expect(seen, ['es-ES', 'es-ES', 'en-US']);
  });

  test('collection and exact-ID artwork metadata survive a new service on disk', () async {
    final directory = await Directory.systemTemp.createTemp('marea-saga-test');
    addTearDown(() => directory.delete(recursive: true));
    final client = MockClient((request) async {
      if (request.url.path == '/3/collection/100') {
        return _json({'parts': [_movie(1)]});
      }
      return _json(_movie(2));
    });
    final metadata = MetadataService(
      store: _Settings(), client: client, cacheDir: directory,
    );
    addTearDown(metadata.dispose);
    await _loader(metadata, client).load(
      ids: [1, 2], language: 'es-ES', collectionId: 100,
      onTitle: (_, _) {},
    );
    // The existing metadata store debounces its atomic write by two seconds.
    final file = File('${directory.path}/tmdb_cache_v2.json');
    for (var i = 0; i < 80 && !await file.exists(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(await file.exists(), isTrue);
    var requests = 0;
    final offline = MockClient((_) async {
      requests++;
      return http.Response('{}', 503);
    });
    final restored = MetadataService(
      store: _Settings(), client: offline, cacheDir: directory,
    );
    addTearDown(restored.dispose);
    final results = <int, MediaMetadata>{};
    await _loader(restored, offline).load(
      ids: [1, 2], language: 'es-ES', collectionId: 100,
      onTitle: (id, value) => results[id] = value,
    );
    expect(requests, 0);
    expect(results.keys, unorderedEquals([1, 2]));
    expect(results[1]!.posterPath, '/film1.jpg');
    expect(results[2]!.posterPath, '/film2.jpg');
  });
}

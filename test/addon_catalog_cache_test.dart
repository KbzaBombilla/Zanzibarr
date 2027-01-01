import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zanzibarr/library/addon_catalog_cache.dart';
import 'package:zanzibarr/library/addon_catalog_client.dart';
import 'package:zanzibarr/library/addon_catalog_session.dart';
import 'package:zanzibarr/library/addon_vps_catalog.dart';

const _manifestUrl = 'https://catalog.example/private-fixture-token/manifest.json';
const _storage = FlutterSecureStorage();
const _accountKey = 'marea.accounts.session.v1';

http.Response _json(Object value, {int status = 200, Map<String,String> headers = const {}}) =>
    http.Response(jsonEncode(value), status, headers: {'content-type': 'application/json', ...headers});

Map<String, dynamic> _manifest({bool skip = true}) => {
  'name': 'Fixture',
  'resources': ['catalog', 'stream'],
  'catalogs': [
    {'type': 'movie', 'id': 'all', 'name': 'All',
      if (skip) 'extra': [{'name': 'skip'}]},
    {'type': 'series', 'id': 'search', 'name': 'Search',
      'extra': [{'name': 'search', 'isRequired': true}, {'name': 'skip'}]},
  ],
};

Map<String, dynamic> _meta(String id, {String? poster}) => {
  'id': 'fixture:$id', 'type': 'movie', 'name': 'Fixture $id',
  if (poster != null) 'poster': poster,
};

Map<String, dynamic> _page(List<Map<String, dynamic>> values) => {'metas': values};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('private server snapshot survives reopen/304 and failures without browse traffic', () async {
    FlutterSecureStorage.setMockInitialValues({addonManifestStorageKey: _manifestUrl});
    final uri = Uri.parse(_manifestUrl);
    final scope = await addonLocalScope(uri, _storage);
    await AddonVpsConfig('https://vps.example', 'fixture_token').save(_storage, scope);
    final dir = Directory.systemTemp.createTempSync('marea_vps_cache_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = AddonCatalogCache(directory: dir);
    var providerPages = 0;
    final provider = AddonCatalogClient(client: MockClient((req) async {
      if (req.url.path.endsWith('manifest.json')) {
        return _json({
          'name': 'Fixture',
          'resources': ['catalog', 'stream'],
          'catalogs': [
            {'id': 'all', 'type': 'movie', 'name': 'All', 'extra': [{'name': 'skip'}]},
            {'id': 'subset', 'type': 'movie', 'name': 'Subset'},
            {'id': 'all', 'type': 'series', 'name': 'All', 'extra': [{'name': 'skip'}]},
          ],
        });
      }
      providerPages++;
      return _json(_page([]));
    }));
    final source = AddonVpsCatalogClient.sourceKey(uri);
    var mode = 0;
    var requests = 0;
    final server = AddonVpsCatalogClient(client: MockClient((req) async {
      requests++;
      expect(req.url.path, '/v1/catalog/$source/snapshot');
      expect(req.headers['Authorization'], 'Bearer fixture_token');
      if (mode == 1) {
        expect(req.headers['If-None-Match'], '"v1"');
        return http.Response('', 304);
      }
      if (mode == 2) return http.Response('', 401);
      if (mode == 5) throw const SocketException('offline');
      return _json({
        'sourceKey': mode == 3 ? 'wrong' : source,
        'version': 'v1',
        'updatedAt': '2026-12-30T00:00:00Z',
        'complete': {'movies': true, 'series': mode != 4},
        'catalogIds': {'movies': mode == 6 ? 'wrong' : 'all', 'series': 'all'},
        'movies': [_meta('1')],
        'series': [{'id': 'fixture:series', 'type': 'series', 'name': 'Series'}],
      }, headers: {'etag': '"v1"'});
    }));
    final a = AddonCatalogSession(client: provider, cache: cache, vpsClient: server,
      pageInterval: Duration.zero);
    await a.restore();
    await a.syncCatalogs();
    expect(a.knownTitles('movie').single.id, 'fixture:1');
    expect(a.knownTitles('series').single.id, 'fixture:series');
    a.dispose();
    final b = AddonCatalogSession(client: provider, cache: cache, vpsClient: server,
      pageInterval: Duration.zero);
    addTearDown(b.dispose);
    await b.restore();
    expect(b.knownTitles('movie').single.id, 'fixture:1');
    mode = 1;
    await b.syncCatalogs();
    for (mode = 2; mode <= 6; mode++) {
      await b.syncCatalogs(refresh: true);
      expect(b.knownTitles('movie').single.id, 'fixture:1');
      expect(b.knownTitles('series').single.id, 'fixture:series');
    }
    expect(requests, 7);
    expect(providerPages, 0);
    final subset = b.manifest!.catalogs.firstWhere((c) => c.id == 'subset');
    await b.select('movie', subset);
    expect(providerPages, 1);
    expect(b.selected['movie']?.id, 'subset');
    expect(b.knownTitles('movie'), isEmpty);
    mode = 0;
    await b.syncCatalogs(refresh: true);
    expect(b.selected['movie']?.id, 'subset');
    expect(b.knownTitles('movie'), isEmpty);
    expect(b.knownTitles('series').single.id, 'fixture:series');
  });

  test('automatically advances declared pages and persists the cursor, never stream/search resources', () async {
    FlutterSecureStorage.setMockInitialValues({addonManifestStorageKey: _manifestUrl});
    final dir = Directory.systemTemp.createTempSync('marea_catalog_cache_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = AddonCatalogCache(directory: dir);
    final calls = <String>[];
    final client = AddonCatalogClient(client: MockClient((req) async {
      calls.add(req.url.path);
      if (req.url.path.endsWith('manifest.json')) return _json(_manifest());
      if (req.url.path.endsWith('skip=2.json')) {
        return _json(_page([_meta('3', poster: 'https://image.tmdb.org/t/p/w342/poster.jpg')]));
      }
      if (req.url.path.endsWith('skip=3.json')) return _json(_page([]));
      return _json(_page([_meta('1', poster: 'https://private.example/a?token=unsafe'), _meta('2')]));
    }));
    final first = AddonCatalogSession(client: client, cache: cache,
      maxPagesPerSync: 1, pageInterval: Duration.zero);
    await first.restore();
    await first.syncCatalogs();
    expect(first.knownTitles('movie').map((i) => i.id), ['fixture:1', 'fixture:2']);
    expect(first.next['movie'], 2);
    expect(calls, hasLength(2));
    first.dispose();

    final second = AddonCatalogSession(client: client, cache: cache, pageInterval: Duration.zero);
    addTearDown(second.dispose);
    await second.restore();
    expect(second.knownTitles('movie'), hasLength(2));
    expect(second.next['movie'], 2);
    await second.syncCatalogs();
    expect(second.knownTitles('movie'), hasLength(3));
    expect(second.next['movie'], isNull);
    expect(calls, [
      '/private-fixture-token/manifest.json',
      '/private-fixture-token/catalog/movie/all.json',
      '/private-fixture-token/manifest.json',
      '/private-fixture-token/catalog/movie/all/skip=2.json',
      '/private-fixture-token/catalog/movie/all/skip=3.json',
    ]);
    final serialized = jsonEncode(await cache.read(second.scopeKey!));
    expect(serialized, isNot(contains('private-fixture-token')));
    expect(serialized, isNot(contains('private.example')));
    expect(serialized, isNot(contains('/stream/')));
    expect(serialized, contains('image.tmdb.org'));
  });

  test('cached snapshot survives offline and refresh only replaces at true end', () async {
    FlutterSecureStorage.setMockInitialValues({addonManifestStorageKey: _manifestUrl});
    final dir = Directory.systemTemp.createTempSync('marea_catalog_refresh_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = AddonCatalogCache(directory: dir);
    var phase = 0;
    final gate = Completer<void>();
    final reached = Completer<void>();
    final client = AddonCatalogClient(client: MockClient((req) async {
      if (req.url.path.endsWith('manifest.json')) {
        return phase == 1 ? _json({}, status: 503) : _json(_manifest());
      }
      if (req.url.path.endsWith('skip=1.json')) {
        if (phase == 2) {
          if (!reached.isCompleted) reached.complete();
          await gate.future;
        }
        return _json(_page([]));
      }
      return _json(_page([_meta(phase == 2 ? 'new' : 'old')]));
    }));
    final first = AddonCatalogSession(client: client, cache: cache, pageInterval: Duration.zero);
    await first.restore();
    await first.syncCatalogs();
    expect(first.knownTitles('movie').single.id, 'fixture:old');
    first.dispose();
    phase = 1;
    final offline = AddonCatalogSession(client: client, cache: cache, pageInterval: Duration.zero);
    await offline.restore();
    expect(offline.knownTitles('movie').single.id, 'fixture:old');
    expect(offline.connectionError, isNotNull);
    expect(offline.manifest?.supports('stream','movie','fixture:old'), isFalse);
    offline.dispose();
    phase = 2;
    final next = AddonCatalogSession(client: client, cache: cache,
        pageInterval: Duration.zero, refreshAfter: Duration.zero);
    addTearDown(next.dispose);
    await next.restore();
    final sync = next.syncCatalogs(refresh: true);
    await reached.future;
    expect(next.knownTitles('movie').map((i) => i.id), containsAll(['fixture:old','fixture:new']));
    gate.complete();
    await sync;
    expect(next.knownTitles('movie').single.id, 'fixture:new');
  });

  test('rate-limit cooldown is durable', () async {
    FlutterSecureStorage.setMockInitialValues({addonManifestStorageKey: _manifestUrl});
    final dir = Directory.systemTemp.createTempSync('marea_catalog_limit_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = AddonCatalogCache(directory: dir);
    var calls = 0;
    final client = AddonCatalogClient(client: MockClient((req) async {
      calls++;
      if (req.url.path.endsWith('manifest.json')) return _json(_manifest());
      if (req.url.path.endsWith('skip=1.json')) {
        return _json({}, status: 429, headers:{'retry-after':'3600'});
      }
      return _json(_page([_meta('1')]));
    }));
    final first = AddonCatalogSession(client: client, cache: cache, pageInterval: Duration.zero);
    await first.restore();
    await first.syncCatalogs();
    expect(first.knownTitles('movie'), hasLength(1));
    expect(first.next['movie'], 1);
    expect(calls, 3);
    first.dispose();
    final next = AddonCatalogSession(client: client, cache: cache, pageInterval: Duration.zero);
    addTearDown(next.dispose);
    await next.restore();
    await next.syncCatalogs();
    expect(next.knownTitles('movie'), hasLength(1));
    expect(next.connectionError, contains('límite'));
    expect(calls, 3);
  });

  test('same addon URL cannot cross an account session boundary', () async {
    String account(String id) => jsonEncode({'endpoint': 'https://accounts.example',
      'token': List.filled(64,'a').join(), 'sessionId': id});
    FlutterSecureStorage.setMockInitialValues({
      addonManifestStorageKey: _manifestUrl,
      _accountKey: account('11111111-1111-1111-1111-111111111111'),
    });
    final dir = Directory.systemTemp.createTempSync('marea_catalog_scope_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = AddonCatalogCache(directory: dir);
    final client = AddonCatalogClient(client: MockClient((req) async {
      if (req.url.path.endsWith('manifest.json')) return _json(_manifest(skip:false));
      return _json(_page([_meta('account-a')]));
    }));
    final session = AddonCatalogSession(client: client, cache: cache, pageInterval: Duration.zero);
    addTearDown(session.dispose);
    await session.restore();
    await session.syncCatalogs();
    final priorScope = session.scopeKey;
    expect(session.knownTitles('movie'), hasLength(1));
    await _storage.write(key: _accountKey,
      value: account('22222222-2222-2222-2222-222222222222'));
    await session.restoreIfChanged();
    expect(session.scopeKey, isNot(priorScope));
    expect(session.knownTitles('movie'), isEmpty);
  });
  test('a completed 1590-title snapshot reopens complete instead of resetting to the first page', () async {
    FlutterSecureStorage.setMockInitialValues({addonManifestStorageKey: _manifestUrl});
    final dir = Directory.systemTemp.createTempSync('marea_catalog_large_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = AddonCatalogCache(directory: dir);
    var pages = 0;
    final client = AddonCatalogClient(client: MockClient((req) async {
      if (req.url.path.endsWith('manifest.json')) return _json(_manifest());
      pages++;
      final skip = int.tryParse(RegExp(r'skip=(\d+)').firstMatch(req.url.path)?.group(1) ?? '') ?? 0;
      final count = (1590 - skip).clamp(0, 400).toInt();
      return _json(_page(List.generate(count, (i) => _meta('${skip + i}'))));
    }));
    final first = AddonCatalogSession(client: client, cache: cache, pageInterval: Duration.zero);
    await first.restore();
    await first.syncCatalogs();
    expect(first.knownTitles('movie'), hasLength(1590));
    expect(pages, 5);
    first.dispose();
    final next = AddonCatalogSession(client: client, cache: cache, pageInterval: Duration.zero);
    addTearDown(next.dispose);
    await next.restore();
    expect(next.knownTitles('movie'), hasLength(1590));
    await next.syncCatalogs();
    expect(next.knownTitles('movie'), hasLength(1590));
    expect(pages, 5);
  });

  test('movie and series browse catalogs alternate, finish, and both reopen complete', () async {
    FlutterSecureStorage.setMockInitialValues({addonManifestStorageKey: _manifestUrl});
    final dir = Directory.systemTemp.createTempSync('marea_catalog_both_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = AddonCatalogCache(directory: dir);
    final calls = <String>[];
    final client = AddonCatalogClient(client: MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('manifest.json')) {
        return _json({
          'name':'Fixture', 'resources':['catalog'],
          'catalogs': [
            for (final type in ['movie','series'])
              {'type':type,'id':'all','name':'All','extra':[{'name':'skip'}]},
          ],
        });
      }
      calls.add(path.substring(path.indexOf('/catalog/')));
      final series = path.contains('/series/');
      final type = series ? 'series' : 'movie';
      final total = series ? 2 : 3;
      final size = series ? 1 : 2;
      final skip = int.tryParse(RegExp(r'skip=(\d+)').firstMatch(path)?.group(1) ?? '') ?? 0;
      final count = (total - skip).clamp(0, size).toInt();
      return _json(_page(List.generate(count, (i) => {
        'id': 'fixture:$type:${skip + i}', 'type': type, 'name': 'Fixture $type ${skip + i}',
      })));
    }));
    final first = AddonCatalogSession(client:client, cache:cache, pageInterval:Duration.zero);
    await first.restore();
    await first.syncCatalogs();
    expect(first.knownTitles('movie'), hasLength(3));
    expect(first.knownTitles('series'), hasLength(2));
    expect(first.next['movie'], isNull);
    expect(first.next['series'], isNull);
    expect(calls, [
      '/catalog/movie/all.json',
      '/catalog/series/all.json',
      '/catalog/movie/all/skip=2.json',
      '/catalog/series/all/skip=1.json',
      '/catalog/movie/all/skip=3.json',
      '/catalog/series/all/skip=2.json',
    ]);
    first.dispose();

    final reopened = AddonCatalogSession(client:client, cache:cache, pageInterval:Duration.zero);
    addTearDown(reopened.dispose);
    await reopened.restore();
    expect(reopened.knownTitles('movie'), hasLength(3));
    expect(reopened.knownTitles('series'), hasLength(2));
    await reopened.syncCatalogs();
    expect(calls, hasLength(6));
  });

  test('automatic pagination stops when a provider repeats the same page', () async {
    FlutterSecureStorage.setMockInitialValues({addonManifestStorageKey: _manifestUrl});
    final dir = Directory.systemTemp.createTempSync('marea_catalog_repeat_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = AddonCatalogCache(directory: dir);
    final calls = <String>[];
    late AddonCatalogSession first;
    List<AddonTitle>? prior;
    final client = AddonCatalogClient(client: MockClient((req) async {
      if (req.url.path.endsWith('manifest.json')) return _json(_manifest());
      calls.add(req.url.path);
      if (req.url.path.contains('/skip=')) prior = first.knownTitles('movie');
      return _json(_page([_meta('1'),_meta('2')]));
    }));
    first = AddonCatalogSession(client:client, cache:cache, pageInterval:Duration.zero);
    await first.restore();
    await first.syncCatalogs();
    expect(first.knownTitles('movie'), hasLength(2));
    expect(first.next['movie'], isNull);
    expect(identical(prior, first.knownTitles('movie')), isTrue);
    expect(calls, [
      '/private-fixture-token/catalog/movie/all.json',
      '/private-fixture-token/catalog/movie/all/skip=2.json',
    ]);
    first.dispose();
    final reopened = AddonCatalogSession(client:client, cache:cache,pageInterval:Duration.zero);
    addTearDown(reopened.dispose);
    await reopened.restore();
    await reopened.syncCatalogs();
    expect(reopened.knownTitles('movie'), hasLength(2));
    expect(calls, hasLength(2));
  });

  test('explicit search waits for an in-flight browse page, honors distinct declared search catalogs, and resumes cursor', () async {
    FlutterSecureStorage.setMockInitialValues({addonManifestStorageKey: _manifestUrl});
    final dir = Directory.systemTemp.createTempSync('marea_catalog_search_priority_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = AddonCatalogCache(directory: dir);
    final calls = <String>[];
    final started = Completer<void>();
    final release = Completer<void>();
    final client = AddonCatalogClient(client: MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('manifest.json')) {
        return _json({
          'name':'Fixture', 'resources':['catalog'],
          'catalogs': [
            {'type':'movie','id':'all','name':'All','extra':[{'name':'skip'}]},
            {'type':'movie','id':'lookup','name':'Search','extra':[{'name':'search','isRequired':true}]},
            {'type':'series','id':'all','name':'All','extra':[{'name':'skip'},{'name':'search'}]},
          ],
        });
      }
      calls.add(path.substring(path.indexOf('/catalog/')));
      if (path.endsWith('/movie/all.json')) {
        started.complete();
        await release.future;
        return _json(_page([_meta('cached-movie')]));
      }
      if (path.endsWith('/movie/lookup/search=Needle.json')) {
        return _json(_page([_meta('uncached-result')]));
      }
      if (path.endsWith('/series/all/search=Needle.json')) {
        return _json(_page([{'id':'fixture:uncached-series','type':'series','name':'Needle series'}]));
      }
      if (path.contains('/skip=') || path.endsWith('/series/all.json')) return _json(_page([]));
      return _json({}, status:400);
    }));
    final session = AddonCatalogSession(client:client, cache:cache, pageInterval:Duration.zero);
    addTearDown(session.dispose);
    await session.restore();
    final scan = session.syncCatalogs();
    await started.future;
    final superseded = session.searchCatalogs('Obsolete');
    final search = session.searchCatalogs('Needle');
    expect(session.searching, isTrue);
    expect(calls, ['/catalog/movie/all.json']);
    release.complete();
    await superseded;
    await search;
    await scan;
    // The restarted browse pass is intentionally asynchronous.
    if (session.syncing || session.searching || session.busy.isNotEmpty) {
      final settled = Completer<void>();
      void check() {
        if (!session.syncing && !session.searching && session.busy.isEmpty &&
            !settled.isCompleted) settled.complete();
      }
      session.addListener(check);
      check();
      await settled.future;
      session.removeListener(check);
    }
    expect(calls.take(3), [
      '/catalog/movie/all.json',
      '/catalog/movie/lookup/search=Needle.json',
      '/catalog/series/all/search=Needle.json',
    ]);
    expect(calls, contains('/catalog/movie/all/skip=1.json'));
    expect(calls.where((path) => path == '/catalog/movie/all.json'), hasLength(1));
    expect(calls.where((path) => path.contains('Obsolete')), isEmpty);
    expect(session.selected['movie']?.id, 'all');
    expect(session.selected['series']?.id, 'all');
    expect(session.knownTitles('movie').map((item) => item.id), contains('fixture:uncached-result'));
    expect(session.knownTitles('series').map((item) => item.id), contains('fixture:uncached-series'));
    expect(jsonEncode(await cache.read(session.scopeKey!)), isNot(contains('Needle')));
  });

  test('a queued search never runs after the in-flight provider request returns rate limited', () async {
    FlutterSecureStorage.setMockInitialValues({addonManifestStorageKey: _manifestUrl});
    final dir = Directory.systemTemp.createTempSync('marea_catalog_search_limit_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = AddonCatalogCache(directory: dir);
    final started = Completer<void>();
    final release = Completer<void>();
    final calls = <String>[];
    final client = AddonCatalogClient(client: MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('manifest.json')) {
        return _json({'name':'Fixture', 'resources':['catalog'], 'catalogs': [
          {'type':'movie','id':'all','name':'All','extra':[{'name':'skip'},{'name':'search'}]},
        ]});
      }
      calls.add(path);
      if (path.endsWith('/all.json')) {
        started.complete();
        await release.future;
        return _json({},status:429,headers:{'retry-after':'3600'});
      }
      return _json({},status:400);
    }));
    final session = AddonCatalogSession(client:client,cache:cache,pageInterval:Duration.zero);
    addTearDown(session.dispose);
    await session.restore();
    final scan = session.syncCatalogs();
    await started.future;
    final search = session.searchCatalogs('Needle');
    release.complete();
    await scan;
    await search;
    expect(calls, hasLength(1));
    expect(session.errors['movie'], contains('límite'));
    expect(session.searching, isFalse);
  });

  test('explicit search falls back to known metadata if no search resource is advertised', () async {
    FlutterSecureStorage.setMockInitialValues({addonManifestStorageKey: _manifestUrl});
    final dir = Directory.systemTemp.createTempSync('marea_catalog_no_search_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final calls = <String>[];
    final client = AddonCatalogClient(client: MockClient((req) async {
      calls.add(req.url.path);
      if (req.url.path.endsWith('manifest.json')) {
        return _json({'name':'Fixture', 'resources':['catalog'], 'catalogs': [
          {'type':'movie','id':'all','name':'All'},
        ]});
      }
      return _json(_page([_meta('cached')]));
    }));
    final session = AddonCatalogSession(client:client,
      cache:AddonCatalogCache(directory:dir),pageInterval:Duration.zero);
    addTearDown(session.dispose);
    await session.restore();
    await session.syncCatalogs();
    await session.searchCatalogs('Needle');
    expect(session.knownTitles('movie').single.id, 'fixture:cached');
    expect(calls, [
      '/private-fixture-token/manifest.json',
      '/private-fixture-token/catalog/movie/all.json',
    ]);
  });

  test('large realistic catalog is durable above legacy combined size; configured movie and series limits persist without replay', () async {
    FlutterSecureStorage.setMockInitialValues({addonManifestStorageKey: _manifestUrl});
    final dir = Directory.systemTemp.createTempSync('marea_catalog_realistic_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = AddonCatalogCache(directory:dir);
    var pages = 0;
    final description = List.filled(15,
      'Ficha de referencia con descripción original, datos y sin enlaces privados. ').join();
    final client = AddonCatalogClient(client:MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('manifest.json')) {
        return _json({'name':'Fixture', 'resources':['catalog'], 'catalogs':[
          for (final type in ['movie','series'])
            {'type':type,'id':'all','name':'All','extra':[{'name':'skip'}]},
        ]});
      }
      pages++;
      final type = path.contains('/series/') ? 'series' : 'movie';
      final total = type == 'movie' ? 35098 : 15098;
      final cursor = int.tryParse(RegExp(r'skip=(\d+)').firstMatch(path)?.group(1) ?? '') ?? 0;
      final count = (total-cursor).clamp(0,1000).toInt();
      return _json(_page(List.generate(count,(i) => {
        'id':'fixture:$type:${cursor+i}', 'type':type, 'name':'Fixture $type ${cursor+i}',
        'description': 'Título ${cursor+i}: $description',
        'releaseInfo':'2024',
        'poster':'https://image.tmdb.org/t/p/w342/poster${cursor+i}.jpg',
      })));
    }));
    final first = AddonCatalogSession(client:client, cache:cache,pageInterval:Duration.zero);
    await first.restore();
    await first.syncCatalogs();
    expect(first.knownTitles('movie'),hasLength(35000));
    expect(first.knownTitles('series'),hasLength(15000));
    expect(first.isCapped('movie'),isTrue);
    expect(first.isCapped('series'),isTrue);
    expect(first.next['movie'],isNull);
    expect(first.next['series'],isNull);
    expect(first.cacheWarning,isNull);
    final raw = jsonEncode(await cache.read(first.scopeKey!));
    expect(utf8.encode(raw).length, greaterThan(AddonCatalogCache.maxBytes));
    final priorMovies = first.knownTitles('movie');
    final priorSeries = first.knownTitles('series');
    final before = pages;
    await first.syncCatalogs(refresh:true);
    await first.load('series');
    expect(pages,before);
    expect(identical(first.knownTitles('movie'),priorMovies),isTrue);
    expect(identical(first.knownTitles('series'),priorSeries),isTrue);
    first.dispose();

    final reopened = AddonCatalogSession(client:client,cache:cache,pageInterval:Duration.zero);
    addTearDown(reopened.dispose);
    await reopened.restore();
    expect(reopened.knownTitles('movie'),hasLength(35000));
    expect(reopened.knownTitles('series'),hasLength(15000));
    expect(reopened.isCapped('movie'),isTrue);
    expect(reopened.isCapped('series'),isTrue);
    await reopened.syncCatalogs();
    await reopened.syncCatalogs(refresh:true);
    await reopened.restoreIfChanged();
    expect(pages,before);
  }, timeout:const Timeout(Duration(minutes:4)));

  test('old 20k movie cap migrates once, preserves older series above new cap and search still works', () async {
    FlutterSecureStorage.setMockInitialValues({addonManifestStorageKey: _manifestUrl});
    final dir = Directory.systemTemp.createTempSync('marea_catalog_cap_migration_');
    addTearDown(() => dir.deleteSync(recursive:true));
    final cache = AddonCatalogCache(directory:dir);
    final calls = <String>[];
    final client = AddonCatalogClient(client:MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('manifest.json')) {
        return _json({'name':'Fixture', 'resources':['catalog'], 'catalogs':[
          for (final type in ['movie','series'])
            {'type':type,'id':'all','name':'All','extra':[{'name':'skip'},{'name':'search'}]},
        ]});
      }
      calls.add(path);
      final type = path.contains('/series/') ? 'series' : 'movie';
      if (path.contains('search=')) {
        return _json(_page([{'id':'fixture:remote:$type','type':type,'name':'Remote Needle'}]));
      }
      final cursor = int.tryParse(RegExp(r'skip=(\d+)').firstMatch(path)?.group(1) ?? '') ?? 0;
      final count = (20001-cursor).clamp(0,1000).toInt();
      return _json(_page(List.generate(count,(i) => {
        'id':'fixture:$type:${cursor+i}', 'type':type, 'name':'Fixture $type ${cursor+i}',
      })));
    }));
    final seed = AddonCatalogSession(client:client, cache:cache,pageInterval:Duration.zero);
    await seed.restore();
    final scope = seed.scopeKey!;
    seed.dispose();
    for (final type in ['movie','series']) {
      final catalog = AddonCatalog(type:type,id:'all',name:'All',search:true,skip:true,searchRequired:false);
      final count = type == 'movie' ? 20000 : 15005;
      await cache.writeType(scope,type,{
        'catalog':encodeCachedCatalog(catalog),
        'items':List.generate(count,(i)=>encodeCachedTitle(AddonTitle(
          id:'fixture:$type:$i',type:type,name:'Fixture $type $i'))),
        'cursor':null,'completedAt':DateTime.now().millisecondsSinceEpoch,
        'capped':type == 'movie','seen':<String>[],
      });
    }
    final session = AddonCatalogSession(client:client,cache:cache,pageInterval:Duration.zero);
    await session.restore();
    expect(session.knownTitles('movie'),hasLength(20000));
    expect(session.knownTitles('series'),hasLength(15005));
    await session.syncCatalogs();
    expect(session.knownTitles('movie'),hasLength(20001));
    expect(session.knownTitles('series'),hasLength(15005));
    expect(session.isCapped('movie'),isFalse);
    expect(session.isCapped('series'),isTrue);
    expect(calls.where((path)=>path.contains('/series/')),isEmpty);
    expect(calls.where((path)=>path.endsWith('/all.json')),hasLength(1));
    session.dispose();
    final reopened = AddonCatalogSession(client:client,cache:cache,pageInterval:Duration.zero);
    addTearDown(reopened.dispose);
    final before = calls.length;
    await reopened.restore();
    await reopened.syncCatalogs(refresh:true);
    expect(calls,hasLength(before));
    expect(reopened.knownTitles('movie'),hasLength(20001));
    expect(reopened.knownTitles('series'),hasLength(15005));
    await reopened.searchCatalogs('Needle');
    expect(reopened.knownTitles('movie').map((item)=>item.id),contains('fixture:remote:movie'));
    expect(reopened.knownTitles('series').map((item)=>item.id),contains('fixture:remote:series'));
    expect(calls,hasLength(before+2));
  }, timeout:const Timeout(Duration(minutes:4)));

  test('v2 per-type checkpoint overlays only its type and preserves valid v1 data', () async {
    final dir = Directory.systemTemp.createTempSync('marea_catalog_migration_');
    addTearDown(() => dir.deleteSync(recursive:true));
    final cache = AddonCatalogCache(directory:dir);
    final scope = List.filled(64,'a').join();
    Map<String,dynamic> row(String type,String id) {
      final catalog = AddonCatalog(type:type,id:'all',name:'All',search:false,skip:true,searchRequired:false);
      return {
        'catalog':encodeCachedCatalog(catalog),
        'items':[encodeCachedTitle(AddonTitle(id:id,type:type,name:'Fixture $id'))],
        'cursor':null, 'completedAt':DateTime.now().millisecondsSinceEpoch, 'seen':<String>[],
      };
    }
    final legacy = File('${dir.path}/marea_addon_catalog/v1/$scope.json');
    await legacy.parent.create(recursive:true);
    await legacy.writeAsString(jsonEncode({'version':1,'catalogs':{
      'movie':row('movie','old-movie'),'series':row('series','old-series'),
    }}));
    final old = await cache.read(scope);
    expect(old?['catalogs']['movie']['items'][0]['id'],'old-movie');
    await cache.writeType(scope,'movie',row('movie','new-movie'));
    final migrated = await cache.read(scope);
    expect(migrated?['catalogs']['movie']['items'][0]['id'],'new-movie');
    expect(migrated?['catalogs']['series']['items'][0]['id'],'old-series');
    expect(await legacy.exists(),isTrue);
  });

}

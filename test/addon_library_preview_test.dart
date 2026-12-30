import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zanzibarr/accounts/account_service.dart';
import 'package:zanzibarr/catalog/catalog_service.dart';
import 'package:zanzibarr/library/addon_catalog_client.dart';
import 'package:zanzibarr/library/addon_episode_watch.dart';
import 'package:zanzibarr/player/media_preferences.dart';
import 'package:zanzibarr/player/playback_history.dart';
import 'package:zanzibarr/library/addon_catalog_session.dart';
import 'package:zanzibarr/library/addon_library_preview.dart';
import 'package:zanzibarr/library/addon_title_details.dart';
import 'package:zanzibarr/library/quality_pills.dart';
import 'package:zanzibarr/player/player_launcher.dart';

const _url = 'https://addon.example/private-config/manifest.json';

Map<String, dynamic> _manifest() => {
  'name': 'Authorized test catalog',
  'resources': ['catalog'],
  'catalogs': [
    {'type': 'movie', 'id': 'recent', 'name': 'Recent',
      'extra': [{'name': 'skip'}]},
  ],
};

http.Response _json(Object value, [int status = 200]) =>
    http.Response(jsonEncode(value), status, headers: {'content-type': 'application/json'});

class _ProfileMemoryStorage implements PlayerPreferenceStorage {
  String active = 'profile-a';
  final profiles = <String, Map<String, String>>{};
  Map<String, String> get _values => profiles.putIfAbsent(active, () => {});

  @override
  Future<String?> read(String key) async => _values[key];
  @override
  Future<void> write(String key, String value) async { _values[key] = value; }
  @override
  Future<void> delete(String key) async { _values.remove(key); }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('validates HTTPS manifest URL and uses declared catalog only', () async {
    final calls = <Uri>[];
    final client = AddonCatalogClient(client: MockClient((request) async {
      calls.add(request.url);
      if (request.url.path.endsWith('/manifest.json')) return _json(_manifest());
      return _json({'metas': [
        {'id':'fixture:1','type':'movie','name':'Authorized sample'},
        {'id':'fixture:1','type':'movie','name':'Duplicate'},
      ]});
    }));
    expect(() => AddonCatalogClient.parseManifestUrl('https://addon.example/'), throwsA(isA<AddonCatalogException>()));
    expect(() => AddonCatalogClient.parseManifestUrl('http://addon.example/manifest.json'), throwsA(isA<AddonCatalogException>()));
    final uri = AddonCatalogClient.parseManifestUrl(_url);
    final manifest = await client.manifest(uri);
    final page = await client.page(uri, manifest.catalogs.single);
    expect(page.titles.single.name, 'Authorized sample');
    expect(page.nextSkip, 2);
    expect(calls.map((u) => u.path), [
      '/private-config/manifest.json',
      '/private-config/catalog/movie/recent.json',
    ]);
  });

  test('rate limit is surfaced and not retried', () async {
    var calls = 0;
    final client = AddonCatalogClient(client: MockClient((request) async {
      calls++;
      return _json({}, 429);
    }));
    await expectLater(client.manifest(AddonCatalogClient.parseManifestUrl(_url)),
      throwsA(isA<AddonCatalogException>().having((e) => e.message,'message',contains('límite'))));
    expect(calls, 1);
  });


  test('matches only stable IDs and media type, not a title collision', () {
    const title = AddonTitle(id: 'tt12345', type: 'movie', name: 'Same title', tmdbId: 7);
    expect(title.matches(mediaType: 'movie', imdb: 'tt12345'), isTrue);
    expect(title.matches(mediaType: 'movie', tmdb: 7), isTrue);
    expect(title.matches(mediaType: 'series', imdb: 'tt12345', tmdb: 7), isFalse);
    expect(title.matches(mediaType: 'movie', imdb: 'tt99999', tmdb: 7), isFalse);
    expect(title.matches(mediaType: 'movie'), isFalse);
  });

  test('paginates only declared catalogs and stops on a repeated page', () async {
    FlutterSecureStorage.setMockInitialValues({addonManifestStorageKey: _url});
    final calls = <Uri>[];
    final client = AddonCatalogClient(client: MockClient((request) async {
      calls.add(request.url);
      if (request.url.path.endsWith('/manifest.json')) return _json(_manifest());
      return _json({'metas': [
        {'id':'fixture:1','type':'movie','name':'First'},
      ]});
    }));
    final session = AddonCatalogSession(client: client);
    addTearDown(session.dispose);
    await session.restore();
    expect(calls, hasLength(1));
    expect(session.selected['movie']?.skip, isTrue);
    await session.load('movie');
    expect(session.next['movie'], 1);
    expect(session.knownTitles('movie').single.name, 'First');
    await session.load('movie', append: true);
    expect(session.titles['movie'], hasLength(1));
    expect(session.next['movie'], isNull);
    await session.load('movie', append: true);
    expect(calls, hasLength(3));
  });

  test('a provider without skip is not probed for hidden pages', () async {
    final calls = <Uri>[];
    final client = AddonCatalogClient(client: MockClient((request) async {
      calls.add(request.url);
      if (request.url.path.endsWith('/manifest.json')) {
        return _json({'name': 'Fixture', 'resources': ['catalog'], 'catalogs': [
          {'type':'movie','id':'all','name':'All'}
        ]});
      }
      return _json({'metas': List.generate(100, (i) =>
        {'id':'fixture:$i','type':'movie','name':'Sample $i'})});
    }));
    final uri = AddonCatalogClient.parseManifestUrl(_url);
    final manifest = await client.manifest(uri);
    final page = await client.page(uri, manifest.catalogs.single);
    expect(page.titles, hasLength(100));
    expect(page.nextSkip, isNull);
    await expectLater(client.page(uri, manifest.catalogs.single, skip: 100),
        throwsA(isA<AddonCatalogException>()));
    expect(calls, hasLength(2));
  });

  test('only selected declared resources resolve episodes and direct HTTPS media', () async {
    final calls = <Uri>[];
    final client = AddonCatalogClient(client: MockClient((request) async {
      calls.add(request.url);
      if (request.url.path.endsWith('/manifest.json')) {
        return _json({'name':'Fixture', 'resources': [
          'catalog',
          {'name':'meta','types':['series'],'idPrefixes':['fixture:']},
          {'name':'stream','types':['movie','series'],'idPrefixes':['fixture:']},
        ], 'catalogs': []});
      }
      if (request.url.path.contains('/meta/')) {
        return _json({'meta':{'id':'fixture:series','type':'series','videos':[
          {'id':'fixture:series:2:1','title':'Episode 1','season':2,'episode':1},
          {'id':'fixture:series:1:2','title':'Episode 2','season':1,'episode':2},
        ]}});
      }
      return _json({'streams':[
        {'url':'https://media.example/sample-1080.mp4','name':'1080p'},
        {'url':'https://media.example/sample-4k.mp4','name':'4K'},
        {'url':'http://media.example/unsafe.mp4','name':'Unsafe'},
        {'url':'https://media.example/sample-headers.mp4',
          'behaviorHints':{'proxyHeaders':{'request':{'Authorization':'fixture'}}}},
        {'infoHash':'fixture'},
      ]});
    }));
    final uri = AddonCatalogClient.parseManifestUrl(_url);
    final manifest = await client.manifest(uri);
    await expectLater(client.streams(uri, manifest, 'movie', 'other:1'),
        throwsA(isA<AddonCatalogException>()));
    expect(calls, hasLength(1));
    const series = AddonTitle(id:'fixture:series', type:'series', name:'Sample');
    final episodes = await client.episodes(uri, manifest, series);
    expect(episodes.map((e) => e.season), [1,2]);
    final streams = await client.streams(uri, manifest, 'series', episodes.first.id);
    expect(calls, hasLength(3));
    expect(calls.last.pathSegments, ['private-config','stream','series','fixture:series:1:2.json']);
    expect(streams.map((s) => s.quality), [2160,1080]);
  });

  test('automatic source choice prefers better announced resolution; library wins ties', () {
    final streams = [
      AddonStream(Uri.parse('https://media.example/1080.mp4'), '1080p'),
      AddonStream(Uri.parse('https://media.example/other.mp4'), 'Other'),
      AddonStream(Uri.parse('https://media.example/4k.mp4'), '4K'),
    ];
    expect(higherResolutionAddon(streams, 1080)?.quality, 2160);
    expect(higherResolutionAddon(streams, 2160), isNull);
    expect(higherResolutionAddon([streams[1]], 0), isNull);
  });

  test('stream quality shows only provider-announced metadata', () async {
    final client = AddonCatalogClient(client: MockClient((request) async => _json({
      'streams': [
        {'url':'https://media.example/first.mp4',
          'name':'2160p HDR10+ HEVC 51.1 GB'},
        {'url':'https://media.example/second.mp4','name':'1080p H.264',
          'behaviorHints': {'videoSize': 6 * (1 << 30)}},
        {'url':'https://media.example/4k-hdr.mp4','name':'HEVC'},
      ],
    })));
    final manifest = const AddonManifest('Fixture', [],
        resources: [AddonResource('stream', ['movie'], [])]);
    final streams = await client.streams(Uri.parse(_url), manifest, 'movie', 'fixture:1');
    expect(streams.map((s) => s.quality), [2160,1080,0]);
    expect(streams.first.hdrLabel, 'HDR10+');
    expect(streams.first.codecLabel, 'HEVC');
    expect(streams.first.announcedSizeLabel, '51.1 GB');
    expect(streams[1].codecLabel, 'H.264');
    expect(streams[1].announcedSizeBytes, 6 * (1 << 30));
    expect(streams.last.hdrLabel, isNull);
    expect(streams.last.announcedSizeLabel, isNull);
    expect(streams.last.announcedSizeBytes, isNull);
  });

  testWidgets('external movie details show library-style quality cards and choose without playing',
      (tester) async {
    final calls = <Uri>[];
    final client = AddonCatalogClient(client: MockClient((request) async {
      calls.add(request.url);
      return _json({'streams': [
        {'url':'https://media.example/4k.mp4','name':'4K HDR10 51.1 GB'},
        {'url':'https://media.example/1080a.mp4','name':'1080p 5.8 GB'},
        {'url':'https://media.example/1080b.mp4','name':'1080p alternate HEVC'},
      ]});
    }));
    final played = <Uri>[];
    Widget nzbBuilder({
      Key? key,
      required String nzbPath,
      String? initialEntryKey,
      tabProfile,
      VoidCallback? onRequestClose,
    }) => Text(nzbPath);
    PlayerLauncher.register(nzbBuilder, fileSelection: true,
      localVideoBuilder: (uri, onError) {
        played.add(uri);
        return const Text('Synthetic player');
      });
    addTearDown(() => PlayerLauncher.register(nzbBuilder, fileSelection: true));
    tester.view.physicalSize = const Size(390,844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const manifest = AddonManifest('Fixture', [],
        resources: [AddonResource('stream', ['movie'], [])]);
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: AddonTitleDetails(
        client: client, uri: Uri.parse(_url), manifest: manifest,
        title: const AddonTitle(id: 'fixture:movie', type: 'movie', name: 'External movie'),
        headerBuilder: (actions) => Padding(padding: const EdgeInsets.only(top: 80),
            child: actions),
      )));
      for (var i = 0; i < 100; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find.byType(MediaQualityPill).evaluate().length == 2) break;
      }
    });
    expect(calls, hasLength(1));
    expect(calls.single.pathSegments, ['private-config','stream','movie','fixture:movie.json']);
    expect(played, isEmpty);
    expect(find.text('4K'), findsOneWidget);
    expect(find.text('1080p'), findsOneWidget);
    expect(find.text('HDR10 · 51.1 GB'), findsOneWidget);
    expect(find.text('5.8 GB'), findsOneWidget);
    expect(find.text('Elegir calidad (2) ›'), findsOneWidget);
    final fourK = find.byKey(const ValueKey('addon-quality:2160:hdr'));
    final hd = find.byKey(const ValueKey('addon-quality:1080:standard'));
    expect(tester.widget<MediaQualityPill>(fourK).selected, isTrue);
    await tester.tap(hd);
    await tester.pumpAndSettle();
    expect(tester.widget<MediaQualityPill>(hd).selected, isTrue);
    expect(played, isEmpty);
    await tester.tap(find.text('Elegir calidad (2) ›'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1080p alternate HEVC'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seleccionar'));
    await tester.pumpAndSettle();
    expect(played, isEmpty);
    expect(calls, hasLength(1));
    expect(find.text('HEVC'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Reproducir'));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic player'), findsOneWidget);
    expect(played, [Uri.parse('https://media.example/1080b.mp4')]);
    expect(calls, hasLength(1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('external series gets quality metadata only for the selected episode',
      (tester) async {
    final calls = <Uri>[];
    final client = AddonCatalogClient(client: MockClient((request) async {
      calls.add(request.url);
      return _json({'streams': [
        {'url':'https://media.example/episode.mp4','name':'1080p'},
      ]});
    }));
    const manifest = AddonManifest('Fixture', [],
        resources: [AddonResource('stream', ['series'], [])]);
    const title = AddonTitle(id:'fixture:series', type:'series', name:'External series',
        episodes: [
          AddonEpisode('fixture:series:1:1','Pilot',1,1),
          AddonEpisode('fixture:series:1:2','Second',1,2),
        ]);
    await tester.pumpWidget(MaterialApp(home: AddonTitleDetails(
      client: client, uri: Uri.parse(_url), manifest: manifest, title: title,
    )));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('addon-episode:1:1')));
      for (var i = 0; i < 100; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find.byType(MediaQualityPill).evaluate().isNotEmpty) break;
      }
    });
    expect(calls, hasLength(1));
    expect(calls.single.pathSegments.last, 'fixture:series:1:1.json');
    expect(find.text('1080p'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Reproducir'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(calls, hasLength(1));
  });

  test('declared episode art, overview, dates and runtime are preserved without guesses', () async {
    final client = AddonCatalogClient(client: MockClient((req) async => _json({
      'meta': {'id': 'fixture:series', 'type': 'series', 'videos': [
        {'id':'fixture:1', 'title':'Pilot', 'season':1, 'episode':1,
          'thumbnail':'https://images.example/pilot.jpg',
          'overview':'Declared synopsis', 'released':'2021-02-03T00:00:00Z',
          'runtime':'42 min'},
        {'id':'fixture:2', 'season':1, 'episode':2,
          'thumbnail':'http://images.example/unsafe.jpg',
          'released':'2021-02-31', 'runtime':-4},
      ]},
    })));
    const manifest = AddonManifest('Fixture', [],
        resources: [AddonResource('meta', ['series'], [])]);
    const title = AddonTitle(id:'fixture:series', type:'series', name:'External series');
    final episodes = await client.episodes(Uri.parse(_url), manifest, title);
    expect(episodes.first.thumbnail, Uri.parse('https://images.example/pilot.jpg'));
    expect(episodes.first.overview, 'Declared synopsis');
    expect(episodes.first.airDate, '2021-02-03');
    expect(episodes.first.runtimeMinutes, 42);
    expect(episodes.first.titleAnnounced, isTrue);
    expect(episodes.last.titleAnnounced, isFalse);
    expect(episodes.last.thumbnail, isNull);
    expect(episodes.last.overview, isNull);
    expect(episodes.last.airDate, isNull);
    expect(episodes.last.runtimeMinutes, isNull);
  });

  test('external watched keys isolate provider, title, season, episode and active profile', () async {
    final storage = _ProfileMemoryStorage();
    final watchedStore = WatchedEpisodeStore(storage: storage);
    const manifest = AddonManifest('Fixture', [], id: 'public.fixture');
    const title = AddonTitle(id:'fixture:series', type:'series', name:'External series');
    const first = AddonEpisode('fixture:1','Pilot',1,1);
    const second = AddonEpisode('fixture:2','Second',1,2);
    AddonEpisodeWatchStore source(String url, AddonManifest m, AddonTitle t) =>
        AddonEpisodeWatchStore(manifestUri: Uri.parse(url), manifest: m, title: t,
            store: watchedStore);
    final watch = source('https://addon.example/secret-a/manifest.json', manifest, title);
    final key = watch.keyFor(first);
    expect(key, startsWith(AddonEpisodeWatchStore.prefix));
    expect(key, isNot(contains('secret-a')));
    const anonymous = AddonManifest('Fixture', []);
    expect(source('https://addon.example/secret-a/manifest.json',anonymous,title)
        .keyFor(first), isNot(source('https://addon.example/secret-b/manifest.json',
            anonymous,title).keyFor(first)));
    expect(source('https://addon.example/secret-b/manifest.json', manifest, title)
        .keyFor(first), key); // stable declared manifest ID, new configuration
    expect(source('https://other.example/secret-a/manifest.json', manifest, title)
        .keyFor(first), isNot(key));
    expect(source('https://addon.example/secret-a/manifest.json', manifest,
        const AddonTitle(id:'other:series',type:'series',name:'External series'))
        .keyFor(first), isNot(key));
    expect(watch.keyFor(second), isNot(key));
    expect(watch.keyFor(const AddonEpisode('fixture:3','Pilot',2,1)), isNot(key));
    await watchedStore.setPathsWatched({'/library/local.nzb':'Local'}, watched:true);
    await watch.setWatched([first], watched:true);
    expect(await watch.load(), {key});
    storage.active = 'profile-b';
    expect(await watch.load(), isEmpty);
    await watch.setWatched([second], watched:true);
    expect(await watch.load(), {watch.keyFor(second)});
    storage.active = 'profile-a';
    expect(await source('https://addon.example/secret-b/manifest.json',manifest,title)
        .load(), {key});
    await watch.setWatched([first], watched:false);
    expect(await watch.load(), isEmpty);
    expect((await watchedStore.load()).single.nzbPath, '/library/local.nzb');
    storage.active = 'profile-b';
    expect(await watch.load(), {watch.keyFor(second)});
    expect(jsonEncode(storage.profiles), isNot(contains('secret-a')));
    expect(jsonEncode(storage.profiles), isNot(contains('secret-b')));
  });

  testWidgets('series shows declared and exact season metadata, profile watched and no automatic streams',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({
      'metadata.enabled': 'true',
      'metadata.tmdbApiKey': 'fixture-only',
    });
    addTearDown(() => FlutterSecureStorage.setMockInitialValues({}));
    final catalogCalls = <Uri>[];
    final catalog = CatalogService(client: MockClient((req) async {
      catalogCalls.add(req.url);
      return _json({'episodes': [
        {'season_number':1,'episode_number':1,'name':'Official pilot',
          'overview':'Official synopsis','still_path':'/fixture.jpg',
          'air_date':'2021-02-03','runtime':41},
        {'season_number':1,'episode_number':99,'name':'Unavailable episode'},
      ]});
    }));
    addTearDown(catalog.dispose);
    final streams = <Uri>[];
    final client = AddonCatalogClient(client: MockClient((req) async {
      streams.add(req.url);
      return _json({'streams':[
        {'url':'https://media.example/episode.mp4','name':'1080p'},
      ]});
    }));
    final storage = _ProfileMemoryStorage();
    final watchedStore = WatchedEpisodeStore(storage: storage);
    const manifest = AddonManifest('Fixture', [], id:'public.fixture',
        resources:[AddonResource('stream',['series'],[])]);
    final title = AddonTitle(id:'fixture:series',type:'series',name:'External series',
        episodes:[
          const AddonEpisode('fixture:series:1:1','Episodio 1',1,1,titleAnnounced:false),
          AddonEpisode('fixture:series:1:2','Declared second',1,2,
              thumbnail:Uri.parse('https://images.example/second.jpg'),
              overview:'Declared synopsis',runtimeMinutes:38,airDate:'2021-02-10'),
          const AddonEpisode('fixture:series:2:1','Next season',2,1),
        ]);
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: AddonTitleDetails(
        client:client,uri:Uri.parse(_url),manifest:manifest,title:title,
        tmdbId:42,episodeCatalog:catalog,watchedStore:watchedStore,
      )));
      for (var i = 0; i < 100; i++) {
        await Future<void>.delayed(const Duration(milliseconds:20));
        await tester.pump();
        if (find.text('Official pilot').evaluate().isNotEmpty &&
            find.text('0/3 watched').evaluate().isNotEmpty) break;
      }
    });
    expect(find.text('Official pilot'),findsOneWidget);
    expect(find.text('Official synopsis'),findsOneWidget);
    expect(find.text('Declared synopsis'),findsOneWidget);
    expect(find.textContaining('41 min'),findsOneWidget);
    expect(find.text('Unavailable episode'),findsNothing);
    expect(catalogCalls.map((u)=>u.path),['/3/tv/42/season/1']);
    expect(streams,isEmpty);
    final art = tester.widgetList<Image>(find.byType(Image))
        .map((image)=>image.image).whereType<NetworkImage>().map((image)=>image.url);
    expect(art,contains('https://image.tmdb.org/t/p/w185/fixture.jpg'));
    expect(art,contains('https://images.example/second.jpg'));
    final mark = find.byKey(const ValueKey('addon-watched:1:1'));
    await tester.tap(mark);
    await tester.pumpAndSettle();
    expect(find.text('1/3 watched'),findsOneWidget);
    expect(tester.widget<IconButton>(mark).tooltip,'Mark unwatched');
    expect(streams,isEmpty);
    storage.active='profile-b';
    AccountService.changes.value++;
    await tester.pumpAndSettle();
    expect(find.text('0/3 watched'),findsOneWidget);
    storage.active='profile-a';
    AccountService.changes.value++;
    await tester.pumpAndSettle();
    expect(find.text('1/3 watched'),findsOneWidget);
    await tester.tap(mark);
    await tester.pumpAndSettle();
    expect(find.text('0/3 watched'),findsOneWidget);
    expect(tester.widget<IconButton>(mark).tooltip,'Mark watched');
    expect(streams,isEmpty);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('addon-episode:1:1')));
      for (var i=0;i<100;i++) {
        await Future<void>.delayed(const Duration(milliseconds:20));
        await tester.pump();
        if(find.byType(MediaQualityPill).evaluate().isNotEmpty) break;
      }
    });
    expect(find.text('1080p'),findsOneWidget);
    expect(streams.single.pathSegments.last,'fixture:series:1:1.json');
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(streams,hasLength(1));
  });

  testWidgets('a configured addon displays its returned titles, not demo data', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final calls = <Uri>[];
    final client = AddonCatalogClient(client: MockClient((request) async {
      calls.add(request.url);
      if (request.url.path.endsWith('/manifest.json')) return _json(_manifest());
      if (request.url.path.endsWith('skip=2.json')) {
        return _json({'metas': [{'id':'fixture:3','type':'movie','name':'Third item'}]});
      }
      return _json({'metas': [
        {'id':'fixture:1','type':'movie','name':'First item'},
        {'id':'fixture:2','type':'movie','name':'Second item'},
      ]});
    }));
    tester.view.physicalSize = const Size(390,844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: AddonLibraryPreviewScreen(client:client)));
    await tester.pumpAndSettle();
    expect(find.text('First item'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('addon-install-url')), _url);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('addon-connect')));
      for (var i = 0; i < 100; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find.text('First item').evaluate().isNotEmpty) break;
      }
    });
    expect(find.text('Authorized test catalog'), findsOneWidget);
    expect(find.text('First item'), findsOneWidget);
    expect(find.text('Second item'), findsOneWidget);
    expect(calls, hasLength(2));
    final more = find.text('Cargar más');
    await tester.ensureVisible(more);
    await tester.runAsync(() async {
      await tester.tap(more);
      for (var i = 0; i < 100; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find.text('3 títulos').evaluate().isNotEmpty) break;
      }
    });
    expect(calls, hasLength(3));
    expect(calls.last.path, endsWith('/skip=2.json'));
    expect(find.text('3 títulos'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

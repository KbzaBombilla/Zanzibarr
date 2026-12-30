import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zanzibarr/library/addon_catalog_client.dart';
import 'package:zanzibarr/library/addon_catalog_session.dart';
import 'package:zanzibarr/library/addon_library_preview.dart';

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

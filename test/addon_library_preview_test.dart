import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zanzibarr/library/addon_catalog_client.dart';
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

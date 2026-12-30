import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zanzibarr/library/addon_catalog_client.dart';
import 'package:zanzibarr/library/addon_catalog_session.dart';
import 'package:zanzibarr/library/addon_title_details.dart';
import 'package:zanzibarr/player/media_preferences.dart';
import 'package:zanzibarr/player/playback_history.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/local_library_screen.dart';
import 'package:zanzibarr/library/quality_pills.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';
import 'package:zanzibarr/player/player_launcher.dart';
import 'package:zanzibarr/theme/marea_tv.dart';
import 'package:zanzibarr/tv_focus.dart';

import 'l10n_test_helper.dart';

http.Response _json(Object value, [int status = 200]) =>
    http.Response(jsonEncode(value), status,
        headers: {'content-type': 'application/json'});

class _EpisodeMemoryStorage implements PlayerPreferenceStorage {
  final values = <String,String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key,String value) async { values[key]=value; }
  @override
  Future<void> delete(String key) async { values.remove(key); }
}

void main() {
  testWidgets('TV merges known page into home and grid, with focused explicit playback',
      (tester) async {
    final oldTv = MareaTv.enabled;
    MareaTv.enabled = true;
    addTearDown(() => MareaTv.enabled = oldTv);
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({
      addonManifestStorageKey: 'https://addon.example/fixture/manifest.json',
      'metadata.enabled': 'false',
    });
    addTearDown(() => FlutterSecureStorage.setMockInitialValues({}));
    final requests = <Uri>[];
    final mockHttp = MockClient((req) async {
      requests.add(req.url);
      final path = req.url.path;
      if (path.endsWith('/manifest.json')) {
        return _json({
          'name': 'Fixture',
          'resources': ['catalog', 'stream'],
          'catalogs': [
            {'type': 'movie', 'id': 'all', 'name': 'All'},
            {'type': 'series', 'id': 'all', 'name': 'All'},
          ],
        });
      }
      if (path.endsWith('/catalog/movie/all.json')) {
        return _json({'metas': [
          {'type': 'movie', 'id': 'tmdb:804150', 'name': 'Duplicate fixture'},
          {'type': 'movie', 'id': 'fixture:external', 'name': 'AAA External'},
        ]});
      }
      if (path.endsWith('/catalog/series/all.json')) {
        return _json({'metas': []});
      }
      if (req.url.pathSegments.contains('stream')) {
        return _json({'streams': [
          {'url': 'https://media.example/fixture-4k.mp4', 'name': '4K HDR10 51.1 GB'},
          {'url': 'https://media.example/fixture.mp4', 'name': '1080p 5.8 GB'},
        ]});
      }
      return _json({}, 404);
    });
    addTearDown(mockHttp.close);
    final client = AddonCatalogClient(client: mockHttp);
    final session = AddonCatalogSession(client: client);
    final root = Directory.systemTemp.createTempSync('marea_tv_addons_');
    addTearDown(() => tester.runAsync(() async {
      for (var i = 0; i < 20; i++) {
        try {
          if (root.existsSync()) root.deleteSync(recursive: true);
          return;
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
    }));
    final library = Directory('${root.path}/nzb_library')..createSync();
    File('${library.path}/m1.nzb').writeAsStringSync('<nzb/>');
    File('${library.path}/m1.manifest.json').writeAsStringSync(
      '{"files":[{"original_name":"Example Movie (2023) [tmdbid=804150] 1080p.mkv","size":1}]}',
    );
    final metadata = MetadataService(persistCache: false);
    addTearDown(metadata.dispose);
    final played = <Uri>[];
    var libraryPlayed = 0;
    Widget nzbBuilder({
      Key? key,
      required String nzbPath,
      String? initialEntryKey,
      tabProfile,
      VoidCallback? onRequestClose,
    }) => Text(nzbPath);
    PlayerLauncher.register(nzbBuilder, fileSelection: false,
      directVideoBuilder: (uri, title, onError) {
        played.add(uri);
        return Text('Native fixture: $title');
      });
    addTearDown(() => PlayerLauncher.register(nzbBuilder, fileSelection: true));
    final navigator = GlobalKey<NavigatorState>();
    await tester.runAsync(() async {
      final app = l10nTestApp(LocalLibraryScreen(
        catalogHome: true,
        cinematicHome: true,
        televisionHome: true,
        addonSession: session,
        cinematicTrendLoader: () async => <int>[],
        store: LocalLibraryStore(directory: root),
        metadata: metadata,
        onPlay: (_) async { libraryPlayed++; },
      )) as MaterialApp;
      await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator,
        localizationsDelegates: app.localizationsDelegates,
        supportedLocales: app.supportedLocales,
        locale: app.locale,
        builder: (_, child) => TvRemoteNavigation(navigatorKey: navigator, child: child!),
        home: app.home,
      ));
      final deadline = DateTime.now().add(const Duration(seconds: 8));
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (session.knownTitles('movie').length == 2 &&
            find.text('Example Movie').evaluate().isNotEmpty &&
            find.byType(LinearProgressIndicator).evaluate().isEmpty) break;
      }
      expect(session.knownTitles('movie').length, 2);
    });

    await tester.pumpAndSettle();
    // The external card is on the normal TV movie shelf, not an addon route.
    expect(find.byKey(const ValueKey('addon:movie:fixture:external')), findsOneWidget);
    expect(find.byKey(const ValueKey('addon:movie:tmdb:804150')), findsNothing);
    expect(find.text('Example Movie'), findsWidgets);
    expect(requests.where((u) => u.pathSegments.contains('stream')), isEmpty);
    await tester.tap(find.widgetWithText(TextButton, 'Movies'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('addon:movie:fixture:external')), findsOneWidget);
    expect(find.byKey(const ValueKey('addon:movie:tmdb:804150')), findsNothing);
    final search = find.widgetWithText(OutlinedButton, 'Search by title...');
    tester.widget<OutlinedButton>(search).focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'TV first movie');
    // Opening the detail now intentionally resolves its announced qualities,
    // but no media/player is opened until the explicit play action below.
    await tester.runAsync(() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump(const Duration(milliseconds: 40));
        if (find.byType(MediaQualityPill).evaluate().length == 2) break;
      }
      expect(find.byType(MediaQualityPill), findsNWidgets(2));
      await tester.pump(const Duration(milliseconds: 400));
    });
    expect(requests.where((u) => u.pathSegments.contains('stream')).length, 1);
    expect(played, isEmpty);
    expect(find.text('Elegir calidad (2) ›'), findsOneWidget);
    final fourK = find.byKey(const ValueKey('addon-quality:2160:hdr'));
    final hd = find.byKey(const ValueKey('addon-quality:1080:standard'));
    expect(tester.widget<MediaQualityPill>(fourK).selected, isTrue);
    await tester.tap(hd);
    await tester.pumpAndSettle();
    expect(tester.widget<MediaQualityPill>(hd).selected, isTrue);
    expect(played, isEmpty);
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, 'Reproducir'));
      final playDeadline = DateTime.now().add(const Duration(seconds: 5));
      while (DateTime.now().isBefore(playDeadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump(const Duration(milliseconds: 40));
        if (find.text('Native fixture: AAA External').evaluate().isNotEmpty) break;
      }
      expect(find.text('Native fixture: AAA External'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));
    });
    expect(find.text('Native fixture: AAA External'), findsOneWidget);
    expect(played, [Uri.parse('https://media.example/fixture.mp4')]);
    expect(libraryPlayed, 0);
    expect(requests.where((u) => u.pathSegments.contains('stream')).length, 1);
    await tester.runAsync(() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.goBack, platform: 'web',
          physicalKey: PhysicalKeyboardKey.escape);
      final backDeadline = DateTime.now().add(const Duration(seconds: 5));
      while (DateTime.now().isBefore(backDeadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump(const Duration(milliseconds: 40));
        if (find.text('Native fixture: AAA External').evaluate().isEmpty &&
            find.byType(LinearProgressIndicator).evaluate().isEmpty) break;
      }
      expect(find.text('Native fixture: AAA External'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });
    await tester.sendKeyEvent(LogicalKeyboardKey.goBack, platform: 'web',
        physicalKey: PhysicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('addon:movie:fixture:external')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
  testWidgets('TV external series rows keep focus, mark and select quality without autoplay',
      (tester) async {
    final oldTv = MareaTv.enabled;
    MareaTv.enabled = true;
    addTearDown(() => MareaTv.enabled = oldTv);
    tester.view.physicalSize = const Size(1280,720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'metadata.enabled':'false'});
    addTearDown(() => FlutterSecureStorage.setMockInitialValues({}));
    final requests = <Uri>[];
    final client = AddonCatalogClient(client:MockClient((req) async {
      requests.add(req.url);
      return _json({'streams':[
        {'url':'https://media.example/episode.mp4','name':'1080p'},
      ]});
    }));
    final watchedStore = WatchedEpisodeStore(storage:_EpisodeMemoryStorage());
    const manifest = AddonManifest('Fixture',[],id:'public.fixture',
        resources:[AddonResource('stream',['series'],[])]);
    const title = AddonTitle(id:'fixture:series',type:'series',name:'External series',
        episodes:[
          AddonEpisode('fixture:series:1:1','Pilot',1,1,overview:'Pilot synopsis'),
          AddonEpisode('fixture:series:1:2','Second',1,2,overview:'Second synopsis'),
        ]);
    final navigator = GlobalKey<NavigatorState>();
    final home = l10nTestApp(Scaffold(body:Builder(builder:(context)=>Center(
      child:FilledButton(onPressed:(){
        Navigator.of(context).push(MaterialPageRoute<void>(
          builder:(_)=>AddonTitleDetails(
            client:client,uri:Uri.parse('https://addon.example/fixture/manifest.json'),
            manifest:manifest,title:title,watchedStore:watchedStore,
            headerBuilder:(actions)=>Padding(
              padding:const EdgeInsets.fromLTRB(56,80,56,0),
              child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                const SizedBox(width:240,height:360),
                const SizedBox(width:48),
                Expanded(child:Align(alignment:Alignment.topLeft,
                  child:ConstrainedBox(
                    constraints:const BoxConstraints(maxWidth:760),
                    child:actions,
                  ),
                )),
              ]),
            ),
          )));
      },child:const Text('Open series')),
    )))) as MaterialApp;
    await tester.pumpWidget(MaterialApp(
      navigatorKey:navigator,localizationsDelegates:home.localizationsDelegates,
      supportedLocales:home.supportedLocales,locale:home.locale,
      builder:(_,child)=>TvRemoteNavigation(navigatorKey:navigator,child:child!),
      home:home.home,
    ));
    await tester.runAsync(() async {
      await tester.tap(find.text('Open series'));
      final deadline=DateTime.now().add(const Duration(seconds:5));
      while(DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds:20));
        await tester.pump(const Duration(milliseconds:40));
        if(find.text('0/2 watched').evaluate().isNotEmpty &&
            FocusManager.instance.primaryFocus?.debugLabel=='addon first episode') break;
      }
    });
    // The metadata/focus loop can finish while the route is still sliding.
    // Wait for the real transition before testing the Magic Remote pointer.
    await tester.pumpAndSettle();
    expect(find.text('Pilot synopsis'),findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel,'addon first episode');
    expect(requests,isEmpty);
    final mark=find.byKey(const ValueKey('addon-watched:1:1'));
    expect(tester.widget<IconButton>(mark).onPressed,isNotNull);
    expect(tester.getRect(mark).right,lessThanOrEqualTo(1280.0));
    expect(tester.getRect(mark).bottom,lessThanOrEqualTo(720.0));
    expect(mark.hitTestable(),findsOneWidget);
    await tester.tap(mark);
    await tester.pumpAndSettle();
    expect(find.text('1/2 watched'),findsOneWidget);
    expect(tester.widget<IconButton>(mark).tooltip,'Mark unwatched');
    final tile=find.byKey(const ValueKey('addon-episode:1:1'));
    tester.widget<ListTile>(tile).focusNode!.requestFocus();
    await tester.pump();
    await tester.runAsync(() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      final deadline=DateTime.now().add(const Duration(seconds:5));
      while(DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds:20));
        await tester.pump(const Duration(milliseconds:40));
        if(find.byType(MediaQualityPill).evaluate().isNotEmpty &&
            FocusManager.instance.primaryFocus?.debugLabel=='Addon selected play') break;
      }
    });
    expect(find.byType(MediaQualityPill),findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel,'Addon selected play');
    expect(requests.single.pathSegments.last,'fixture:series:1:1.json');
    await tester.sendKeyEvent(LogicalKeyboardKey.goBack,platform:'web',
        physicalKey:PhysicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Open series'),findsOneWidget);
    expect(requests,hasLength(1));
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

}

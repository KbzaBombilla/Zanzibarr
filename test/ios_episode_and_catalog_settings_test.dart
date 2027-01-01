import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:media_kit/media_kit.dart';
import 'package:zanzibarr/library/addon_catalog_cache.dart';
import 'package:zanzibarr/library/addon_catalog_client.dart';
import 'package:zanzibarr/library/addon_catalog_preference.dart';
import 'package:zanzibarr/library/addon_catalog_session.dart';
import 'package:zanzibarr/library/addon_catalog_settings.dart';
import 'package:zanzibarr/player/gyuni_player_controls.dart';
import 'package:zanzibarr/player/ios_next_episode.dart';
import 'package:zanzibarr/player/up_next_overlay.dart';

import 'l10n_test_helper.dart';

const _storage = FlutterSecureStorage();
const _url = 'https://catalog.example/fixture/manifest.json';
http.Response _json(Object body) => http.Response(jsonEncode(body), 200,
    headers: {'content-type': 'application/json'});

Map<String, dynamic> _manifest() => {
  'name': 'Authorized synthetic catalog',
  'resources': ['catalog'],
  'catalogs': [
    {'type': 'movie', 'id': 'all', 'name': 'All'},
  ],
};

Widget _chrome(VoidCallback? next) => l10nTestApp(Scaffold(
  body: GyuniPlayerChrome(
    visible: true, ready: true, playing: true, buffering: false,
    periodicInfoVisible: false, filename: 'Episode', status: '',
    position: const Duration(minutes: 10), duration: const Duration(minutes: 40),
    rate: 1, tracks: const Tracks(), selectedTrack: const Track(), volume: 70,
    onActivity: () {}, onVideoTap: () {}, onTogglePlay: () {},
    onNextEpisode: next, onClose: () {}, onToggleFullscreen: () {},
    onTogglePictureInPicture: () {}, onToggleCanvas: () {},
    onToggleSubtitleControls: () {}, onToggleVideoFit: () {}, onDoubleTapSeek: (_) {},
    onFrameBackward: () {}, onFrameForward: () {}, onScrubStart: (_) {},
    onScrubUpdate: (_) {}, onScrubEnd: (_) {}, onRateSelected: (_) {},
    onSubtitleSelected: (_) {}, onAudioSelected: (_) {}, onShowAdvancedSettings: (_) {},
    onVolumeChanged: (_) {}, onToggleMute: () {},
  ),
));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    AddonCatalogPreference.changes.value = null;
    FlutterSecureStorage.setMockInitialValues({addonManifestStorageKey: _url});
  });

  test('40-second suggestion is bounded and distinguishes contiguous episodes', () {
    const duration = Duration(minutes: 40);
    expect(shouldOfferIosNextEpisode(const Duration(seconds: 2359), duration), isFalse);
    expect(shouldOfferIosNextEpisode(const Duration(seconds: 2360), duration), isTrue);
    expect(shouldOfferIosNextEpisode(duration, duration), isTrue);
    expect(shouldOfferIosNextEpisode(const Duration(seconds: 255), const Duration(minutes: 4)), isFalse);
    expect(shouldOfferIosNextEpisode(const Duration(seconds: 2500), duration), isFalse);
    expect(isIosNextEpisode('Example.Show.S01E01.mkv', 'Example.Show.S01E02.mkv'), isTrue);
    expect(isIosNextEpisode('Example.Show.S01E01.mkv', 'Example.Show.S01E03.mkv'), isFalse);
    expect(isIosNextEpisode('Example.Show.S01E01.mkv', 'Another.Show.S01E02.mkv'), isFalse);
    expect(isIosNextEpisode('Example.Show.S01E01.mkv', 'Example.Show.S02E02.mkv'), isFalse);
    expect(isIosNextEpisode('Movie.2024.mkv', 'Movie.2025.mkv'), isFalse);
    expect(isIosNextEpisode('e01.mkv', 'e02.mkv'), isTrue);
  });

  testWidgets('manual next is reachable in the compact iPhone player, absent without a next',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    int advanced = 0;
    await tester.pumpWidget(_chrome(() => advanced++));
    await tester.pumpAndSettle();
    final next = find.byKey(const ValueKey('ios-next-episode-control'));
    expect(next, findsOneWidget);
    final button = find.descendant(of: next, matching: find.byType(IconButton));
    expect(button, findsOneWidget);
    await tester.tap(button);
    // The full-screen video surface also recognizes double-taps. Let the
    // gesture arena resolve the single touch, as it does on the iPhone.
    await tester.pump(const Duration(milliseconds: 350));
    expect(advanced, 1);
    await tester.pump(const Duration(milliseconds: 350));
    expect(advanced, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(_chrome(null));
    expect(next, findsNothing);
  });

  testWidgets('30-second timer stays stopped until actual EOF', (tester) async {
    var advanced = 0;
    Widget host(bool ended) => l10nTestApp(Scaffold(body: UpNextOverlay(
      entryName: 'e02', countdown: const Duration(seconds: 30),
      waitingForEnd: !ended, countdownEnabled: ended,
      onPlayNow: () => advanced++, onCancel: () {},
    )));
    await tester.pumpWidget(host(false));
    await tester.pump(const Duration(seconds: 40));
    expect(advanced, 0);
    await tester.pumpWidget(host(true));
    await tester.pump(const Duration(seconds: 29));
    expect(advanced, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(advanced, 1);
  });

  testWidgets('settings toggle persists and locks configuration without deleting URL',
      (tester) async {
    var opened = 0;
    Widget host() => MaterialApp(home: Scaffold(body: AddonCatalogSettings(
      onOpenSources: () => opened++, storage: _storage,
    )));
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();
    final tile = find.byKey(const ValueKey('addon-catalog-enabled'));
    final config = find.byKey(const ValueKey('addon-configure-sources'));
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    expect(tester.widget<ListTile>(config).enabled, isFalse);
    expect(await _storage.read(key: addonManifestStorageKey), _url);
    expect(await AddonCatalogPreference.read(_storage), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    expect(tester.widget<ListTile>(config).enabled, isTrue);
    await tester.tap(config);
    expect(opened, 1);
  });

  test('disabled cold start and refresh make zero requests; restore uses saved cache', () async {
    final dir = Directory.systemTemp.createTempSync('marea_disabled_catalog_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = AddonCatalogCache(directory: dir);
    final calls = <Uri>[];
    final client = AddonCatalogClient(client: MockClient((req) async {
      calls.add(req.url);
      if (req.url.path.endsWith('manifest.json')) return _json(_manifest());
      return _json({'metas': [
        {'id': 'fixture:1', 'type': 'movie', 'name': 'Synthetic title'},
      ]});
    }));
    final first = AddonCatalogSession(client: client, cache: cache, storage: _storage,
        pageInterval: Duration.zero);
    await first.restore();
    await first.syncCatalogs();
    expect(first.knownTitles('movie').single.name, 'Synthetic title');
    final scope = first.scopeKey!;
    expect(await cache.read(scope), isNotNull);
    await AddonCatalogPreference.save(false, _storage);
    expect(first.enabled, isFalse);
    expect(first.manifest, isNull);
    expect(first.knownTitles('movie'), isEmpty);
    first.dispose();

    final before = calls.length;
    final second = AddonCatalogSession(client: client, cache: cache,
        storage: _storage, pageInterval: Duration.zero);
    addTearDown(second.dispose);
    await second.restore();
    await second.restoreIfChanged();
    await second.syncCatalogs(refresh: true);
    await second.searchCatalogs('Synthetic');
    await second.load('movie');
    expect(second.enabled, isFalse);
    expect(calls.length, before);
    expect(second.knownTitles('movie'), isEmpty);
    expect(await cache.read(scope), isNotNull);
    expect(await _storage.read(key: addonManifestStorageKey), _url);

    // Reenable after a restart; the previous completed snapshot is reused.
    await _storage.write(key: AddonCatalogPreference.storageKey, value: 'true');
    await second.restoreIfChanged();
    await second.syncCatalogs();
    expect(second.enabled, isTrue);
    expect(second.knownTitles('movie').single.name, 'Synthetic title');
    expect(calls.length, before + 1); // Manifest validation only, no browse scan.
  });

  test('late manifest result cannot repopulate a disabled session', () async {
    final dir = Directory.systemTemp.createTempSync('marea_disabled_inflight_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final started = Completer<void>();
    final response = Completer<http.Response>();
    var calls = 0;
    final client = AddonCatalogClient(client: MockClient((req) {
      calls++;
      if (!started.isCompleted) started.complete();
      return response.future;
    }));
    final session = AddonCatalogSession(client: client,
        cache: AddonCatalogCache(directory: dir), storage: _storage,
        pageInterval: Duration.zero);
    addTearDown(session.dispose);
    final restore = session.restore();
    await started.future;
    await AddonCatalogPreference.save(false, _storage);
    response.complete(_json(_manifest()));
    await restore;
    await session.syncCatalogs();
    expect(session.enabled, isFalse);
    expect(session.manifest, isNull);
    expect(session.knownTitles('movie'), isEmpty);
    expect(calls, 1);
  });
}

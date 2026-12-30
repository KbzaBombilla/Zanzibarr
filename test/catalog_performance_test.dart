import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/addon_catalog_client.dart';
import 'package:zanzibarr/library/addon_catalog_session.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/local_library_screen.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';
import 'package:zanzibarr/player/player_launcher.dart';
import 'package:zanzibarr/theme/marea_tv.dart';

import 'l10n_test_helper.dart';

class _LibraryFixture extends LocalLibraryStore {
  _LibraryFixture() : super(directory: Directory('/fixture'));
  @override Future<String> syncSignature() async => 'fixture-signature';
  final items = const [
    LocalLibraryItem(nzbPath: '/fixture/one.nzb', releaseName: 'Local movie',
        title: 'Local movie', year: 2020, imported: false, tmdbId: 1),
  ];
  @override Future<List<LocalLibraryItem>> loadSnapshot() async => items;
  @override Future<List<LocalLibraryItem>> scan() async => items;
  @override Future<Set<String>> loadFavorites() async => {};
  @override Future<Map<String, int>> recordCatalogArrivals(List<LocalLibraryItem> items) async => {};
}

class _MetadataFixture extends MetadataService {
  _MetadataFixture() : super(persistCache: false);
  int exactLookups = 0;
  @override bool get isActive => true;
  @override Future<void> ensureReady() async {}
  @override Future<void> reloadSettings() async {}
  @override Future<MediaMetadata?> lookupById({
    required int tmdbId, String mediaType = 'movie', String language = 'en-US',
    bool requirePoster = false,
  }) async { exactLookups++; return null; }
  @override Future<MediaMetadata?> lookup({
    required String releaseTitle, int? year, String mediaType = 'movie',
    String language = 'en-US',
  }) async => null;
}

class _AddonFixture extends AddonCatalogSession {
  static const catalog = AddonCatalog(type: 'movie', id: 'fixture', name: 'Fixture',
      search: true, skip: true, searchRequired: false);
  static const seriesCatalog = AddonCatalog(type: 'series', id: 'fixture-series', name: 'Fixture series',
      search: true, skip: true, searchRequired: false);
  List<AddonTitle> movies = List.generate(34997, (i) =>
      AddonTitle(id: 'tmdb:${i + 1}', type: 'movie', name: 'Movie ${i + 1}', tmdbId: i + 1));
  List<AddonTitle> series = List.generate(15000, (i) =>
      AddonTitle(id: 'tmdb:${i + 1}', type: 'series', name: 'Series ${i + 1}', tmdbId: i + 1));
  String scope = 'fixture-one';
  int syncCalls = 0;
  int forcedSyncCalls = 0;
  @override String? get scopeKey => scope;
  @override List<AddonTitle> knownTitles(String type) => type == 'movie' ? movies : series;
  @override Future<void> restore() async {
    uri = Uri.parse('https://fixture.invalid/manifest.json');
    manifest = const AddonManifest('Fixture', [catalog, seriesCatalog]);
    selected['movie'] = catalog;
    selected['series'] = seriesCatalog;
    titles['movie'] = movies;
    titles['series'] = series;
    notifyListeners();
  }
  @override Future<void> restoreIfChanged() async {}
  @override Future<void> syncCatalogs({bool refresh = false}) async {
    syncCalls++;
    if (refresh) forcedSyncCalls++;
  }
  void startBrowse() { syncing = true; notifyListeners(); }
  void moreMovies(int id) {
    busy.add('movie');
    notifyListeners();
    movies = [...movies, AddonTitle(id: 'tmdb:$id', type: 'movie',
        name: 'Movie $id', tmdbId: id)];
    titles['movie'] = movies;
    notifyListeners();
    busy.remove('movie');
    notifyListeners();
  }
  void finishBrowse() { syncing = false; notifyListeners(); }
  @override void pauseSync() {}
  void switchScope() {
    scope = 'fixture-two';
    movies = const [AddonTitle(id: 'tmdb:12001', type: 'movie', name: 'Other profile', tmdbId: 12001)];
    series = const [];
    titles['movie'] = movies;
    titles['series'] = series;
    notifyListeners();
  }
}

void main() {
  testWidgets('large fused catalog opens without eager external metadata and resets on scope change', (tester) async {
    final oldTv = MareaTv.enabled;
    MareaTv.enabled = true;
    addTearDown(() => MareaTv.enabled = oldTv);
    PlayerLauncher.register(
      ({key, required nzbPath, initialEntryKey, tabProfile, onRequestClose}) => const SizedBox.shrink(),
      fileSelection: false,
      directVideoBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final metadata = _MetadataFixture();
    addTearDown(metadata.dispose);
    final session = _AddonFixture();
    await tester.pumpWidget(l10nTestApp(LocalLibraryScreen(
      catalogHome: true, cinematicHome: true, televisionHome: true,
      cinematicTrendLoader: () async => <int>[],
      addonSession: session, store: _LibraryFixture(), metadata: metadata,
      onPlay: (_) async {},
    )));
    for (var i = 0; i < 80; i++) { await tester.pump(const Duration(milliseconds: 20)); }
    expect(session.syncCalls, greaterThan(0));
    // Exercise the same home refresh callback a pull-to-refresh gesture uses.
    final initialCalls = session.syncCalls;
    final refresh = tester.widget<RefreshIndicator>(find.byType(RefreshIndicator).first);
    await refresh.onRefresh();
    await tester.pumpAndSettle();
    expect(session.syncCalls, greaterThan(initialCalls));
    expect(session.forcedSyncCalls, 0);
    // At most the visible hero/rail cards and local library are enriched.
    expect(metadata.exactLookups, lessThan(150));
    await tester.tap(find.widgetWithText(TextButton, 'Movies'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('fused-catalog-count'))).data,
        contains('34997 movies · 15000 series'));
    expect(metadata.exactLookups, lessThan(200));
    expect(find.text('Cargar más títulos'), findsNothing);
    // Background page notifications are batched while the current catalog
    // stays playable. A completion notification publishes the latest count.
    final count = find.byKey(const ValueKey('fused-catalog-count'));
    session.startBrowse();
    await tester.pump(const Duration(milliseconds: 20));
    session.moreMovies(34998);
    session.moreMovies(34999);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<Text>(count).data, contains('34997 movies'));
    await tester.pump(const Duration(milliseconds: 1600));
    expect(tester.widget<Text>(count).data, contains('34999 movies'));
    session.moreMovies(35000);
    session.finishBrowse();
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(count).data, contains('35000 movies'));
    session.switchScope();
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('fused-catalog-count'))).data,
        contains('2 movies'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });
}

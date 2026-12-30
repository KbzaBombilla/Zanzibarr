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
  List<AddonTitle> movies = List.generate(12000, (i) =>
      AddonTitle(id: 'tmdb:${i + 1}', type: 'movie', name: 'Movie ${i + 1}', tmdbId: i + 1));
  String scope = 'fixture-one';
  int syncCalls = 0;
  @override String? get scopeKey => scope;
  @override List<AddonTitle> knownTitles(String type) => type == 'movie' ? movies : const [];
  @override Future<void> restore() async {
    uri = Uri.parse('https://fixture.invalid/manifest.json');
    manifest = const AddonManifest('Fixture', [catalog]);
    selected['movie'] = catalog;
    titles['movie'] = movies;
    notifyListeners();
  }
  @override Future<void> restoreIfChanged() async {}
  @override Future<void> syncCatalogs({bool refresh = false}) async { syncCalls++; }
  @override void pauseSync() {}
  void switchScope() {
    scope = 'fixture-two';
    movies = const [AddonTitle(id: 'tmdb:12001', type: 'movie', name: 'Other profile', tmdbId: 12001)];
    titles['movie'] = movies;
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
    // At most the visible hero/rail cards and local library are enriched.
    expect(metadata.exactLookups, lessThan(150));
    await tester.tap(find.widgetWithText(TextButton, 'Movies'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('fused-catalog-count'))).data,
        contains('12000 movies'));
    expect(metadata.exactLookups, lessThan(200));
    expect(find.text('Cargar más títulos'), findsNothing);
    session.switchScope();
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('fused-catalog-count'))).data,
        contains('2 movies'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });
}

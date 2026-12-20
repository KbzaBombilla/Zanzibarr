// Real Flutter renders of the 2.5 features (sagas + intro + up next) for review.
//
// Opt-in, writes PNGs to design_previews/marea_25/:
//   $env:GENERATE_MAREA_SCREENSHOTS='1'
//   flutter test --no-pub test/marea_25_screenshots_test.dart --update-goldens
// Synthetic data only («Crónicas de Bajamar», «Corrientes»): no network,
// no keys, no real titles or artwork.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/catalog/catalog_service.dart';
import 'package:zanzibarr/l10n/app_localizations.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/movie_progress.dart';
import 'package:zanzibarr/library/saga_discovery.dart';
import 'package:zanzibarr/library/saga_discovery_screen.dart';
import 'package:zanzibarr/library/saga_widgets.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';
import 'package:zanzibarr/player/intro_markers.dart';
import 'package:zanzibarr/player/media_preferences.dart';
import 'package:zanzibarr/player/now_watching_banner.dart';
import 'package:zanzibarr/player/up_next_overlay.dart';
import 'package:zanzibarr/theme/marea_theme.dart';

final _enabled = Platform.environment['GENERATE_MAREA_SCREENSHOTS'] == '1';
const _font = 'MareaShotFont';

class _Memory implements PlayerPreferenceStorage {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

Widget _app(Widget home) => MaterialApp(
  debugShowCheckedModeBanner: false,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('es'),
  themeMode: ThemeMode.dark,
  darkTheme: MareaTheme.dark(fontFamily: _font),
  theme: MareaTheme.light(fontFamily: _font),
  home: home,
);

File _materialIcons() {
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    for (final prefix in ['artifacts/material_fonts', 'material_fonts']) {
      final f = File('${dir.path}/$prefix/MaterialIcons-Regular.otf');
      if (f.existsSync()) return f;
    }
    if (dir.parent.path == dir.path) break;
    dir = dir.parent;
  }
  throw StateError('MaterialIcons font not found');
}

Future<ByteData> _bytes(File f) async => (await f.readAsBytes()).buffer.asByteData();

const _films = <int, (String, int, int)>{
  1: ('La bahía quieta', 2009, 118),
  2: ('Mareas de cobre', 2011, 124),
  3: ('El faro sin nombre', 2013, 131),
  4: ('Bajamar', 2016, 127),
  5: ('Las islas lentas', 2018, 109),
  6: ('Corriente de fondo', 2020, 136),
  7: ('Arrecife', 2022, 115),
  8: ('Pleamar', 2024, 142),
};

/// Synthetic night sea behind the player overlays.
class _Scene extends StatelessWidget {
  const _Scene({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
    const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
      begin: Alignment.topCenter, end: Alignment.bottomCenter,
      colors: [Color(0xFF0A1220), Color(0xFF122436), Color(0xFF0E3443)],
      stops: [0, .62, 1]))),
    const Align(alignment: Alignment(0, 0.82), child: Text('— Mañana bajará la marea.',
        style: TextStyle(color: Colors.white, fontSize: 20,
            shadows: [Shadow(blurRadius: 4)]))),
    ...children,
  ]);
}

void main() {
  setUpAll(() async {
    if (!_enabled) return;
    final dir = Platform.environment['MAREA_FONT_DIR'] ?? 'C:/Windows/Fonts';
    await (FontLoader(_font)
      ..addFont(_bytes(File('$dir/segoeui.ttf')))
      ..addFont(_bytes(File('$dir/segoeuib.ttf')))).load();
    await (FontLoader('MaterialIcons')..addFont(_bytes(_materialIcons()))).load();
  });

  void phone(WidgetTester tester, {bool landscape = false}) {
    tester.view.physicalSize = landscape ? const Size(1912, 880) : const Size(880, 1912);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    debugDisableShadows = false;
  }

  Future<void> shot(String name) async {
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('../design_previews/marea_25/$name.png'));
    debugDisableShadows = true;
  }

  Future<void> saga(WidgetTester tester, String name,
      Map<int, MovieProgressEntry> progress) async {
    phone(tester);
    final memory = _Memory();
    final store = MovieProgressStore(storage: memory);
    await tester.runAsync(() async {
      for (final e in progress.entries) {
        if (e.value.manual == true) {
          await store.setWatched('tmdb:${e.key}', true);
        } else {
          await store.record('tmdb:${e.key}',
              position: Duration(seconds: e.value.positionSeconds.round()),
              duration: Duration(seconds: e.value.durationSeconds.round()));
        }
      }
    });
    final entries = <int, DiscoveryEntry>{
      for (final id in [1, 2, 3, 4, 6, 8])
        id: DiscoveryEntry(id: id, title: _films[id]!.$1, year: _films[id]!.$2,
            metadata: MediaMetadata(runtimeMinutes: _films[id]!.$3), open: () {}),
    };
    await tester.pumpWidget(_app(SagaDetailPage(
      saga: const SagaDefinition('bajamar', 'Crónicas de Bajamar', 'narrativo',
          [1, 2, 3, 4, 5, 6, 7, 8], [1, 2, 3, 4, 5, 6, 7, 8]),
      entries: entries, spanish: true, store: store,
      missingTitles: {
        for (final id in [5, 7]) id: CatalogTitle(tmdbId: id, mediaType: 'movie',
            title: _films[id]!.$1, originalTitle: _films[id]!.$1, year: _films[id]!.$2),
      },
    )));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    await shot(name);
  }

  MovieProgressEntry seen() => const MovieProgressEntry(identity: '',
      positionSeconds: 0, durationSeconds: 0, updatedAtMs: 0, manual: true);

  testWidgets('saga en curso', skip: !_enabled, (tester) async {
    await saga(tester, 'saga_en_curso', {
      1: seen(), 2: seen(), 3: seen(),
      4: const MovieProgressEntry(identity: '', positionSeconds: 3505,
          durationSeconds: 7620, updatedAtMs: 0),
    });
  });

  testWidgets('saga sin empezar', skip: !_enabled, (tester) async {
    await saga(tester, 'saga_sin_empezar', const {});
  });

  testWidgets('saga disponible completa', skip: !_enabled, (tester) async {
    await saga(tester, 'saga_completa', {for (final id in [1, 2, 3, 4, 6, 8]) id: seen()});
  });

  Future<IntroMarkerController> intro(WidgetTester tester) async {
    final c = IntroMarkerController(MediaPreferencesStore(storage: _Memory()));
    await tester.runAsync(() async {
      await c.load(const LocalLibraryItem(nzbPath: '/tv/corrientes.s01e03.nzb',
          releaseName: 'x', title: 'Corrientes', year: 2024, imported: true,
          tmdbId: 7, season: 1, episode: 3));
      c.markStart(const Duration(seconds: 72));
      await c.markEnd(const Duration(seconds: 123));
    });
    return c;
  }

  Widget player(IntroMarkerController c, {bool upNext = false}) => Scaffold(
    backgroundColor: Colors.black,
    body: _Scene(children: [
      if (!upNext) const NowWatchingBanner(title: 'Corrientes · T1 · E3',
          controlsVisible: false),
      if (!upNext) Positioned(right: 24, bottom: 96, child: IntroActions(
        controller: c, position: const Duration(seconds: 97),
        duration: const Duration(minutes: 44), showSettings: false,
        onChanged: () {}, onSkip: (_) {})),
      if (upNext) UpNextOverlay(entryName: 'Corrientes · Capítulo 04 · Mar de fondo',
          onPlayNow: () {}, onCancel: () {}),
    ]),
  );

  testWidgets('reproductor: estás viendo + saltar intro', skip: !_enabled, (tester) async {
    phone(tester, landscape: true);
    final c = await intro(tester);
    await tester.pumpWidget(_app(player(c)));
    await tester.pump(const Duration(milliseconds: 300));
    await shot('reproductor_saltar_intro');
  });

  testWidgets('reproductor: deshacer', skip: !_enabled, (tester) async {
    phone(tester, landscape: true);
    final c = await intro(tester);
    await tester.pumpWidget(_app(player(c)));
    await tester.tap(find.bySemanticsLabel('Saltar intro'));
    await tester.pump(const Duration(milliseconds: 300));
    await shot('reproductor_deshacer');
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets('reproductor: siguiente capítulo', skip: !_enabled, (tester) async {
    phone(tester, landscape: true);
    final c = await intro(tester);
    await tester.pumpWidget(_app(player(c, upNext: true)));
    for (var i = 0; i < 9; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump(const Duration(seconds: 1));
    await shot('reproductor_siguiente');
  });
}

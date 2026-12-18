// Real Flutter renders of the Marea design (proposal E) for review.
//
// Opt-in, writes PNGs to design_previews/marea_app/:
//   $env:GENERATE_MAREA_SCREENSHOTS='1'
//   flutter test --no-pub test/marea_screenshots_test.dart --update-goldens
// Needs a real TTF to avoid tofu: MAREA_FONT_DIR (default C:/Windows/Fonts,
// Segoe UI). Sample data only: synthetic NZB names, no network, no keys.
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/l10n/app_localizations.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/local_library_screen.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';
import 'package:media_kit/media_kit.dart';
import 'package:zanzibarr/catalog/catalog_widgets.dart';
import 'package:zanzibarr/player/gyuni_player_controls.dart';
import 'package:zanzibarr/app_shell.dart';
import 'package:zanzibarr/player/marea_startup_screen.dart';
import 'package:zanzibarr/player/media_preferences.dart';
import 'package:zanzibarr/player/playback_history.dart';
import 'package:zanzibarr/player/player_launcher.dart';
import 'package:zanzibarr/update/update_service.dart';
import 'package:zanzibarr/theme/marea_theme.dart';
import 'package:zanzibarr/theme/marea_tv.dart';

final _enabled = Platform.environment['GENERATE_MAREA_SCREENSHOTS'] == '1';
const _font = 'MareaShotFont';

ThemeData _theme(Brightness b) {
  return b == Brightness.dark
      ? MareaTheme.dark(fontFamily: _font)
      : MareaTheme.light(fontFamily: _font);
}

Widget _app(Widget home, {ThemeMode mode = ThemeMode.dark, bool tv = false}) =>
    MaterialApp(
      title: kAppName,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('es'),
      themeMode: mode,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      builder: tv ? (context, child) => MareaTvScale(child: child!) : null,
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
  throw StateError('MaterialIcons-Regular.otf not found');
}

Future<ByteData> _bytes(File f) async =>
    (await f.readAsBytes()).buffer.asByteData();

void _sample(Directory library) {
  void write(String name, String original) {
    File('${library.path}/$name.nzb').writeAsStringSync('<nzb/>');
    File(
      '${library.path}/$name.manifest.json',
    ).writeAsStringSync('{"files":[{"original_name":"$original","size":1}]}');
  }

  const movies = [
    'Horizonte de sal (2024) 2160p.mkv',
    'La ultima ola (2023) 1080p.mkv',
    'Faro norte (2022) [tmdbid=101] 1080p.mkv',
    'Faro norte (2022) [tmdbid=101] 2160p HDR10 [spa,eng].mkv',
    'Faro norte (2022) [tmdbid=101] 720p.mkv',
    'Coral (2024) 2160p.mkv',
    'Bajamar (2021) [tmdbid=303] 1080p.mkv',
    'Bajamar (2021) [tmdbid=303] 1080p WEB-DL latino 5.1.mkv',
    'Mareas vivas (2020) 720p.mkv',
    'Laguna azul profunda (2019) 1080p.mkv',
    'Resaca (2024) 1080p.mkv',
    'Puerto viejo (2018) 1080p.mkv',
  ];
  for (var i = 0; i < movies.length; i++) {
    write('m$i', movies[i]);
  }
  for (var e = 1; e <= 6; e++) {
    write('s1e$e', 'Corrientes S01E0$e 1080p.mkv');
  }
  for (var e = 1; e <= 3; e++) {
    write('s2e$e', 'Corrientes S02E0$e 1080p.mkv');
  }
}

Future<void> _pumpLibrary(WidgetTester tester, Widget app) async {
  await tester.runAsync(() async {
    await tester.pumpWidget(app);
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
      await tester.pump();
      if (find.text('Faro norte').evaluate().isNotEmpty) break;
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pump(const Duration(milliseconds: 400));
  // Let the Bajamar ambient tint finish fading in.
  await tester.pump(const Duration(milliseconds: 600));
}

class _MemoryStorage implements PlayerPreferenceStorage {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _NoUpdates extends UpdateService {
  @override
  Future<ReleaseInfo?> checkForUpdate() async => null;
}

void main() {
  late Directory root;

  setUpAll(() async {
    if (!_enabled) return;
    final dir = Platform.environment['MAREA_FONT_DIR'] ?? 'C:/Windows/Fonts';
    final loader = FontLoader(_font)
      ..addFont(_bytes(File('$dir/segoeui.ttf')))
      ..addFont(_bytes(File('$dir/segoeuib.ttf')));
    await loader.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(_bytes(_materialIcons()))).load();
  });

  setUp(() {
    root = Directory.systemTemp.createTempSync('marea_shots_');
    _sample(Directory('${root.path}/nzb_library')..createSync());
  });

  tearDown(() async {
    for (var i = 0; i < 20; i++) {
      try {
        if (root.existsSync()) root.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
  });

  void phone(WidgetTester tester) {
    // iPhone 17 Pro Max logical size at 2x.
    tester.view.physicalSize = const Size(880, 1912);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    // Draw soft shadows as a phone does (tests flatten them by default).
    debugDisableShadows = false;
  }

  Future<void> open(WidgetTester tester, {ThemeMode mode = ThemeMode.dark}) {
    phone(tester);
    return _pumpLibrary(
      tester,
      _app(
        LocalLibraryScreen(
          catalogHome: true,
          store: LocalLibraryStore(directory: root),
          metadata: MetadataService(persistCache: false),
          onPlay: (_) async {},
          onSettings: () async {},
        ),
        mode: mode,
      ),
    );
  }

  Future<void> shot(String name) async {
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../design_previews/marea_app/$name.png'),
    );
    // Restored before the framework checks its debug flags; a later shot
    // in the same test turns it off again.
    debugDisableShadows = true;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pumpAndSettle();
  }

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    final name = mode == ThemeMode.dark ? 'dark' : 'light';
    testWidgets('iphone home $name', (tester) async {
      await open(tester, mode: mode);
      await shot('iphone-home-$name');
    }, skip: !_enabled);
  }

  testWidgets('iphone catalog', (tester) async {
    await open(tester);
    await tester.tap(find.text('Catálogo'));
    await settle(tester);
    await shot('iphone-catalog-dark');
  }, skip: !_enabled);

  testWidgets('iphone movie detail and quality sheet', (tester) async {
    await open(tester);
    await tester.tap(find.text('Faro norte').first);
    await settle(tester);
    await shot('iphone-movie');
    // Q1 «Pastillas»: one tap switches quality.
    await tester.tap(find.text('1080p').first);
    await settle(tester);
    await shot('iphone-quality');
  }, skip: !_enabled);

  testWidgets('iphone movie with one quality', (tester) async {
    await open(tester);
    await tester.tap(find.text('Bajamar').first);
    await settle(tester);
    await shot('iphone-movie-single');
  }, skip: !_enabled);

  testWidgets('iphone series detail', (tester) async {
    await open(tester);
    // The series rail sits below the Bajamar carousel: scroll to it.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await settle(tester);
    await tester.tap(find.text('Corrientes').first);
    await settle(tester);
    await shot('iphone-series');
  }, skip: !_enabled);

  void tvMode(WidgetTester tester) {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    debugDisableShadows = false;
    MareaTv.enabled = true;
    addTearDown(() => MareaTv.enabled = false);
  }

  // LG webOS / Tizen: 1920×1080 at 1×, no file picker, two titles started.
  testWidgets('tv home', (tester) async {
    tvMode(tester);
    final previous = PlayerLauncher.supportsFileSelection;
    PlayerLauncher.supportsFileSelection = false;
    addTearDown(() => PlayerLauncher.supportsFileSelection = previous);
    final store = PlaybackHistoryStore(storage: _MemoryStorage());
    await tester.runAsync(() async {
      await store.save(
        const PlaybackHistoryEntry(
          nzbPath: '/tv/faro.nzb',
          title: 'Faro norte (2022) 1080p.mkv',
          positionSeconds: 2400,
          durationSeconds: 6600,
          updatedAtMs: 2,
        ),
      );
      await store.save(
        const PlaybackHistoryEntry(
          nzbPath: '/tv/corrientes.nzb',
          title: 'Corrientes S01E03 1080p.mkv',
          entryKey: 'e3',
          positionSeconds: 600,
          durationSeconds: 2700,
          updatedAtMs: 1,
        ),
      );
      await tester.pumpWidget(
        _app(
          HomeScreen(
            historyStore: store,
            updateService: _NoUpdates(),
            tvLayout: true,
          ),
          tv: true,
        ),
      );
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
        await tester.pump();
      }
    });
    await tester.pump(const Duration(milliseconds: 600));
    await shot('tv-home');
  }, skip: !_enabled);

  Future<void> tvLibrary(WidgetTester tester) async {
    tvMode(tester);
    await _pumpLibrary(
      tester,
      _app(
        LocalLibraryScreen(
          store: LocalLibraryStore(directory: root),
          metadata: MetadataService(persistCache: false),
          onPlay: (_) async {},
        ),
        tv: true,
      ),
    );
  }

  testWidgets('tv library', (tester) async {
    await tvLibrary(tester);
    await shot('tv-library');
    await tester.tap(find.text('Faro norte').first);
    await settle(tester);
    await shot('tv-movie');
  }, skip: !_enabled);

  testWidgets('tv series', (tester) async {
    await tvLibrary(tester);
    await tester.tap(find.textContaining('Series'));
    await settle(tester);
    await shot('tv-series-shelf');
    await tester.tap(find.text('Corrientes').first);
    await settle(tester);
    // Move the test pointer away (no hover) and let the focus halo grow.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(1, 1));
    addTearDown(mouse.removePointer);
    await tester.pump(const Duration(milliseconds: 400));
    await shot('tv-series');
  }, skip: !_enabled);

  testWidgets('iphone player controls', (tester) async {
    // Landscape phone; a generated poster stands in for the video frame.
    tester.view.physicalSize = const Size(1912, 880);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    debugDisableShadows = false;
    await tester.pumpWidget(
      _app(
        Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              const MareaGeneratedPoster(
                title: 'Faro norte',
                icon: Icons.movie_outlined,
              ),
              GyuniPlayerChrome(
                visible: true,
                ready: true,
                playing: true,
                buffering: false,
                periodicInfoVisible: false,
                filename: 'Faro norte',
                status: 'Listo',
                position: const Duration(minutes: 72, seconds: 30),
                duration: const Duration(minutes: 124),
                rate: 1.0,
                tracks: const Tracks(),
                selectedTrack: const Track(),
                volume: 80,
                onActivity: () {},
                onVideoTap: () {},
                onTogglePlay: () {},
                onClose: () {},
                onToggleFullscreen: () {},
                onTogglePictureInPicture: () {},
                onToggleCanvas: () {},
                onToggleVideoFit: () {},
                onToggleSubtitleControls: () {},
                onDoubleTapSeek: (_) {},
                onFrameBackward: () {},
                onFrameForward: () {},
                onScrubStart: (_) {},
                onScrubUpdate: (_) {},
                onScrubEnd: (_) {},
                onRateSelected: (_) {},
                onSubtitleSelected: (_) {},
                onAudioSelected: (_) {},
                onShowAdvancedSettings: (_) {},
                onVolumeChanged: (_) {},
                onToggleMute: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await shot('iphone-player-controls');
  }, skip: !_enabled);

  testWidgets('iphone player loading', (tester) async {
    phone(tester);
    await tester.pumpWidget(
      _app(
        const Scaffold(
          body: MareaStartupScreen(
            title: 'Corrientes · T1 · E3',
            status: 'Almacenando en búfer: Corrientes · T1 · E3',
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await shot('iphone-player-loading');
  }, skip: !_enabled);
}

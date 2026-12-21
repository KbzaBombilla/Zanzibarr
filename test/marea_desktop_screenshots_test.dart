// Real Flutter render of the desktop home (iPhone Cloud catalogue + tabs).
//
// Opt-in, writes PNGs to design_previews/marea_desktop/:
//   $env:GENERATE_MAREA_SCREENSHOTS='1'
//   flutter test --no-pub test/marea_desktop_screenshots_test.dart --update-goldens
// Synthetic titles only: no network, no keys, no artwork.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/l10n/app_localizations.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/local_library_screen.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';
import 'package:zanzibarr/theme/marea_theme.dart';

final _enabled = Platform.environment['GENERATE_MAREA_SCREENSHOTS'] == '1';
const _font = 'MareaShotFont';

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

void main() {
  late Directory root;
  setUpAll(() async {
    if (!_enabled) return;
    final dir = Platform.environment['MAREA_FONT_DIR'] ?? 'C:/Windows/Fonts';
    await (FontLoader(_font)
      ..addFont(_bytes(File('$dir/segoeui.ttf')))
      ..addFont(_bytes(File('$dir/segoeuib.ttf')))).load();
    await (FontLoader('MaterialIcons')..addFont(_bytes(_materialIcons()))).load();
  });
  setUp(() {
    root = Directory.systemTemp.createTempSync('marea_desk_shot_');
    final library = Directory('${root.path}/nzb_library')..createSync();
    var n = 0;
    for (final name in [
      'Faro norte (2022)', 'Bajamar (2021)', 'Islas de sal (2019)', 'Mareógrafo (2023)',
      'Pleamar (2024)', 'Arrecife (2020)', 'La bahía quieta (2018)', 'Corriente de fondo (2017)',
      'Corrientes S01E01', 'Corrientes S01E02', 'El faro sin nombre S01E01',
    ]) {
      File('${library.path}/f${n++}.nzb').writeAsStringSync('<nzb/>');
      File('${library.path}/f${n - 1}.manifest.json').writeAsStringSync(
          '{"files":[{"original_name":"$name 1080p.mkv","size":1}]}');
    }
  });
  tearDown(() {
    try { root.deleteSync(recursive: true); } catch (_) {}
  });

  Future<void> shot(WidgetTester tester, String name, {int? tab}) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final metadata = MetadataService(persistCache: false);
    addTearDown(metadata.dispose);
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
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
        home: LocalLibraryScreen(
          catalogHome: true,
          desktopTabs: true,
          store: LocalLibraryStore(directory: root),
          metadata: metadata,
          onPlay: (_) async {},
          historyContent: const Center(child: Text('Seguir viendo')),
        ),
      ));
      for (var i = 0; i < 200; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find.textContaining('Tu corriente de hoy', findRichText: true).evaluate().isNotEmpty) break;
      }
    });
    await tester.pumpAndSettle();
    if (tab != null) {
      await tester.tap(find.byKey(ValueKey('desktop-tab-$tab')));
      await tester.pumpAndSettle();
    }
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('../design_previews/marea_desktop/$name.png'));
  }

  testWidgets('inicio', (tester) => shot(tester, 'inicio'),
      skip: !_enabled, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  testWidgets('catalogo', (tester) => shot(tester, 'catalogo', tab: 0),
      skip: !_enabled, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}

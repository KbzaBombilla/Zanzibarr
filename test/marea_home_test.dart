// Marea (proposal E) phase 2: home, dock, "see all" and the quality sheet.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/local_library_screen.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';

import 'l10n_test_helper.dart';

void _write(Directory dir, String name, String original) {
  File('${dir.path}/$name.nzb').writeAsStringSync('<nzb/>');
  File(
    '${dir.path}/$name.manifest.json',
  ).writeAsStringSync('{"files":[{"original_name":"$original","size":1}]}');
}

Future<void> _deleteWithRetry(Directory dir) async {
  for (var attempt = 0; attempt < 20; attempt++) {
    try {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
      return;
    } on FileSystemException {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}

void main() {
  late Directory root;
  late List<String> played;

  Future<void> pumpHome(WidgetTester tester, {Widget? homeContinue, bool cinematic = false}) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final metadata = MetadataService(persistCache: false);
    addTearDown(metadata.dispose);
    await tester.runAsync(() async {
      await tester.pumpWidget(
        l10nTestApp(
          LocalLibraryScreen(
            catalogHome: true,
            cinematicHome: cinematic,
            cinematicTrendLoader: () async => <int>[101, 999999],
            store: LocalLibraryStore(directory: root),
            metadata: metadata,
            onPlay: (path) async => played.add(path),
            homeContinue: homeContinue,
            historyContent: const Text('history-panel'),
          ),
        ),
      );
      // Real IO: under a loaded full-suite run the library can need
      // well over a second; the loop exits as soon as home is ready.
      for (var i = 0; i < 200; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find
            .textContaining(cinematic ? 'Play' : 'Your stream today', findRichText: true)
            .evaluate()
            .isNotEmpty) {
          break;
        }
      }
    });
    await tester.pumpAndSettle();
  }

  setUp(() {
    played = [];
    root = Directory.systemTemp.createTempSync('marea_home_');
    final library = Directory('${root.path}/nzb_library')..createSync();
    _write(library, 'a720', 'Faro norte (2022) [tmdbid=101] 720p.mkv');
    _write(library, 'a2160', 'Faro norte (2022) [tmdbid=101] 2160p.mkv');
    _write(library, 'b', 'Bajamar (2021) 1080p.mkv');
    _write(library, 'e1', 'Corrientes S01E01 1080p.mkv');
  });

  tearDown(() => _deleteWithRetry(root));

  testWidgets('cinematic iOS home keeps history, navigation and library titles', (tester) async {
    await pumpHome(tester, cinematic: true, homeContinue: const Text('continue-hero'));
    expect(find.text('continue-hero'), findsOneWidget);
    expect(find.text('Your stream today'), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    await tester.scrollUntilVisible(find.textContaining('Top 1 movies'), 100,
      scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('Top 1 movies'), findsOneWidget);
    expect(find.textContaining('999999'), findsNothing);
    await tester.tap(find.byTooltip('Continue watching'));
    await tester.pumpAndSettle();
    expect(find.text('history-panel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home shows greeting, continue block and rails', (tester) async {
    await pumpHome(tester, homeContinue: const Text('continue-hero'));
    expect(
      find.textContaining('Your stream today', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('continue-hero'), findsOneWidget);
    expect(find.text('Filmler (2)'), findsOneWidget);
    expect(find.text('Faro norte'), findsOneWidget);
    // No tab bar on the home destination.
    expect(find.byType(TabBar), findsNothing);
  });

  testWidgets('dock centre opens continue watching; see all opens series tab', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.tap(find.byTooltip('Continue watching'));
    await tester.pumpAndSettle();
    expect(find.text('history-panel'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Home'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Diziler (1)'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    // Lift the row clear of the floating glass dock before tapping.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -160));
    await tester.pumpAndSettle();
    final seeAll = find.descendant(
      of: find
          .ancestor(of: find.text('Diziler (1)'), matching: find.byType(Column))
          .first,
      matching: find.text('See all'),
    );
    await tester.tap(seeAll);
    await tester.pumpAndSettle();
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.text('Corrientes'), findsOneWidget);
  });

  testWidgets('movie detail plays the best version and switches quality', (
    tester,
  ) async {
    await pumpHome(tester);
    // The Bajamar carousel sits above the rails: scroll the poster out
    // from under the dock first.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -320));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Faro norte'));
    await tester.pumpAndSettle();
    // Q1 «Pastillas»: both qualities visible, best one chosen.
    expect(find.text('4K'), findsOneWidget);
    expect(find.text('720p'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Oynat'));
    await tester.pump();
    expect(played.single, endsWith('a2160.nzb'));

    // One tap on a pill switches, with no sheet in between.
    await tester.tap(find.text('720p'));
    await tester.pumpAndSettle();
    expect(find.text('Choose quality'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Oynat'));
    await tester.pump();
    expect(played.last, endsWith('a720.nzb'));

    // Current quality selector exposes only recognized resolution choices.
    await tester.tap(find.text('Choose quality (2) ›'));
    await tester.pumpAndSettle();
    expect(find.text('Choose quality'), findsOneWidget);
  });

  testWidgets('two copies of one quality never say «1 qualities»', (
    tester,
  ) async {
    final library = Directory('${root.path}/nzb_library');
    _write(library, 'c1', 'Coral (2024) [tmdbid=202] 1080p.mkv');
    _write(library, 'c2', 'Coral (2024) [tmdbid=202] 1080p WEB-DL.mkv');
    await pumpHome(tester);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -320));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Coral').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('1 qualities'), findsNothing);
    // One quality: no duplicate choices or obsolete best-copy sheet.
    expect(find.text('See all (2) ›'), findsNothing);
    expect(find.text('Best copy ›'), findsNothing);
    expect(find.textContaining('Choose quality'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Oynat'));
    await tester.pump();
    expect(played.single, anyOf(endsWith('c1.nzb'), endsWith('c2.nzb')));
  });
}

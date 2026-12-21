// Windows/macOS: the iPhone Cloud catalogue home with top tabs, no dock.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/local_library_screen.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';

import 'l10n_test_helper.dart';

void _write(Directory dir, String name, String original) {
  File('${dir.path}/$name.nzb').writeAsStringSync('<nzb/>');
  File('${dir.path}/$name.manifest.json')
      .writeAsStringSync('{"files":[{"original_name":"$original","size":1}]}');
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

  setUp(() {
    root = Directory.systemTemp.createTempSync('marea_desktop_');
    final library = Directory('${root.path}/nzb_library')..createSync();
    _write(library, 'a', 'Faro norte (2022) 1080p.mkv');
    _write(library, 'b', 'Bajamar (2021) 1080p.mkv');
    _write(library, 'e1', 'Corrientes S01E01 1080p.mkv');
  });

  tearDown(() => _deleteWithRetry(root));

  Future<void> pumpDesktop(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final metadata = MetadataService(persistCache: false);
    addTearDown(metadata.dispose);
    await tester.runAsync(() async {
      await tester.pumpWidget(l10nTestApp(LocalLibraryScreen(
        catalogHome: true,
        desktopTabs: true,
        store: LocalLibraryStore(directory: root),
        metadata: metadata,
        onPlay: (_) async {},
        historyContent: const Text('history-panel'),
      )));
      for (var i = 0; i < 200; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find.byKey(const ValueKey('desktop-hero')).evaluate().isNotEmpty) {
          break;
        }
      }
    });
    await tester.pumpAndSettle();
  }

  testWidgets('desktop: tabs in the top bar replace the dock; no NZB picker', (tester) async {
    await pumpDesktop(tester);
    for (final id in [4, 10, 11, 12, 2, 1]) {
      expect(find.byKey(ValueKey('desktop-tab-$id')), findsOneWidget);
    }
    expect(find.byTooltip('Continue watching'), findsNothing); // dock button
    expect(find.byKey(const ValueKey('desktop-account')), findsOneWidget);
    expect(find.byIcon(Icons.file_download_outlined), findsNothing);
    expect(find.byIcon(Icons.create_new_folder_outlined), findsNothing);

    await tester.tap(find.byKey(const ValueKey('desktop-tab-1')));
    await tester.pumpAndSettle();
    expect(find.text('history-panel'), findsOneWidget);

    // D2: big hero only on Inicio; Películas/Series are top tabs.
    await tester.tap(find.byKey(const ValueKey('desktop-tab-11')));
    await tester.pumpAndSettle();
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('Corrientes'), findsOneWidget);
    expect(find.text('Faro norte'), findsNothing);

    // Ctrl+1 returns home.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('desktop-hero')), findsOneWidget);
    expect(find.text('Watch now'), findsOneWidget);
    expect(find.text('FOR TONIGHT · FROM YOUR CLOUD'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}

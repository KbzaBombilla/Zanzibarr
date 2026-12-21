import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/local_library_screen.dart';
import 'package:zanzibarr/library/desktop_library_widgets.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';
import 'l10n_test_helper.dart';

void main() {
  testWidgets('desktop catalog filters and selects a real grouped quality', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final root = Directory.systemTemp.createTempSync('marea_desktop_');
    addTearDown(() async { if (root.existsSync()) root.deleteSync(recursive: true); });
    final folder = Directory('${root.path}/nzb_library')..createSync();
    void add(String file, String name) {
      File('${folder.path}/$file.nzb').writeAsStringSync('<nzb/>');
      File('${folder.path}/$file.manifest.json').writeAsStringSync(
        '{"files":[{"original_name":"$name","size":1}]}');
    }
    add('a1080', 'Faro norte (2022) [tmdbid=101] 1080p.mkv');
    add('a2160', 'Faro norte (2022) [tmdbid=101] 2160p.mkv');
    add('b', 'Bajamar (2021) 1080p.mkv');
    add('e1', 'Corrientes S01E01 1080p.mkv');
    final played = <String>[];
    final metadata = MetadataService(persistCache: false);
    addTearDown(metadata.dispose);
    await tester.runAsync(() async {
      await tester.pumpWidget(l10nTestApp(LocalLibraryScreen(
        catalogHome: true, desktopLayout: true,
        store: LocalLibraryStore(directory: root), metadata: metadata,
        onPlay: (path) async => played.add(path),
      )));
      for (var i = 0; i < 200; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find.byType(DesktopHero).evaluate().isNotEmpty) break;
      }
    });
    await tester.pumpAndSettle();
    expect(find.byType(DesktopHero), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'Movies'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('desktop-search')), 'Faro norte');
    await tester.pumpAndSettle();
    expect(find.text('Bajamar'), findsNothing);
    final tile = find.byWidgetPredicate((widget) =>
        widget.key is ValueKey<String> &&
        (widget.key as ValueKey<String>).value.startsWith('desktop-movie:'));
    expect(tile, findsOneWidget);
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    final panel = find.byType(DesktopMoviePanel);
    expect(panel, findsOneWidget);
    await tester.tap(find.descendant(of: panel, matching: find.text('1080p')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('desktop-play')));
    await tester.pump();
    expect(played.single, endsWith('a1080.nzb'));
    await tester.tap(find.widgetWithText(ListTile, 'Series'));
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    expect(find.text('Corrientes'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

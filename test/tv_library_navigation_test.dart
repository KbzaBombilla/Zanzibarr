import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/local_library_screen.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';
import 'package:zanzibarr/theme/marea_tv.dart';

import 'l10n_test_helper.dart';

void main() {
  testWidgets('TV search does not trap the remote and My list is available',
      (tester) async {
    final oldTv = MareaTv.enabled;
    MareaTv.enabled = true;
    addTearDown(() => MareaTv.enabled = oldTv);
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final root = Directory.systemTemp.createTempSync('marea_tv_library_');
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
    void write(String name, String original) {
      File('${library.path}/$name.nzb').writeAsStringSync('<nzb/>');
      File('${library.path}/$name.manifest.json').writeAsStringSync(
        '{"files":[{"original_name":"$original","size":1}]}',
      );
    }
    write('m1', 'Example Movie (2023) [tmdbid=804150] 1080p.mkv');
    write('e1', '01x01 - Pilot [tmdbid=263346] 1080p.mkv');
    final metadata = MetadataService(persistCache: false);
    addTearDown(metadata.dispose);
    await tester.runAsync(() async {
      await tester.pumpWidget(l10nTestApp(LocalLibraryScreen(
        store: LocalLibraryStore(directory: root),
        metadata: metadata,
        onPlay: (_) async {},
      )));
      // Keep the real async file scan and metadata tasks running until
      // the catalog is ready, not just until the first cached poster appears.
      final deadline = DateTime.now().add(const Duration(seconds: 8));
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find.text('Example Movie').evaluate().isNotEmpty &&
            find.byType(LinearProgressIndicator).evaluate().isEmpty &&
            find.byType(CircularProgressIndicator).evaluate().isEmpty) {
          break;
        }
      }
      expect(find.text('Example Movie'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
    await tester.pumpAndSettle();
    final search = find.widgetWithText(OutlinedButton, 'Search by title...');
    expect(search, findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    final searchNode = tester.widget<OutlinedButton>(search).focusNode!;
    searchNode.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'TV first movie');
    searchNode.requestFocus();
    await tester.pump();
    await tester.tap(search);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'TV first movie');

    await tester.tap(find.text('Diziler (1)'));
    await tester.pumpAndSettle();
    searchNode.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'TV first series');

    await tester.tap(find.text('My list'));
    await tester.pumpAndSettle();
    expect(find.text('No favorites yet.'), findsWidgets);
    expect(find.text('Catalog'), findsOneWidget);
    await tester.tap(find.text('Catalog'));
    await tester.pumpAndSettle();
    expect(find.text('My list'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}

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
  testWidgets('Cinematic TV starts in catalog, remote navigation and settings stay available',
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
    var settingsOpened = 0;
    var profilesOpened = 0;
    await tester.runAsync(() async {
      await tester.pumpWidget(l10nTestApp(LocalLibraryScreen(
        catalogHome: true,
        cinematicHome: true,
        televisionHome: true,
        cinematicTrendLoader: () async => <int>[],
        onSettings: () async { settingsOpened++; },
        onProfiles: () { profilesOpened++; },
        historyContent: const Text('history-test'),
        store: LocalLibraryStore(directory: root),
        metadata: metadata,
        onPlay: (_) async {},
      )));
      for (var i = 0; i < 200; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find.text('More information').evaluate().isNotEmpty) break;
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('More information'), findsOneWidget);
    expect(find.text('Cloud library'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.widgetWithText(TextButton, 'Home'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Movies'));
    await tester.pumpAndSettle();
    final search = find.widgetWithText(OutlinedButton, 'Search by title...');
    final searchNode = tester.widget<OutlinedButton>(search).focusNode!;
    searchNode.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'TV first movie');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('More information'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Series'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(OutlinedButton, 'Search by title...'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'My list'));
    await tester.pumpAndSettle();
    expect(find.text('No favorites yet.'), findsWidgets);
    await tester.tap(find.widgetWithText(TextButton, 'Continue watching'));
    await tester.pumpAndSettle();
    expect(find.text('history-test'), findsOneWidget);
    final settings = find.widgetWithText(TextButton, 'Settings');
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pump();
    expect(settingsOpened, 1);
    final profile = find.widgetWithText(TextButton, 'Profile');
    await tester.ensureVisible(profile);
    await tester.tap(profile);
    await tester.pump();
    expect(profilesOpened, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}

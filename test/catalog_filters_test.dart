// Quick filters in the catalog: resolution, HDR and decade chips.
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

  setUp(() {
    root = Directory.systemTemp.createTempSync('marea_filters_');
    final library = Directory('${root.path}/nzb_library')..createSync();
    _write(library, 'f720', 'Faro norte (2022) [tmdbid=101] 720p.mkv');
    _write(library, 'f2160', 'Faro norte (2022) [tmdbid=101] 2160p HDR10.mkv');
    _write(library, 'b', 'Bajamar (2021) 1080p.mkv');
    _write(library, 'a', 'Alta mar (1998) 1080p.mkv');
  });

  tearDown(() => _deleteWithRetry(root));

  testWidgets('quick filters narrow the movie grid', (tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final metadata = MetadataService(persistCache: false);
    addTearDown(metadata.dispose);
    await tester.runAsync(() async {
      await tester.pumpWidget(
        l10nTestApp(
          LocalLibraryScreen(
            store: LocalLibraryStore(directory: root),
            metadata: metadata,
            onPlay: (path) async {},
          ),
        ),
      );
      for (var i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find.text('Bajamar').evaluate().isNotEmpty) break;
      }
    });
    await tester.pumpAndSettle();

    Future<void> tap(String label) async {
      await tester.tap(find.widgetWithText(FilterChip, label));
      await tester.pumpAndSettle();
    }

    void shows(List<String> visible, List<String> hidden) {
      for (final title in visible) {
        expect(find.text(title), findsOneWidget, reason: title);
      }
      for (final title in hidden) {
        expect(find.text(title), findsNothing, reason: title);
      }
    }

    shows(['Faro norte', 'Bajamar', 'Alta mar'], []);

    await tap('4K');
    shows(['Faro norte'], ['Bajamar', 'Alta mar']);
    expect(find.text('1 of 3 movies · 0 of 0 series'), findsOneWidget);

    await tap('1080p');
    shows(['Bajamar', 'Alta mar'], ['Faro norte']);

    await tap('All');
    shows(['Faro norte', 'Bajamar', 'Alta mar'], []);

    await tap('HDR');
    shows(['Faro norte'], ['Bajamar', 'Alta mar']);

    await tap('All');
    await tap('Year');
    await tester.tap(find.text('1990s (1)'));
    await tester.pumpAndSettle();
    shows(['Alta mar'], ['Faro norte', 'Bajamar']);
    expect(find.widgetWithText(FilterChip, '1990s'), findsOneWidget);
  });
}

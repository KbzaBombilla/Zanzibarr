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

void main() {
  testWidgets('separa películas y series y abre los capítulos', (tester) async {
    final root = Directory.systemTemp.createTempSync('zanzibarr_screen_');
    addTearDown(() => root.deleteSync(recursive: true));
    final library = Directory('${root.path}/nzb_library')..createSync();
    _write(library, 'm1', 'Oso vicioso (2023) [tmdbid=804150] 1080p.mkv');
    _write(library, 'e2', '01x02 - El billete [tmdbid=263346] 1080p.mkv');
    _write(library, 'e1', '01x01 - Piloto [tmdbid=263346] 1080p.mkv');
    final played = <String>[];
    // Anahtar yok (secure storage testte yok): afişsiz, ağ trafiği yok.
    final metadata = MetadataService(persistCache: false);
    addTearDown(metadata.dispose);

    await tester.runAsync(() async {
      await tester.pumpWidget(
        l10nTestApp(
          LocalLibraryScreen(
            store: LocalLibraryStore(directory: root),
            metadata: metadata,
            onPlay: (path) async => played.add(path),
          ),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find.byType(TabBar).evaluate().isNotEmpty) break;
      }
    });
    await tester.pumpAndSettle();

    expect(find.text('Filmler (1)'), findsOneWidget);
    expect(find.text('Diziler (1)'), findsOneWidget);
    expect(find.text('Oso vicioso'), findsOneWidget);

    await tester.tap(find.text('Diziler (1)'));
    await tester.pumpAndSettle();
    expect(find.text('TMDB 263346'), findsOneWidget);
    expect(find.text('2 bölüm'), findsOneWidget);

    await tester.tap(find.text('TMDB 263346'));
    await tester.pumpAndSettle();
    expect(find.text('1. sezon'), findsOneWidget);
    final first = tester.getTopLeft(find.text('Piloto'));
    final second = tester.getTopLeft(find.text('El billete'));
    expect(first.dy, lessThan(second.dy));

    await tester.tap(find.text('El billete'));
    await tester.pump();
    expect(played.single, endsWith('e2.nzb'));
  });
}

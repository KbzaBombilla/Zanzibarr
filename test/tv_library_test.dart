// Marea on the TV (LG webOS / Samsung Tizen): the library and the detail
// screens are usable with the remote alone.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/local_library_screen.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';
import 'package:zanzibarr/theme/marea_tv.dart';

import 'l10n_test_helper.dart';

void _write(Directory dir, String name, String original) {
  File('${dir.path}/$name.nzb').writeAsStringSync('<nzb/>');
  File(
    '${dir.path}/$name.manifest.json',
  ).writeAsStringSync('{"files":[{"original_name":"$original","size":1}]}');
}

bool _focusedWithin(Finder finder) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  for (final element in finder.evaluate()) {
    var inside = false;
    element.visitAncestorElements((ancestor) {
      if (ancestor == focused) inside = true;
      return !inside;
    });
    if (inside || element == focused) return true;
  }
  return false;
}

void main() {
  late Directory root;
  late List<String> played;

  setUp(() {
    MareaTv.enabled = true;
    played = [];
    root = Directory.systemTemp.createTempSync('marea_tv_library_');
    final library = Directory('${root.path}/nzb_library')..createSync();
    _write(library, 'f', 'Faro norte (2022) 1080p.mkv');
    _write(library, 'e1', 'Corrientes S01E01 1080p.mkv');
    _write(library, 'e2', 'Corrientes S01E02 1080p.mkv');
  });

  tearDown(() async {
    MareaTv.enabled = false;
    for (var i = 0; i < 20; i++) {
      try {
        if (root.existsSync()) root.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
  });

  Future<void> pumpLibrary(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
      for (var i = 0; i < 200; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
        if (find.text('Faro norte').evaluate().isNotEmpty) break;
      }
    });
    await tester.pumpAndSettle();
  }

  testWidgets('movie: OK opens the detail with Play focused, OK plays', (
    tester,
  ) async {
    await pumpLibrary(tester);
    await tester.tap(find.text('Faro norte'));
    await tester.pumpAndSettle();
    expect(
      _focusedWithin(find.byIcon(Icons.play_arrow_rounded)),
      isTrue,
      reason: 'Reproducir starts focused on the TV',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(played.single, endsWith('f.nzb'));
  });

  testWidgets('series: the remote starts on the first episode', (tester) async {
    await pumpLibrary(tester);
    await tester.tap(find.textContaining('(1)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Corrientes').first);
    await tester.pumpAndSettle();
    expect(_focusedWithin(find.textContaining('1x01')), isTrue);
    expect(_focusedWithin(find.textContaining('1x02')), isFalse);
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.byWidgetPredicate((w) => w is AnimatedScale && w.scale > 1),
      findsOneWidget,
      reason: 'the focused episode shows the coral halo',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(played.single, endsWith('e1.nzb'));
  });
}

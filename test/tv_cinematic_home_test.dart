import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/local_library_screen.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';
import 'package:zanzibarr/theme/marea_tv.dart';
import 'package:zanzibarr/tv_focus.dart';
import 'package:zanzibarr/app_shell.dart';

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
    var platformBacks = 0;
    final navigator = GlobalKey<NavigatorState>();
    await tester.runAsync(() async {
      final app = l10nTestApp(LocalLibraryScreen(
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
      )) as MaterialApp;
      await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator,
        localizationsDelegates: app.localizationsDelegates,
        supportedLocales: app.supportedLocales,
        locale: app.locale,
        builder: (_, child) => TvRemoteNavigation(navigatorKey: navigator,
          onPlatformBack: () async { platformBacks++; }, child: child!),
        home: app.home,
      ));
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
    final homeButton = tester.widget<TextButton>(find.widgetWithText(TextButton, 'Home'));
    homeButton.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'TV nav movies');
    final movieButton = tester.widget<TextButton>(find.widgetWithText(TextButton, 'Movies'));
    expect(movieButton.style!.overlayColor!.resolve({WidgetState.focused}), Colors.transparent);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'TV search');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'TV nav movies');
    final search = find.widgetWithText(OutlinedButton, 'Search by title...');
    final searchNode = tester.widget<OutlinedButton>(search).focusNode!;
    searchNode.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'TV first movie');
    // Root destination must handle Back even if the primary focus is lost.
    expect(navigator.currentState!.canPop(), isFalse);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.goBack, platform: 'web',
        physicalKey: PhysicalKeyboardKey.escape);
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
    // A pushed route takes precedence over the root destination.
    unawaited(navigator.currentState!.push<void>(MaterialPageRoute(
      builder: (_) => const Scaffold(body: Text('nested TV screen')),
    )));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.browserBack, platform: 'web',
        physicalKey: PhysicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('history-test'), findsOneWidget);
    expect(find.text('nested TV screen'), findsNothing);
    // System navigation (rather than a keyboard key) obeys PopScope too.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('More information'), findsOneWidget);
    expect(platformBacks, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(platformBacks, 1);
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

  for (final panel in [const Size(1280, 720), const Size(1920, 1080)]) {
    testWidgets('TV history grid and rail stay compact at ${panel.width}', (tester) async {
      final oldTv = MareaTv.enabled;
      MareaTv.enabled = true;
      addTearDown(() => MareaTv.enabled = oldTv);
      tester.view.physicalSize = panel;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final nodes = List.generate(3, (i) => FocusNode(debugLabel: 'history $i'));
      addTearDown(() { for (final node in nodes) { node.dispose(); } });
      var opened = -1;
      Widget wrap(Widget child) => MaterialApp(
        builder: (_, child) => MareaTvScale(child: child!),
        home: Scaffold(body: child),
      );
      await tester.pumpWidget(wrap(TvHistoryGrid(
        count: 1,
        itemBuilder: (_, _) => const SizedBox(
          key: ValueKey('history-card'),
          width: double.infinity,
          height: 200,
        ),
      )));
      final size = tester.getSize(find.byKey(const ValueKey('history-card')));
      expect(size.width, lessThanOrEqualTo(208));
      expect(size.height, 200);
      await tester.pumpWidget(wrap(TvHistoryRail(
        count: 3,
        itemBuilder: (_, i) => TextButton(
          key: ValueKey('tv-rail-$i'),
          focusNode: nodes[i],
          onPressed: () { opened = i; },
          child: Text('Film $i'),
        ),
      )));
      final first = find.byKey(const ValueKey('tv-rail-0'));
      expect(tester.getSize(first).width, lessThanOrEqualTo(208));
      nodes.first.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(nodes[1].hasFocus, isTrue);
      await tester.tap(find.byKey(const ValueKey('tv-rail-1')));
      expect(opened, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}

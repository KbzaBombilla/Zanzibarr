import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/l10n/app_localizations.dart';
import 'package:zanzibarr/player/display_title.dart';
import 'package:zanzibarr/player/marea_startup_screen.dart';
import 'package:zanzibarr/player/now_watching_banner.dart';

void main() {
  group('playbackTitleFromName', () {
    test('drops extension, year and release tags', () {
      expect(
        playbackTitleFromName('Faro.Norte.2022.2160p.WEB-DL.DV.HEVC-GRP.mkv'),
        'Faro Norte',
      );
    });

    test('drops folders, query strings and the nzb extension', () {
      expect(
        playbackTitleFromName('/data/lib/Faro.Norte.2022.1080p.nzb'),
        'Faro Norte',
      );
      expect(
        playbackTitleFromName(
          'http://127.0.0.1:8080/s/Faro.Norte.2022.mkv?t=1',
        ),
        'Faro Norte',
      );
    });

    test('drops stacked extensions and hides opaque hash names', () {
      expect(playbackTitleFromName('Faro.Norte.2022.2160p.mkv.nzb'), 'Faro Norte');
      expect(playbackTitleFromName('1234567890abcdefabcdef1234567890.mkv'), isEmpty);
    });

    test('episodes become "Serie · T1 · E3"', () {
      expect(
        playbackTitleFromName('Mareas.Vivas.S01E03.1080p.WEB.x265-GRP.mkv'),
        'Mareas Vivas · T1 · E3',
      );
      expect(
        playbackTitleFromName('Mareas.Vivas.S01E03.mkv', languageCode: 'en'),
        'Mareas Vivas · S1 · E3',
      );
    });

    test('never returns an extension or a technical tag', () {
      for (final name in [
        'Faro.Norte.2022.2160p.WEB-DL.DV.HEVC-GRP.mkv',
        'Mareas.Vivas.S02E10.720p.HDTV.x264.mp4',
      ]) {
        final title = playbackTitleFromName(name);
        expect(title, isNot(contains('.mkv')));
        expect(title, isNot(contains('.mp4')));
        expect(title.toLowerCase(), isNot(contains('1080p')));
        expect(title.toLowerCase(), isNot(contains('2160p')));
        expect(title.toLowerCase(), isNot(contains('x264')));
      }
    });
  });

  test('now watching expands series codes and leaves movie titles unchanged', () {
    expect(nowWatchingTitle('The Rookie · T1 · E8'),
        'The Rookie · Capítulo 08 · Temporada 1');
    expect(nowWatchingTitle('The Rookie · S1 · E8', languageCode: 'en'),
        'The Rookie · Episode 08 · Season 1');
    expect(nowWatchingTitle('Faro norte'), 'Faro norte');
  });

  test('formatPlaybackTitle', () {
    expect(formatPlaybackTitle(title: 'Faro norte'), 'Faro norte');
    expect(
      formatPlaybackTitle(title: 'Mareas vivas', season: 2, episode: 7),
      'Mareas vivas · T2 · E7',
    );
    expect(formatPlaybackTitle(title: '', season: 1, episode: 1), 'T1 · E1');
  });

  testWidgets('now watching banner expands title and fades after six seconds',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('es'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: NowWatchingBanner(
        title: 'The Rookie · T1 · E8', controlsVisible: false)),
    ));
    // P1 design (2.5): eyebrow, series in large type, T·E badge.
    expect(find.text('ESTÁS VIENDO'), findsOneWidget);
    expect(find.text('The Rookie'), findsOneWidget);
    expect(find.text('T1 E8'), findsOneWidget);
    expect(find.text('Temporada 1 · Capítulo 8'), findsOneWidget);
    expect(find.bySemanticsLabel('Estás viendo: The Rookie · Capítulo 08 · Temporada 1'),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 220));
    expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('startup phase strips the title from the status line', () {
    expect(
      MareaStartupScreen.phase(
        'Almacenando en búfer: Faro norte',
        'Faro norte',
      ),
      'Almacenando en búfer',
    );
    expect(
      MareaStartupScreen.phase('Preparando…', 'Faro norte'),
      'Preparando…',
    );
  });

  testWidgets('startup screen shows the title and never a file name', (
    tester,
  ) async {
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: MareaStartupScreen(
            title: 'Faro norte',
            status: 'Almacenando en búfer: Faro norte',
            onClose: () => closed = true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Faro norte'), findsOneWidget);
    expect(find.text('Almacenando en búfer'), findsOneWidget);
    expect(find.textContaining('.mkv'), findsNothing);
    await tester.tap(find.byIcon(Icons.close_rounded));
    expect(closed, isTrue);
  });
}

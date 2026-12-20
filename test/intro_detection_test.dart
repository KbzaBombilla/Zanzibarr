import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/player/intro_markers.dart';
import 'package:zanzibarr/player/media_preferences.dart';

class _Memory implements PlayerPreferenceStorage {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

LocalLibraryItem _ep(int episode) => LocalLibraryItem(
    nzbPath: '/tv/corrientes.s01e0$episode.nzb', releaseName: 'x', title: 'Corrientes',
    year: 2024, imported: true, tmdbId: 77, season: 1, episode: episode);

const _s = Duration(seconds: 1);
IntroRange _r(int a, int b) => IntroRange(_s * a, _s * b);

void main() {
  group('intro chapter labels', () {
    test('only explicit opening labels count', () {
      for (final t in ['Intro', 'Opening', 'OP', 'Opening Credits', 'Apertura',
          'Introducción', '02 - Intro', 'Main Titles']) {
        expect(isIntroChapterTitle(t), isTrue, reason: t);
      }
      for (final t in ['Recap', 'Previously on', 'Cold Open', 'Prologue', 'Chapter 2',
          '', 'End Credits', 'Intro (recap)', 'Avance']) {
        expect(isIntroChapterTitle(t), isFalse, reason: t);
      }
    });

    test('plausible length and position only', () {
      const dur = Duration(minutes: 44);
      expect(plausibleIntroChapter(_s * 72, _s * 123, dur), isNotNull);
      expect(plausibleIntroChapter(_s * 72, _s * 80, dur), isNull, reason: '< 15 s');
      expect(plausibleIntroChapter(_s * 60, _s * 260, dur), isNull, reason: '> 150 s');
      expect(plausibleIntroChapter(_s * 700, _s * 760, dur), isNull, reason: 'after 10 min');
      expect(plausibleIntroChapter(_s * 60, _s * 100, const Duration(seconds: 150)),
          isNull, reason: 'past the middle');
    });
  });

  group('confidence', () {
    test('own mark on this episode is high', () {
      final d = IntroDecision.decide(episode: _r(72, 123));
      expect(d.confidence, IntroConfidence.high);
      expect(d.showButton, isTrue);
    });

    test('chapter agreeing with the season mark is high', () {
      final d = IntroDecision.decide(chapter: _r(72, 123), season: _r(74, 121));
      expect(d.confidence, IntroConfidence.high);
      expect(d.range!.start, _s * 72);
    });

    test('season mark alone or chapter alone never show the button', () {
      expect(IntroDecision.decide(season: _r(72, 123)).showButton, isFalse);
      expect(IntroDecision.decide(chapter: _r(72, 123)).showButton, isFalse);
      // A cold open shifts this episode: the season mark disagrees.
      expect(IntroDecision.decide(chapter: _r(150, 201), season: _r(72, 123)).showButton,
          isFalse);
      expect(IntroDecision.decide().confidence, IntroConfidence.none);
    });
  });

  group('controller', () {
    test('a season mark is only a hint with smart intro on', () async {
      final memory = _Memory();
      final store = MediaPreferencesStore(storage: memory);
      await store.saveIntroRange('tv:77:season:1', _r(72, 123).encode());

      final smart = IntroMarkerController(store);
      await smart.load(_ep(2));
      expect(smart.range, isNull);

      final legacy = IntroMarkerController(store, smart: false);
      await legacy.load(_ep(2));
      expect(legacy.range, isNotNull, reason: 'switch off = previous behaviour');

      smart.setChapter(_r(73, 122));
      expect(smart.range?.start, _s * 73);
      expect(memory.values.keys.any((k) => k.isNotEmpty), isTrue);
    });

    test('marks are saved for the episode and logged', () async {
      final memory = _Memory();
      final store = MediaPreferencesStore(storage: memory);
      final c = IntroMarkerController(store);
      await c.load(_ep(3));
      c.markStart(_s * 80);
      expect(await c.markEnd(_s * 130), isTrue);
      expect(c.range, isNotNull);
      expect(await store.loadIntroRange('tv:77:season:1:episode:3'), isNotNull);
      expect(await store.loadIntroDetection('tv:77:season:1:episode:3'),
          contains('manual-episode'));

      final other = IntroMarkerController(store);
      await other.load(_ep(4));
      expect(other.range, isNull, reason: 'episode 4 only has the season hint');

      await c.clear();
      expect(c.range, isNull);
    });
  });

  testWidgets('skip never happens alone; undo returns for 6 s', (tester) async {
    final store = MediaPreferencesStore(storage: _Memory());
    final c = IntroMarkerController(store);
    await tester.runAsync(() async {
      await c.load(_ep(1));
      c.markStart(_s * 72);
      await c.markEnd(_s * 123);
    });
    final seeks = <Duration>[];
    var position = _s * 90;
    Widget build() => MaterialApp(home: Scaffold(body: Center(child: IntroActions(
        controller: c, position: position, duration: const Duration(minutes: 44),
        showSettings: false, onChanged: () {}, onSkip: seeks.add))));

    position = _s * 60;
    await tester.pumpWidget(build());
    expect(find.text('Skip intro'), findsNothing, reason: 'before the intro');

    position = _s * 90;
    await tester.pumpWidget(build());
    await tester.pump(const Duration(seconds: 30));
    expect(seeks, isEmpty, reason: 'never skips by itself');
    expect(find.text('0:33'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Skip intro'));
    await tester.pump();
    expect(seeks, [_s * 123]);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(seeks, [_s * 123, _s * 90]);

    await tester.tap(find.bySemanticsLabel('Skip intro'));
    await tester.pump(const Duration(seconds: 7));
    expect(find.text('Undo'), findsNothing, reason: 'undo window is 6 s');
  });
}

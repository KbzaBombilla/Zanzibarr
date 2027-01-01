import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart'
    as platform_interface;
import 'package:zanzibarr/player/media_preferences.dart';
import 'package:zanzibarr/player/playback_history.dart';
import 'package:zanzibarr/player/player_launcher.dart';
import 'package:zanzibarr/player/player_keyboard_controls.dart';
import 'package:zanzibarr/player/up_next_overlay.dart';
import 'package:zanzibarr/player/library_episode_run.dart';
import 'package:zanzibarr/player/tv/tv_next_episode.dart';
import 'package:zanzibarr/player/tv/tv_audio_tracks.dart';
import 'package:zanzibarr/player/tv/tv_platform.dart';
import 'package:zanzibarr/player/tv/tv_player_controls.dart';
import 'package:zanzibarr/player/tv/tv_player_screen.dart';
import 'package:zanzibarr/player/tv/tv_stream_backend.dart';
import 'package:zanzibarr/player/tv/webos_video_platform.dart';
import 'package:zanzibarr/settings/provider_settings.dart';
import 'package:zanzibarr/theme/marea_tv.dart';
import 'package:zanzibarr/src/rust/api/streaming.dart';

import 'l10n_test_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('TV early offer is 40 seconds remaining and excludes short clips', () {
    const duration = Duration(minutes: 40);
    expect(shouldOfferTvNextEpisode(const Duration(seconds: 2359), duration), isFalse);
    expect(shouldOfferTvNextEpisode(const Duration(seconds: 2360), duration), isTrue);
    expect(shouldOfferTvNextEpisode(const Duration(seconds: 59), const Duration(minutes: 1)), isFalse);
    expect(shouldOfferTvNextEpisode(Duration.zero, Duration.zero), isFalse);
    expect(isTvNextEpisode('Show.S01E01.mkv', 'Show.S01E02.mkv'), isTrue);
    expect(isTvNextEpisode('e01.mkv', 'e02.mkv'), isTrue);
    expect(isTvNextEpisode('Show.S01E01.mkv', 'Show.S01E03.mkv'), isFalse);
    expect(isTvNextEpisode('Film One.mkv', 'Film Two.mkv'), isFalse);
    expect(isTvNextEpisode('Show.S01E01.mkv', 'Other.S01E02.mkv'), isFalse);
  });

  group('TV audio language preference', () {
    const tracks = [
      VideoAudioTrack(id: '1', language: 'en-US', isSelected: true),
      VideoAudioTrack(id: '2', language: 'en', isSelected: false),
      VideoAudioTrack(id: '3', language: 'tr', isSelected: false),
    ];

    test('exact language wins over regional variants', () {
      expect(pickTvAudioTrackByLanguage(tracks, 'en'), '2');
    });

    test('regional variant is the fallback', () {
      expect(pickTvAudioTrackByLanguage([tracks[0], tracks[2]], 'en'), '1');
      expect(pickTvAudioTrackByLanguage(tracks, 'en-US'), '1');
    });

    test('missing or empty preference does not select a track', () {
      expect(pickTvAudioTrackByLanguage(tracks, null), isNull);
      expect(pickTvAudioTrackByLanguage(tracks, ''), isNull);
      expect(pickTvAudioTrackByLanguage(tracks, 'de'), isNull);
    });
  });

  test('platform capability matrix is explicit', () {
    expect(TvPlatform.tizen.supportsInAppVolume, isTrue);
    expect(TvPlatform.webos.supportsInAppVolume, isFalse);
    expect(TvPlatform.tizen.playerBadge, contains('Tizen'));
    expect(TvPlatform.webos.playerBadge, contains('webOS'));
  });

  test('PlayerLauncher uses the registered backend and file-picker policy', () {
    PlayerLauncher.register(
      ({key, required nzbPath, initialEntryKey, tabProfile, onRequestClose}) =>
          Text('$nzbPath/$initialEntryKey'),
      fileSelection: false,
    );
    expect(PlayerLauncher.supportsFileSelection, isFalse);
    final widget =
        PlayerLauncher.create(
              nzbPath: '/tmp/show.nzb',
              initialEntryKey: 'direct:e2',
            )
            as Text;
    expect(widget.data, '/tmp/show.nzb/direct:e2');
    PlayerLauncher.supportsFileSelection = true;
  });

  test(
    'PlayerLauncher local video support is optional and backend-neutral',
    () {
      Widget nzbBuilder({
        Key? key,
        required String nzbPath,
        String? initialEntryKey,
        tabProfile,
        VoidCallback? onRequestClose,
      }) => Text(nzbPath);

      PlayerLauncher.register(nzbBuilder, fileSelection: true);
      final uri = Uri.file('/tmp/trailer.mp4');
      expect(PlayerLauncher.createLocalVideo(uri, onError: () {}), isNull);

      PlayerLauncher.register(
        nzbBuilder,
        fileSelection: true,
        localVideoBuilder: (uri, onError) => Text('$uri'),
      );
      expect(
        PlayerLauncher.createLocalVideo(uri, onError: () {}),
        isA<Text>().having((text) => text.data, 'data', '$uri'),
      );
      PlayerLauncher.register(nzbBuilder, fileSelection: true);
    },
  );

  group('TvPlayerScreen with fake Rust and video backends', () {
    late _FakeVideoPlatform video;
    late _FakeStreamBackend stream;
    late _MemoryPreferenceStorage preferences;
    late _MemoryPreferenceStorage history;
    late _MemoryPreferenceStorage watched;

    setUp(() {
      video = _FakeVideoPlatform();
      platform_interface.VideoPlayerPlatform.instance = video;
      stream = _FakeStreamBackend();
      preferences = _MemoryPreferenceStorage();
      history = _MemoryPreferenceStorage();
      watched = _MemoryPreferenceStorage();
    });

    Future<void> pumpPlayer(
      WidgetTester tester, {
      TvPlatform platform = TvPlatform.tizen,
      String? entryKey,
      String? audioLanguage,
      PlaybackDefaults? defaults,
      bool nativeScale = false,
    }) async {
      final store = MediaPreferencesStore(storage: preferences);
      if (defaults != null) {
        await store.savePlaybackDefaults(defaults);
      }
      if (audioLanguage != null) {
        final value = MediaPreferences.defaults().copyWithAudioLanguage(
          audioLanguage,
        );
        await preferences.write(
          MediaPreferencesStore.storageKeyFor('/tmp/show.nzb'),
          value.encode(),
        );
      }
      final screen = TvPlayerScreen(
          nzbPath: '/tmp/show.nzb',
          initialEntryKey: entryKey,
          platform: platform,
          store: _CompleteProviderStore(),
          preferenceStore: store,
          historyStore: PlaybackHistoryStore(storage: history),
          watchedStore: WatchedEpisodeStore(storage: watched),
          streamBackend: stream,
      );
      await tester.pumpWithL10n(nativeScale
          ? MareaTvScale(nativeVideoAware: true, child: screen)
          : screen);
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
    }

    testWidgets('webOS saves profile playback on direct route disposal', (tester) async {
      await pumpPlayer(tester, entryKey: 'direct:e1', platform: TvPlatform.webos);
      video.position = const Duration(seconds: 12);
      await tester.pump(const Duration(milliseconds: 600));
      final store = PlaybackHistoryStore(storage: history);
      expect(await store.load(), isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect((await store.entryFor('/tmp/show.nzb', entryKey: 'direct:e1'))?.positionSeconds, 12);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('webOS video uses full panel layout while chrome remains enlarged', (tester) async {
      final oldTv = MareaTv.enabled;
      MareaTv.enabled = true;
      addTearDown(() => MareaTv.enabled = oldTv);
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpPlayer(tester, entryKey: 'direct:e1',
          platform: TvPlatform.webos, nativeScale: true);
      expect(MareaTv.nativeVideoOwners.value, 1);
      expect(tester.getSize(find.byType(VideoPlayer)), const Size(1920, 1080));
      expect(tester.getSize(find.byType(TvPlayerControls)), const Size(1280, 720));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
      expect(MareaTv.nativeVideoOwners.value, 0);
    });

    testWidgets('webOS restores hidden controls and OK pauses playback',
        (tester) async {
      await pumpPlayer(tester, entryKey: 'direct:e1', platform: TvPlatform.webos);
      await tester.pump(const Duration(seconds: 5));
      expect(find.byIcon(Icons.pause_rounded), findsNothing);
      final before = video.pauseCalls;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      await tester.pump();
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(video.pauseCalls, before + 1);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('opens the native stream and applies saved audio language', (
      tester,
    ) async {
      await pumpPlayer(tester, entryKey: 'direct:e1', audioLanguage: 'tr');

      expect(stream.beganKeys, ['direct:e1']);
      expect(video.selectedAudioTrackIds[1], '2');
      // The human title is shown, never the file name.
      expect(find.textContaining('Episode One'), findsWidgets);
      expect(find.textContaining('Episode.One.mkv'), findsNothing);
      expect(find.textContaining('Tizen Media Player'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('webOS starts even when native audio options are unsupported', (
      tester,
    ) async {
      video.audioSupported = false;
      video.rejectAudioOptions = true;
      WebOsVideoPlatform.install();
      await pumpPlayer(
        tester,
        entryKey: 'direct:e1',
        platform: TvPlatform.webos,
      );

      expect(video.selectedAudioTrackIds, isEmpty);
      expect(video.mixCalls, 0);
      expect(video.volumeCalls, 0);
      expect(video.playCalls, greaterThan(0));
      expect(tester.takeException(), isNull);
      expect(find.textContaining('webOS Media'), findsOneWidget);
      expect(find.byIcon(Icons.volume_up_rounded), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('low memory caps connections and global seek step is applied', (
      tester,
    ) async {
      await pumpPlayer(
        tester,
        entryKey: 'direct:e1',
        defaults: const PlaybackDefaults(lowMemory: true, seekStepSeconds: 5),
      );

      expect(stream.configs.single.maxConnections, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(video.seekTargets.last, const Duration(seconds: 5));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
      'native TV keeps the legacy 10 second seek without a saved default',
      (tester) async {
        await pumpPlayer(tester, entryKey: 'direct:e1');

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(video.seekTargets.last, const Duration(seconds: 10));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
      },
    );

    testWidgets('native TV never offers next on percentage alone; cancellation survives EOF', (tester) async {
      await pumpPlayer(tester, entryKey: 'direct:e1', platform: TvPlatform.webos);
      expect(find.text('Şimdi oynat'), findsNothing);
      video.position = const Duration(seconds: 59);
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
      expect(find.text('Şimdi oynat'), findsNothing);
      await tester.pump(const Duration(seconds: 20));
      expect(stream.beganKeys, ['direct:e1']);
      video.complete(1);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Şimdi oynat'), findsOneWidget);
      // Simulate native webOS returning keyboard focus to the player root.
      final root = tester.widget<PlayerKeyboardControls>(
        find.byType(PlayerKeyboardControls),
      ).focusNode!;
      root.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      final overlay = tester.widget<UpNextOverlay>(find.byType(UpNextOverlay));
      expect(overlay.remoteNextFocusNode!.hasPrimaryFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(overlay.remoteNextFocusNode!.hasFocus, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(seconds: 31));
      expect(find.text('Şimdi oynat'), findsNothing);
      expect(stream.beganKeys, ['direct:e1']);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('manual next from controls preserves pack progress and cannot repeat', (tester) async {
      stream.numberedEpisodes = true;
      video.duration = const Duration(minutes: 40);
      await pumpPlayer(tester, entryKey: 'direct:e1', platform: TvPlatform.webos);
      video.position = const Duration(minutes: 10);
      await tester.pump(const Duration(milliseconds: 800));
      final button = find.byIcon(Icons.skip_next_rounded);
      expect(button, findsOneWidget);
      // Use the physical remote path: expose controls, traverse from play
      // past two seek buttons to the new next-episode icon, and activate.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(stream.beganKeys, ['direct:e1', 'direct:e2']);
      expect(await WatchedEpisodeStore(storage: watched).watchedKeys('/tmp/show.nzb'), isEmpty);
      final entry = await PlaybackHistoryStore(storage: history).entryFor('/tmp/show.nzb', entryKey: 'direct:e1');
      expect(entry?.positionSeconds, 600);
      expect(find.byIcon(Icons.skip_next_rounded), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('early offer is manual until EOF and resets when seeking back', (tester) async {
      stream.numberedEpisodes = true;
      video.duration = const Duration(minutes: 40);
      await pumpPlayer(tester, entryKey: 'direct:e1', platform: TvPlatform.webos);
      video.position = const Duration(seconds: 2360);
      await tester.pump(const Duration(milliseconds: 800));
      UpNextOverlay overlay() => tester.widget<UpNextOverlay>(find.byType(UpNextOverlay));
      expect(overlay().waitingForEnd, isTrue);
      expect(overlay().countdownEnabled, isFalse);
      await tester.pump(const Duration(seconds: 35));
      expect(stream.beganKeys, ['direct:e1']);
      video.position = const Duration(minutes: 20);
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.byType(UpNextOverlay), findsNothing);
      video.position = const Duration(seconds: 2361);
      await tester.pump(const Duration(milliseconds: 800));
      expect(overlay().waitingForEnd, isTrue);
      video.complete(1);
      await tester.pump(const Duration(milliseconds: 400));
      expect(overlay().waitingForEnd, isFalse);
      expect(overlay().countdownEnabled, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('early cancel suppresses EOF offer even after a pause', (tester) async {
      stream.numberedEpisodes = true;
      video.duration = const Duration(minutes: 40);
      await pumpPlayer(tester, entryKey: 'direct:e1', platform: TvPlatform.webos);
      video.position = const Duration(seconds: 2360);
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.byType(UpNextOverlay), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(find.byType(UpNextOverlay), findsNothing);
      await video.pause(1);
      await tester.pump();
      expect(find.byType(UpNextOverlay), findsNothing);
      await video.play(1);
      await tester.pump();
      video.position = const Duration(seconds: 2365);
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.byType(UpNextOverlay), findsNothing);
      video.complete(1);
      await tester.pump(const Duration(seconds: 31));
      expect(stream.beganKeys, ['direct:e1']);
      expect(find.byType(UpNextOverlay), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('movie files never get a manual next-episode icon or early offer', (tester) async {
      stream.movieFiles = true;
      video.duration = const Duration(minutes: 40);
      await pumpPlayer(tester, entryKey: 'direct:e1', platform: TvPlatform.webos);
      expect(find.byIcon(Icons.skip_next_rounded), findsNothing);
      video.position = const Duration(seconds: 2360);
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.byType(UpNextOverlay), findsNothing);
      expect(stream.beganKeys, ['direct:e1']);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('manual next in separate library run requests only one advance', (tester) async {
      final run = LibraryEpisodeRun('/tmp/show.nzb', 'Episode 2');
      LibraryEpisodeRun.active = run;
      addTearDown(() => LibraryEpisodeRun.active = null);
      stream.singleEntry = true;
      video.duration = const Duration(minutes: 40);
      await pumpPlayer(tester, platform: TvPlatform.webos);
      video.position = const Duration(minutes: 10);
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.byIcon(Icons.skip_next_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.skip_next_rounded));
      await tester.pump(const Duration(milliseconds: 800));
      expect(run.advance, isTrue);
      expect(stream.beganKeys, [null]);
      expect(await WatchedEpisodeStore(storage: watched).watchedKeys('/tmp/show.nzb'), isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('native TV waits thirty full seconds after EOF', (tester) async {
      await pumpPlayer(tester, entryKey: 'direct:e1');
      video.complete(1);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('30 sn içinde başlıyor'), findsOneWidget);
      await tester.pump(const Duration(seconds: 29));
      expect(stream.beganKeys, ['direct:e1']);
      expect(find.text('1 sn içinde başlıyor'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(stream.beganKeys, ['direct:e1', 'direct:e2']);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('EOF advance does not wait for a slow watched write', (tester) async {
      await pumpPlayer(tester, entryKey: 'direct:e1');
      final gate = Completer<void>();
      watched.writeGate = gate;
      video.position = const Duration(seconds: 59);
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
      expect(find.text('Şimdi oynat'), findsNothing);
      video.complete(1);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Şimdi oynat'), findsOneWidget);
      await tester.tap(find.text('Şimdi oynat'));
      video.position = Duration.zero;
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(stream.beganKeys, ['direct:e1', 'direct:e2']);
      expect(gate.isCompleted, isFalse);
      gate.complete();
      await tester.pump();
      expect(await WatchedEpisodeStore(storage: watched).watchedKeys('/tmp/show.nzb'),
          contains('direct:e1'));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('completed episode advances with the correct queue key', (
      tester,
    ) async {
      await pumpPlayer(tester, entryKey: 'direct:e1');
      video.complete(1);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
      expect(find.text('Şimdi oynat'), findsOneWidget);

      // Navigate away from the default action and back, then use the remote OK.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(stream.beganKeys, ['direct:e1', 'direct:e2']);
      expect(stream.stoppedIds, isNotEmpty);
      // The human title is shown, never the file name.
      expect(find.textContaining('Episode Two'), findsWidgets);
      expect(find.textContaining('Episode.Two.mkv'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });
  });

  testWidgets('TV controls hide volume on webOS and forward actions', (
    tester,
  ) async {
    var playCount = 0;
    var subtitleCount = 0;
    Duration? seekTarget;
    await tester.pumpWithL10n(
      Scaffold(
        body: TvPlayerControls(
          visible: true,
          ready: true,
          playing: false,
          buffering: false,
          filename: 'demo.mkv',
          status: 'ready demo.mkv',
          showLegacyTitle: false,
          playbackBadge: 'webOS',
          position: const Duration(seconds: 3),
          duration: const Duration(seconds: 20),
          rate: 1,
          volume: 80,
          volumeSupported: false,
          audioTracks: const [],
          subtitleEnabled: false,
          playButtonFocusNode: FocusNode(),
          onClose: () {},
          onTogglePlay: () => playCount++,
          onSeek: (target) => seekTarget = target,
          onSeekRelative: (_) {},
          onRate: (_) {},
          onVolume: (_) {},
          onAudioTrack: (_) {},
          onToggleSubtitles: () => subtitleCount++,
          onSearchSubtitles: () {},
        ),
      ),
    );
    expect(find.byIcon(Icons.volume_up_rounded), findsNothing);
    expect(find.textContaining('demo.mkv'), findsNothing);
    expect(find.text('webOS'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.tap(find.byIcon(Icons.subtitles_outlined));
    expect(playCount, 1);
    expect(subtitleCount, 1);

    await tester.drag(find.byType(Slider).first, const Offset(80, 0));
    expect(seekTarget, isNotNull);
  });
}

class _CompleteProviderStore extends ProviderSettingsStore {
  @override
  Future<ProviderSettings> load() async => const ProviderSettings(
    host: 'news.example.com',
    username: 'demo',
    password: 'TESTPASS123',
  );
}

class _MemoryPreferenceStorage implements PlayerPreferenceStorage {
  final values = <String, String>{};
  Completer<void>? writeGate;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    final gate = writeGate;
    if (gate != null) await gate.future;
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _FakeStreamBackend implements TvStreamBackend {
  final beganKeys = <String?>[];
  final configs = <ProviderConfigDto>[];
  final stoppedIds = <BigInt>[];
  var _nextSession = 1;
  bool numberedEpisodes = false;
  bool movieFiles = false;
  bool singleEntry = false;

  @override
  Future<List<PlayableEntryDto>> listEntries(String nzbPath) async => [
    PlayableEntryDto(
      key: 'direct:e1',
      name: numberedEpisodes ? 'Show.S01E01.mkv' : (movieFiles ? 'Film One.2020.mkv' : 'Episode.One.mkv'),
      kind: 'direct',
      encodedBytes: BigInt.from(1000),
      partCount: 1,
    ),
    if (!singleEntry) PlayableEntryDto(
      key: 'direct:e2',
      name: numberedEpisodes ? 'Show.S01E02.mkv' : (movieFiles ? 'Film Two.2021.mkv' : 'Episode.Two.mkv'),
      kind: 'direct',
      encodedBytes: BigInt.from(1000),
      partCount: 1,
    ),
  ];

  @override
  Future<BigInt> begin({
    required ProviderConfigDto config,
    required String nzbPath,
    String? entryKey,
  }) async {
    beganKeys.add(entryKey);
    configs.add(config);
    return BigInt.from(_nextSession++);
  }

  @override
  Future<StreamInfo> awaitInfo(BigInt sessionId) async {
    final second = sessionId.toInt() > 1;
    return StreamInfo(
      sessionId: sessionId,
      url: 'http://127.0.0.1/demo.mkv',
      castUrl: '',
      size: BigInt.from(1000000),
      filename: numberedEpisodes
          ? (second ? 'Show.S01E02.mkv' : 'Show.S01E01.mkv')
          : (movieFiles ? (second ? 'Film Two.2021.mkv' : 'Film One.2020.mkv') : (second ? 'Episode.Two.mkv' : 'Episode.One.mkv')),
      segmentCount: 1,
      compressed: false,
    );
  }

  @override
  Future<void> stop(BigInt sessionId) async => stoppedIds.add(sessionId);
}

class _FakeVideoPlatform extends platform_interface.VideoPlayerPlatform {
  bool audioSupported = true;
  bool rejectAudioOptions = false;
  int volumeCalls = 0;
  int mixCalls = 0;
  int playCalls = 0;
  int pauseCalls = 0;
  Duration position = Duration.zero;
  Duration duration = const Duration(minutes: 1);
  final selectedAudioTrackIds = <int, String>{};
  final seekTargets = <Duration>[];
  final _events = <int, StreamController<platform_interface.VideoEvent>>{};
  var _nextId = 1;

  @override
  Future<void> init() async {}

  @override
  Future<int?> create(platform_interface.DataSource dataSource) async {
    final id = _nextId++;
    _events[id] = StreamController<platform_interface.VideoEvent>();
    return id;
  }

  @override
  Stream<platform_interface.VideoEvent> videoEventsFor(int playerId) {
    final controller = _events[playerId]!;
    controller.onListen = () {
      controller.add(
        platform_interface.VideoEvent(
          eventType: platform_interface.VideoEventType.initialized,
          duration: duration,
          size: Size(1280, 720),
        ),
      );
    };
    return controller.stream;
  }

  @override
  Future<void> dispose(int playerId) async {
    await _events.remove(playerId)?.close();
  }

  @override
  Future<void> play(int playerId) async {
    playCalls++;
    _emitPlaying(playerId, true);
  }

  @override
  Future<void> pause(int playerId) async {
    pauseCalls++;
    _emitPlaying(playerId, false);
  }

  void _emitPlaying(int playerId, bool playing) {
    _events[playerId]?.add(
      platform_interface.VideoEvent(
        eventType: platform_interface.VideoEventType.isPlayingStateUpdate,
        isPlaying: playing,
      ),
    );
  }

  void complete(int playerId) {
    _events[playerId]?.add(
      platform_interface.VideoEvent(
        eventType: platform_interface.VideoEventType.completed,
      ),
    );
  }

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {
    volumeCalls++;
    if (rejectAudioOptions) throw PlatformException(code: 'unsupported');
  }

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    seekTargets.add(position);
  }

  @override
  Future<Duration> getPosition(int playerId) async => position;

  @override
  Widget buildView(int playerId) => const ColoredBox(color: Colors.black);

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {
    mixCalls++;
    if (rejectAudioOptions) throw PlatformException(code: 'unsupported');
  }

  @override
  bool isAudioTrackSupportAvailable() => audioSupported;

  @override
  Future<List<platform_interface.VideoAudioTrack>> getAudioTracks(
    int playerId,
  ) async => const [
    platform_interface.VideoAudioTrack(
      id: '1',
      label: 'English',
      language: 'en',
      isSelected: true,
    ),
    platform_interface.VideoAudioTrack(
      id: '2',
      label: 'Turkish',
      language: 'tr',
      isSelected: false,
    ),
  ];

  @override
  Future<void> selectAudioTrack(int playerId, String trackId) async {
    selectedAudioTrackIds[playerId] = trackId;
  }
}

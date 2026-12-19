import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/player/media_preferences.dart';
import 'package:zanzibarr/player/subtitle_fonts.dart';

class _MemoryPreferenceStorage implements PlayerPreferenceStorage {
  final Map<String, String> values = <String, String>{};
  final List<String> deletedKeys = <String>[];

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    deletedKeys.add(key);
    values.remove(key);
  }
}

void main() {
  test('decoder overrides persist independently for each NZB and entry', () async {
    final storage = _MemoryPreferenceStorage();
    final store = MediaPreferencesStore(storage: storage);
    const path = '/private/test.nzb';
    expect(await store.loadHardwareDecoding(path, null), isTrue);
    await store.saveHardwareDecoding(path, 'episode1', false);
    await store.save(path, MediaPreferences.defaults());
    expect(await store.loadHardwareDecoding(path, 'episode1'), isFalse);
    expect(await store.loadHardwareDecoding(path, 'episode2'), isTrue);
    expect(await store.loadHardwareDecoding('/other.nzb', 'episode1'), isTrue);
    await store.saveHardwareDecoding(path, 'episode1', true);
    expect(await store.loadHardwareDecoding(path, 'episode1'), isTrue);
  });

  group('MediaPreferencesStore namespace', () {
    test('uses deterministic FNV-1a 64-bit keys', () {
      const path = '/private/media/Example.Release.nzb';

      final first = MediaPreferencesStore.storageKeyFor(path);
      final second = MediaPreferencesStore.storageKeyFor(path);

      expect(first, second);
      expect(
        first,
        matches(RegExp(r'^zanzibarr\.player_preferences\.[0-9a-f]{16}$')),
      );
      expect(first, isNot(contains(path)));
      expect(
        MediaPreferencesStore.storageKeyFor(''),
        'zanzibarr.player_preferences.cbf29ce484222325',
      );
      expect(
        MediaPreferencesStore.storageKeyFor('a'),
        'zanzibarr.player_preferences.af63dc4c8601ec8c',
      );
      expect(MediaPreferencesStore.storageKeyFor('$path.copy'), isNot(first));
    });
  });

  test('round-trips every preference through an injected storage', () async {
    final storage = _MemoryPreferenceStorage();
    final store = MediaPreferencesStore(storage: storage);
    const path = '/private/media/Round.Trip.nzb';
    final expected = MediaPreferences(
      crop: NormalizedCropRect(left: 0.1, top: 0.2, right: 0.9, bottom: 0.8),
      aspectRatio: 16 / 9,
      alignment: NormalizedVector2(x: -0.5, y: 0.75),
      pan: NormalizedVector2(x: 0.25, y: -0.4),
      seekStepSeconds: 15,
      periodicInfoInterval: const Duration(seconds: 2),
      videoPreset: 'cinema',
      audioPreset: 'dialogue',
      upscalePreset: 'quality',
      subtitleScale: 1.4,
      subtitlePosition: 88,
      subtitleDelaySeconds: -0.35,
      subtitleColor: '#00E5FF',
      subtitleFont: 'serif',
      audioDelaySeconds: 0.125,
    );

    await store.save(path, expected);
    final actual = await store.load(path);

    expect(actual, expected);
  });

  test('never persists the raw NZB path in the key or JSON value', () async {
    final storage = _MemoryPreferenceStorage();
    final store = MediaPreferencesStore(storage: storage);
    const path = '/Users/person/Secret.Release.Name.2160p.nzb';

    await store.save(path, MediaPreferences(videoPreset: 'cinema'));

    expect(storage.values, hasLength(1));
    final entry = storage.values.entries.single;
    expect(entry.key, isNot(contains(path)));
    expect(entry.value, isNot(contains(path)));
    expect(jsonDecode(entry.value), isA<Map<String, dynamic>>());
  });

  group('safe decoding', () {
    test('returns defaults for corrupt and deprecated data', () async {
      final storage = _MemoryPreferenceStorage();
      final store = MediaPreferencesStore(storage: storage);
      const corruptPath = '/media/corrupt.nzb';
      const deprecatedPath = '/media/deprecated.nzb';
      storage.values[MediaPreferencesStore.storageKeyFor(corruptPath)] =
          '{not-json';
      storage.values[MediaPreferencesStore.storageKeyFor(
        deprecatedPath,
      )] = jsonEncode(<String, Object>{
        'schemaVersion': 0,
        'videoPreset': 'legacy',
      });

      expect(await store.load(corruptPath), MediaPreferences.defaults());
      expect(await store.load(deprecatedPath), MediaPreferences.defaults());
    });

    test('clamps invalid values and replaces invalid shapes', () {
      final preferences = MediaPreferences(
        crop: NormalizedCropRect(left: 0.8, top: 0.9, right: 0.2, bottom: 0.1),
        aspectRatio: double.nan,
        alignment: NormalizedVector2(x: -4, y: 4),
        pan: NormalizedVector2(x: 2, y: -2),
        seekStepSeconds: 0,
        periodicInfoInterval: const Duration(milliseconds: 1),
        videoPreset: 'INVALID LABEL',
        audioPreset: '',
        upscalePreset: 'x' * 40,
        subtitleScale: -3,
        subtitlePosition: 500,
        subtitleDelaySeconds: -1000,
        subtitleColor: 'red',
        subtitleFont: 'Comic Sans MS',
        audioDelaySeconds: 1000,
      );

      expect(preferences.crop, NormalizedCropRect.fullFrame);
      expect(preferences.aspectRatio, isNull);
      expect(preferences.alignment, NormalizedVector2(x: -1, y: 1));
      expect(preferences.pan, NormalizedVector2(x: 1, y: -1));
      expect(preferences.seekStepSeconds, 1);
      expect(
        preferences.periodicInfoInterval,
        MediaPreferences.minimumPeriodicInfoInterval,
      );
      expect(preferences.videoPreset, MediaPreferences.defaultVideoPreset);
      expect(preferences.audioPreset, MediaPreferences.defaultAudioPreset);
      expect(preferences.upscalePreset, MediaPreferences.defaultUpscalePreset);
      expect(preferences.subtitleScale, 0);
      expect(preferences.subtitlePosition, 150);
      expect(preferences.subtitleDelaySeconds, -600);
      expect(preferences.subtitleColor, MediaPreferences.defaultSubtitleColor);
      expect(preferences.subtitleFont, kDefaultSubtitleFontId);
      expect(preferences.audioDelaySeconds, 600);
    });
  });

  test('subtitle color is normalized and validated', () {
    expect(
      MediaPreferences(subtitleColor: '#00e5ff').subtitleColor,
      '#00E5FF',
    );
    expect(
      MediaPreferences(subtitleColor: '#12345678').subtitleColor,
      MediaPreferences.defaultSubtitleColor,
    );
    expect(
      MediaPreferences(subtitleColor: '  #ffd54F ').subtitleColor,
      '#FFD54F',
    );
  });

  test('subtitle font falls back to the catalog default', () {
    expect(MediaPreferences(subtitleFont: 'mono').subtitleFont, 'mono');
    expect(
      MediaPreferences(subtitleFont: ' Papyrus ').subtitleFont,
      kDefaultSubtitleFontId,
    );
    expect(MediaPreferences().subtitleFont, kDefaultSubtitleFontId);
  });

  test('clear deletes only the hashed media key', () async {
    final storage = _MemoryPreferenceStorage();
    final store = MediaPreferencesStore(storage: storage);
    const path = '/media/to-clear.nzb';
    const otherPath = '/media/keep.nzb';
    await store.save(path, MediaPreferences(videoPreset: 'cinema'));
    await store.save(otherPath, MediaPreferences(videoPreset: 'natural'));

    await store.clear(path);

    final expectedKey = MediaPreferencesStore.storageKeyFor(path);
    expect(storage.deletedKeys, <String>[expectedKey]);
    expect(storage.values.containsKey(expectedKey), isFalse);
    expect(
      storage.values.containsKey(
        MediaPreferencesStore.storageKeyFor(otherPath),
      ),
      isTrue,
    );
    expect(await store.load(path), MediaPreferences.defaults());
  });

  group('app-wide playback defaults', () {
    test('round-trips sanitized defaults without an NZB path', () async {
      final storage = _MemoryPreferenceStorage();
      final store = MediaPreferencesStore(storage: storage);
      const defaults = PlaybackDefaults(
        lowMemory: true,
        seekStepSeconds: 10,
        videoPreset: 'cinema',
        audioPreset: 'night',
        subtitleFont: 'serif',
      );

      await store.savePlaybackDefaults(defaults);

      expect(await store.loadPlaybackDefaults(), defaults);
      expect(storage.values.keys.single, 'playback.defaults');
      expect(storage.values.values.single, isNot(contains('.nzb')));
    });

    test('new titles inherit defaults and title records take priority', () async {
      final storage = _MemoryPreferenceStorage();
      final store = MediaPreferencesStore(storage: storage);
      const path = '/media/episode.nzb';
      await store.savePlaybackDefaults(
        const PlaybackDefaults(
          seekStepSeconds: 10,
          videoPreset: 'cinema',
          audioPreset: 'night',
          subtitleFont: 'serif',
        ),
      );

      final inherited = await store.load(path);
      expect(inherited.seekStepSeconds, 10);
      expect(inherited.videoPreset, 'cinema');
      expect(inherited.audioPreset, 'night');
      expect(inherited.subtitleFont, 'serif');

      await store.save(
        path,
        MediaPreferences(
          seekStepSeconds: 30,
          videoPreset: 'vivid',
          audioPreset: 'dialogue',
          subtitleFont: 'mono',
        ),
      );
      final own = await store.load(path);
      expect(own.seekStepSeconds, 30);
      expect(own.videoPreset, 'vivid');
      expect(own.audioPreset, 'dialogue');
      expect(own.subtitleFont, 'mono');

      await store.clear(path);
      expect(await store.load(path), inherited);
    });

    test('missing or corrupt global data preserves legacy defaults', () async {
      final storage = _MemoryPreferenceStorage();
      final store = MediaPreferencesStore(storage: storage);
      const path = '/media/legacy.nzb';

      expect(await store.has(path), isFalse);
      expect(await store.hasPlaybackDefaults(), isFalse);
      expect(await store.load(path), MediaPreferences.defaults());

      storage.values[MediaPreferencesStore.globalDefaultsStorageKey] =
          '{broken';
      expect(await store.loadPlaybackDefaults(), const PlaybackDefaults());
      expect(await store.load(path), MediaPreferences.defaults());
    });
  });

  group('External subtitle association (schema v2)', () {
    test('Altyazı referansı JSON gidiş-dönüşü yapılır', () {
      final preferences = MediaPreferences(
        subtitleLanguage: 'tr',
        externalSubtitles: {
          'episode1.mkv': const ExternalSubtitle(
            path: '/cache/subtitles/101-e1.srt',
            language: 'tr',
          ),
        },
      );
      final decoded = MediaPreferences.decodeOrDefault(preferences.encode());
      expect(decoded.subtitleLanguage, 'tr');
      expect(
        decoded.externalSubtitles['episode1.mkv'],
        const ExternalSubtitle(
          path: '/cache/subtitles/101-e1.srt',
          language: 'tr',
        ),
      );
    });

    test('Şema v1 kayıtları yeni alanların varsayılanlarıyla okunur', () {
      // OpenSubtitles alanlarından önce kaydedilmiş bir v1 tercihi.
      const v1 = '{"schemaVersion":1,"subtitleColor":"#FFD54F",'
          '"subtitleFont":"sans","subtitleScale":1.4}';
      final decoded = MediaPreferences.decodeOrDefault(v1);
      expect(decoded.subtitleColor, '#FFD54F');
      expect(decoded.subtitleScale, 1.4);
      expect(decoded.subtitleLanguage, isNull);
      expect(decoded.externalSubtitles, isEmpty);
    });

    test('Bozuk altyazı girdileri sessizce atılır', () {
      const encoded =
          '{"schemaVersion":2,"subtitleLanguage":"tr",'
          '"externalSubtitles":{'
          '"ok.mkv":{"path":"/a.srt","language":"en"},'
          // path eksik:
          '"bad.mkv":{"language":"tr"},'
          // boş path:
          '"empty.mkv":{"path":"","language":"tr"}}}';
      final decoded = MediaPreferences.decodeOrDefault(encoded);
      expect(decoded.externalSubtitles.keys, ['ok.mkv']);
      expect(
        decoded.externalSubtitles['ok.mkv']!.path,
        '/a.srt',
      );
      // Geçersiz dil kodu (ör. rakamlı) boş dizeye düşür; girdi düşmez.
      const langless =
          '{"schemaVersion":2,"externalSubtitles":{'
          '"e.mkv":{"path":"/b.srt","language":"123"}}}';
      final decodedLangless = MediaPreferences.decodeOrDefault(langless);
      expect(decodedLangless.externalSubtitles['e.mkv']!.language, '');
    });

    test('subtitleLanguage geçersiz koddayse null olur', () {
      expect(MediaPreferences(subtitleLanguage: 'TR').subtitleLanguage, 'tr');
      expect(MediaPreferences(subtitleLanguage: 'xx').subtitleLanguage, 'xx');
      expect(MediaPreferences(subtitleLanguage: 'twerking').subtitleLanguage,
          isNull);
      expect(MediaPreferences(subtitleLanguage: '').subtitleLanguage, isNull);
    });

    test('copyWithExternalSubtitle girdiyi ve dil tercihini günceller', () {
      final base = MediaPreferences(
        subtitleLanguage: 'tr',
        externalSubtitles: {
          'e1.mkv': const ExternalSubtitle(path: '/e1.srt', language: 'tr'),
        },
      );
      final updated = base.copyWithExternalSubtitle(
        entryName: 'e2.mkv',
        subtitle: const ExternalSubtitle(path: '/e2.srt', language: 'de'),
        language: 'de',
      );
      expect(updated.externalSubtitles.length, 2);
      expect(updated.externalSubtitles['e1.mkv']!.path, '/e1.srt');
      expect(updated.externalSubtitles['e2.mkv']!.language, 'de');
      expect(updated.subtitleLanguage, 'de');
      // Dil verilmeden yalnız association güncellenir.
      final languageKept = updated.copyWithExternalSubtitle(
        entryName: 'e3.mkv',
        subtitle: const ExternalSubtitle(path: '/e3.srt', language: 'ar'),
      );
      expect(languageKept.subtitleLanguage, 'de');
      expect(languageKept.externalSubtitles['e3.mkv']!.language, 'ar');
    });
  });

  group('Ses kanali tercihi (şema v3)', () {
    test('audioLanguage JSON gidiş-dönüşü yapılır', () {
      final preferences = MediaPreferences(
        subtitleLanguage: 'tr',
        audioLanguage: 'kor',
      );
      final decoded =
          MediaPreferences.decodeOrDefault(preferences.encode());
      expect(decoded.audioLanguage, 'kor');
      expect(decoded.subtitleLanguage, 'tr');
      // Tercih yoksa JSON'da null yazılır ve null okunur.
      final plain =
          MediaPreferences.decodeOrDefault(MediaPreferences().encode());
      expect(plain.audioLanguage, isNull);
    });

    test('Şema v1 ve v2 kayıtları audioLanguage varsayılanı ile okunur', () {
      const v1 = '{"schemaVersion":1,"subtitleColor":"#FFD54F"}';
      const v2 = '{"schemaVersion":2,"subtitleLanguage":"tr"}';
      for (final encoded in [v1, v2]) {
        final decoded = MediaPreferences.decodeOrDefault(encoded);
        expect(decoded.audioLanguage, isNull);
      }
      // v2'deki diğer alanlar düşmez.
      final decodedV2 = MediaPreferences.decodeOrDefault(v2);
      expect(decodedV2.subtitleLanguage, 'tr');
    });

    test('audioLanguage geçersiz kodda null olur', () {
      expect(MediaPreferences(audioLanguage: 'KOR').audioLanguage, 'kor');
      expect(MediaPreferences(audioLanguage: 'xw').audioLanguage, 'xw');
      expect(MediaPreferences(audioLanguage: 'turkish audio').audioLanguage,
          isNull);
      expect(MediaPreferences(audioLanguage: '').audioLanguage, isNull);
    });

    test('copyWithAudioLanguage tercihi günceller, kalan alanlar korunur', () {
      final base = MediaPreferences(
        subtitleLanguage: 'tr',
        externalSubtitles: {
          'e1.mkv': const ExternalSubtitle(path: '/e1.srt', language: 'tr'),
        },
      );
      final korean = base.copyWithAudioLanguage('kor');
      expect(korean.audioLanguage, 'kor');
      expect(korean.subtitleLanguage, 'tr');
      expect(korean.externalSubtitles['e1.mkv']!.path, '/e1.srt');
      // 'Otomatik' seçimi tercihi temizler.
      final cleared = korean.copyWithAudioLanguage(null);
      expect(cleared.audioLanguage, isNull);
      expect(cleared.subtitleLanguage, 'tr');
    });
  });
}

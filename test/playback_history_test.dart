import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:zanzibarr/player/media_preferences.dart';
import 'package:zanzibarr/player/playback_history.dart';

class _MemoryPreferenceStorage implements PlayerPreferenceStorage {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

class _DelayedMemoryPreferenceStorage extends _MemoryPreferenceStorage {
  @override
  Future<String?> read(String key) async {
    await Future<void>.delayed(const Duration(milliseconds: 4));
    return super.read(key);
  }

  @override
  Future<void> write(String key, String value) async {
    await Future<void>.delayed(const Duration(milliseconds: 4));
    return super.write(key, value);
  }
}

void main() {
  PlaybackHistoryEntry entry(
    String path, {
    double position = 120,
    double duration = 6000,
    int updatedAt = 1000,
    String? entryKey,
  }) => PlaybackHistoryEntry(
    nzbPath: path,
    entryKey: entryKey,
    title: path.split('/').last,
    positionSeconds: position,
    durationSeconds: duration,
    updatedAtMs: updatedAt,
  );

  test('kayıt eklenip okunabiliyor (round-trip)', () async {
    final storage = _MemoryPreferenceStorage();
    final store = PlaybackHistoryStore(storage: storage);

    await store.save(entry('/media/film.nzb', position: 321.5));

    final entries = await store.load();
    expect(entries, hasLength(1));
    expect(entries.single.nzbPath, '/media/film.nzb');
    expect(entries.single.positionSeconds, 321.5);
    expect(entries.single.progress, closeTo(321.5 / 6000, 0.0001));
  });

  test(
    'aynı yol yeniden kaydedilince güncellenir, liste kabarık kalmaz',
    () async {
      final storage = _MemoryPreferenceStorage();
      final store = PlaybackHistoryStore(storage: storage);

      await store.save(entry('/media/film.nzb', position: 100, updatedAt: 1));
      await store.save(entry('/media/film.nzb', position: 250, updatedAt: 2));
      await store.save(entry('/media/diger.nzb', position: 50, updatedAt: 3));

      final entries = await store.load();
      expect(entries, hasLength(2));
      // En güncel kayıt başta.
      expect(entries.first.nzbPath, '/media/diger.nzb');
      expect(entries.last.positionSeconds, 250);
    },
  );

  test('izleme sona erdiyse kayıt tutulmaz', () async {
    final storage = _MemoryPreferenceStorage();
    final store = PlaybackHistoryStore(storage: storage);

    await store.save(entry('/media/film.nzb', position: 5900, duration: 6000));

    expect(await store.load(), isEmpty);
  });

  test('liste en güncel 25 kayıtla sınırlı', () async {
    final storage = _MemoryPreferenceStorage();
    final store = PlaybackHistoryStore(storage: storage);

    for (var i = 0; i < 30; i++) {
      await store.save(entry('/media/film-$i.nzb', updatedAt: i));
    }

    final entries = await store.load();
    expect(entries, hasLength(25));
    expect(entries.first.nzbPath, '/media/film-29.nzb');
    expect(entries.last.nzbPath, '/media/film-5.nzb');
  });

  test('bozuk JSON boş listeye düşer', () async {
    final storage = _MemoryPreferenceStorage()
      ..values[PlaybackHistoryStore.storageKey] = '{bozuk';
    final store = PlaybackHistoryStore(storage: storage);

    expect(await store.load(), isEmpty);
  });

  test('remove yalnız hedef kaydı siler', () async {
    final storage = _MemoryPreferenceStorage();
    final store = PlaybackHistoryStore(storage: storage);

    await store.save(entry('/media/a.nzb', updatedAt: 1));
    await store.save(entry('/media/b.nzb', updatedAt: 2));
    await store.remove('/media/a.nzb');

    final entries = await store.load();
    expect(entries, hasLength(1));
    expect(entries.single.nzbPath, '/media/b.nzb');
  });

  test('entryFor yolu bulur, yoksa null döner', () async {
    final storage = _MemoryPreferenceStorage();
    final store = PlaybackHistoryStore(storage: storage);
    await store.save(entry('/media/film.nzb'));

    expect((await store.entryFor('/media/film.nzb'))?.positionSeconds, 120);
    expect(await store.entryFor('/media/yok.nzb'), isNull);
  });

  test('aynı NZB’nin bölümleri ayrı kayıt tutar, konumlar karışmaz', () async {
    final storage = _MemoryPreferenceStorage();
    final store = PlaybackHistoryStore(storage: storage);

    await store.save(
      entry(
        '/media/paket.nzb',
        position: 100,
        entryKey: 'rar:e01',
        updatedAt: 1,
      ),
    );
    await store.save(
      entry(
        '/media/paket.nzb',
        position: 250,
        entryKey: 'rar:e02',
        updatedAt: 2,
      ),
    );

    expect(await store.load(), hasLength(2));
    expect(
      (await store.entryFor(
        '/media/paket.nzb',
        entryKey: 'rar:e01',
      ))?.positionSeconds,
      100,
    );
    expect(
      (await store.entryFor(
        '/media/paket.nzb',
        entryKey: 'rar:e02',
      ))?.positionSeconds,
      250,
    );
    // Anahtarsız arama bölüm kayıtlarını bulmaz.
    expect(await store.entryFor('/media/paket.nzb'), isNull);
  });

  test('bölüm kaydı eski anahtarsız paket kaydını süpürür', () async {
    final storage = _MemoryPreferenceStorage();
    final store = PlaybackHistoryStore(storage: storage);

    // Eski sürümden kalan tüm-paket kaydı, bölüm bazlı ilk kayıtta silinir;
    // yoksa ana ekranda hedefi bulunamayan hayalet bir kart kalırdı.
    await store.save(entry('/media/paket.nzb', position: 300, updatedAt: 1));
    await store.save(
      entry(
        '/media/paket.nzb',
        position: 40,
        entryKey: 'rar:e01',
        updatedAt: 2,
      ),
    );

    final entries = await store.load();
    expect(entries, hasLength(1));
    expect(entries.single.entryKey, 'rar:e01');
  });

  test('remove entryKey ile yalnız o bölümü siler', () async {
    final storage = _MemoryPreferenceStorage();
    final store = PlaybackHistoryStore(storage: storage);

    await store.save(
      entry(
        '/media/paket.nzb',
        position: 100,
        entryKey: 'rar:e01',
        updatedAt: 1,
      ),
    );
    await store.save(
      entry(
        '/media/paket.nzb',
        position: 250,
        entryKey: 'rar:e02',
        updatedAt: 2,
      ),
    );
    await store.remove('/media/paket.nzb', entryKey: 'rar:e01');

    final entries = await store.load();
    expect(entries, hasLength(1));
    expect(entries.single.entryKey, 'rar:e02');
  });

  group('WatchedEpisodeStore', () {
    WatchedEpisodeEntry watched(
      String path, {
      required String key,
      String title = 'bolum.mkv',
      int watchedAt = 1000,
    }) => WatchedEpisodeEntry(
      nzbPath: path,
      entryKey: key,
      title: title,
      watchedAtMs: watchedAt,
    );

    test('kayıt eklenip okunabiliyor (round-trip)', () async {
      final storage = _MemoryPreferenceStorage();
      final store = WatchedEpisodeStore(storage: storage);

      await store.add(watched('/media/paket.nzb', key: 'rar:e01'));

      final entries = await store.load();
      expect(entries, hasLength(1));
      expect(entries.single.nzbPath, '/media/paket.nzb');
      expect(entries.single.entryKey, 'rar:e01');
      expect(entries.single.title, 'bolum.mkv');
      expect(await store.watchedKeys('/media/paket.nzb'), {'rar:e01'});
    });

    test('watchedKeys yalnız hedef NZB’nin anahtarlarını döndürür', () async {
      final storage = _MemoryPreferenceStorage();
      final store = WatchedEpisodeStore(storage: storage);

      await store.add(watched('/media/a.nzb', key: 'rar:e01'));
      await store.add(watched('/media/a.nzb', key: 'rar:e02'));
      await store.add(watched('/media/b.nzb', key: 'rar:e01'));

      expect(await store.watchedKeys('/media/a.nzb'), {'rar:e01', 'rar:e02'});
      expect(await store.watchedKeys('/media/b.nzb'), {'rar:e01'});
      expect(await store.watchedKeys('/media/yok.nzb'), isEmpty);
    });

    test('aynı bölüm yeniden izlenirse kayıt güncellenir, çoğalmaz', () async {
      final storage = _MemoryPreferenceStorage();
      final store = WatchedEpisodeStore(storage: storage);

      await store.add(
        watched('/media/paket.nzb', key: 'rar:e01', watchedAt: 1),
      );
      await store.add(
        watched('/media/paket.nzb', key: 'rar:e02', watchedAt: 2),
      );
      await store.add(
        watched('/media/paket.nzb', key: 'rar:e01', watchedAt: 3),
      );

      final entries = await store.load();
      expect(entries, hasLength(2));
      // En güncel izlenme başta.
      expect(entries.first.entryKey, 'rar:e01');
      expect(entries.first.watchedAtMs, 3);
    });

    test('watched episodes survive more than 400 entries', () async {
      final storage = _MemoryPreferenceStorage();
      final store = WatchedEpisodeStore(storage: storage);

      for (var i = 0; i < 405; i++) {
        await store.add(
          watched('/media/paket-$i.nzb', key: 'rar:e01', watchedAt: i),
        );
      }

      final entries = await store.load();
      expect(entries, hasLength(405));
      expect(entries.first.nzbPath, '/media/paket-404.nzb');
      expect(entries.last.nzbPath, '/media/paket-0.nzb');
    });

    test('bulk watch and unwatch preserves unrelated entries', () async {
      final store = WatchedEpisodeStore(storage: _MemoryPreferenceStorage());
      await store.add(watched('/media/other.nzb', key: 'rar:e01'));
      const paths = {'/media/episode1080.nzb': 'ep1', '/media/episode4k.nzb': 'ep1'};
      await store.setPathsWatched(paths, watched: true);
      expect((await store.load()).length, 3);
      await store.setPathsWatched(paths, watched: true);
      expect((await store.load()).length, 3);
      await store.setPathsWatched(paths, watched: false);
      expect((await store.load()).single.nzbPath, '/media/other.nzb');
    });

    test('bozuk JSON boş listeye düşer', () async {
      final storage = _MemoryPreferenceStorage()
        ..values[WatchedEpisodeStore.storageKey] = '{bozuk';
      final store = WatchedEpisodeStore(storage: storage);

      expect(await store.load(), isEmpty);
      expect(await store.watchedKeys('/media/a.nzb'), isEmpty);
    });

    test('remove yalnız hedef bölümü; entryKey’siz tüm NZB’yi siler', () async {
      final storage = _MemoryPreferenceStorage();
      final store = WatchedEpisodeStore(storage: storage);

      await store.add(watched('/media/a.nzb', key: 'rar:e01', watchedAt: 1));
      await store.add(watched('/media/a.nzb', key: 'rar:e02', watchedAt: 2));
      await store.add(watched('/media/b.nzb', key: 'rar:e01', watchedAt: 3));

      await store.remove('/media/a.nzb', entryKey: 'rar:e01');
      expect(await store.watchedKeys('/media/a.nzb'), {'rar:e02'});

      await store.remove('/media/a.nzb');
      expect(await store.watchedKeys('/media/a.nzb'), isEmpty);
      expect(await store.watchedKeys('/media/b.nzb'), {'rar:e01'});
    });

    test('eşzamanlı sekme mutasyonları kayıp kayıt üretmez', () async {
      final storage = _DelayedMemoryPreferenceStorage();
      final history = PlaybackHistoryStore(storage: storage);
      final watchedStore = WatchedEpisodeStore(storage: storage);

      await Future.wait([
        history.save(entry('/media/a.nzb', updatedAt: 1)),
        history.save(entry('/media/b.nzb', updatedAt: 2)),
        history.save(entry('/media/c.nzb', updatedAt: 3)),
        watchedStore.add(watched('/media/a.nzb', key: 'rar:e01', watchedAt: 1)),
        watchedStore.add(watched('/media/b.nzb', key: 'rar:e02', watchedAt: 2)),
      ]);

      expect((await history.load()).map((item) => item.nzbPath).toSet(), {
        '/media/a.nzb',
        '/media/b.nzb',
        '/media/c.nzb',
      });
      expect(await watchedStore.watchedKeys('/media/a.nzb'), {'rar:e01'});
      expect(await watchedStore.watchedKeys('/media/b.nzb'), {'rar:e02'});
    });
  });

  group('shrinkThumbnail', () {
    test('downscales a full HD frame to 640 px wide', () {
      final frame = img.Image(width: 1920, height: 1080);
      img.fill(frame, color: img.ColorRgb8(255, 138, 92));
      final big = Uint8List.fromList(img.encodeJpg(frame, quality: 95));
      final small = shrinkThumbnail(big)!;
      final decoded = img.decodeJpg(small)!;
      expect(decoded.width, thumbnailWidth);
      expect(decoded.height, 360);
      expect(small.length, lessThan(big.length));
    });

    test('returns null for bytes that are not an image', () {
      expect(shrinkThumbnail(Uint8List.fromList(List.filled(200, 7))), isNull);
    });
  });
}

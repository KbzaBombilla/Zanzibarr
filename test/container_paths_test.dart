import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/player/media_preferences.dart';
import 'package:zanzibarr/player/playback_history.dart';
import 'package:zanzibarr/storage/container_paths.dart';

class _MemoryStorage implements PlayerPreferenceStorage {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

void main() {
  const oldSupport =
      '/var/mobile/Containers/Data/Application/OLD-UUID/Library/Application Support';

  tearDown(() => ContainerPaths.debugOverride(null));

  test('rebases a path from a previous iOS container', () {
    final paths = ContainerPaths.forTesting({
      '/Library/Application Support':
          '/var/mobile/Containers/Data/Application/NEW-UUID/Library/Application Support',
    });
    final rebased = paths.rebase('$oldSupport/nzb_library/film.nzb');
    expect(
      rebased!.replaceAll('\\', '/'),
      '/var/mobile/Containers/Data/Application/NEW-UUID/Library/Application Support/nzb_library/film.nzb',
    );
  });

  test('leaves current-container and foreign paths alone', () {
    final paths = ContainerPaths.forTesting({
      '/Library/Application Support': '/c/NEW/Library/Application Support',
    });
    expect(paths.rebase('/c/NEW/Library/Application Support/a.nzb'), isNull);
    expect(paths.rebase('/media/movies/a.nzb'), isNull);
  });

  test('stable key is identical before and after a container move', () {
    final before = ContainerPaths.forTesting({
      '/Library/Application Support': '/c/OLD/Library/Application Support',
    });
    final after = ContainerPaths.forTesting({
      '/Library/Application Support': '/c/NEW/Library/Application Support',
    });
    expect(
      before.stableKey('/c/OLD/Library/Application Support/nzb_library/x.nzb'),
      after.stableKey('/c/NEW/Library/Application Support/nzb_library/x.nzb'),
    );
  });

  test('history entries follow the container move when the file exists', () async {
    final root = await Directory.systemTemp.createTemp('zanz_container_');
    addTearDown(() => root.delete(recursive: true));
    final support = Directory(
      '${root.path}/NEW/Library/Application Support/nzb_library',
    )..createSync(recursive: true);
    File('${support.path}/film.nzb').writeAsStringSync('<nzb/>');
    ContainerPaths.debugOverride(
      ContainerPaths.forTesting({
        '/Library/Application Support':
            '${root.path}/NEW/Library/Application Support',
      }),
    );
    final storage = _MemoryStorage();
    final store = PlaybackHistoryStore(storage: storage);
    storage.values[PlaybackHistoryStore.storageKey] =
        '{"version":1,"entries":[{"nzbPath":"$oldSupport/nzb_library/film.nzb",'
        '"title":"Film","positionSeconds":10,"durationSeconds":100,"updatedAtMs":1}]}';
    final entries = await store.load();
    expect(
      entries.single.nzbPath.replaceAll('\\', '/'),
      '${root.path.replaceAll('\\', '/')}/NEW/Library/Application Support/nzb_library/film.nzb',
    );
  });

  test('history entries with a missing file are kept unchanged', () async {
    ContainerPaths.debugOverride(
      ContainerPaths.forTesting({
        '/Library/Application Support':
            '/nonexistent/NEW/Library/Application Support',
      }),
    );
    final storage = _MemoryStorage();
    storage.values[PlaybackHistoryStore.storageKey] =
        '{"version":1,"entries":[{"nzbPath":"$oldSupport/gone.nzb",'
        '"title":"Film","positionSeconds":10,"durationSeconds":100,"updatedAtMs":1}]}';
    final entries = await PlaybackHistoryStore(storage: storage).load();
    expect(entries.single.nzbPath, '$oldSupport/gone.nzb');
  });

  group('library store robustness', () {
    late Directory root;
    setUp(
      () async => root = await Directory.systemTemp.createTemp('zanz_store_'),
    );
    tearDown(() async => root.delete(recursive: true));

    File nzb(String name, String id) {
      final dir = Directory('${root.path}/nzb_library')
        ..createSync(recursive: true);
      final file = File('${dir.path}/$name.nzb')
        ..writeAsStringSync(
          '<nzb><file><segments>'
          '<segment bytes="10" number="1">$id@x</segment></segments></file></nzb>',
        );
      file.setLastModifiedSync(
        DateTime.now().subtract(const Duration(minutes: 1)),
      );
      return file;
    }

    test(
      'scan writes a snapshot that a new instance can show instantly',
      () async {
        nzb('Some.Movie.2020.1080p', 'a');
        nzb('Other.Show.S01E02.720p', 'b');
        final scanned = await LocalLibraryStore(directory: root).scan();
        final snapshot = await LocalLibraryStore(
          directory: root,
        ).loadSnapshot();
        expect(
          snapshot.map((i) => i.nzbPath).toSet(),
          scanned.map((i) => i.nzbPath).toSet(),
        );
        expect(snapshot.where((i) => i.isEpisode).single.season, 1);
      },
    );

    test('a corrupt snapshot is ignored', () async {
      Directory('${root.path}/nzb_library').createSync(recursive: true);
      File(
        '${root.path}/nzb_library/catalog_snapshot_v1.json',
      ).writeAsStringSync('{nope');
      expect(await LocalLibraryStore(directory: root).loadSnapshot(), isEmpty);
    });

    test('read cache forgets removed files', () async {
      final keep = nzb('Keep.2020', 'a');
      final gone = nzb('Gone.2021', 'b');
      final store = LocalLibraryStore(directory: root);
      await store.scan();
      await gone.delete();
      await store.scan();
      final cache = File(
        '${root.path}/nzb_library/read_cache_v4.json',
      ).readAsStringSync();
      expect(cache, contains('Keep.2020'));
      expect(cache, isNot(contains('Gone.2021')));
      expect(keep.existsSync(), isTrue);
    });

    test('a corrupt favorites file is preserved and reads as empty', () async {
      Directory('${root.path}/nzb_library').createSync(recursive: true);
      final file = File('${root.path}/nzb_library/favorites.json')
        ..writeAsStringSync('[oops');
      expect(await LocalLibraryStore(directory: root).loadFavorites(), isEmpty);
      expect(file.existsSync(), isTrue);
      expect(
        Directory(
          '${root.path}/nzb_library',
        ).listSync().any((e) => e.path.contains('favorites.json.corrupt-')),
        isTrue,
      );
    });
  });

  group('nzbSegmentFingerprint', () {
    const a =
        '<nzb><file subject="x"><segments>'
        '<segment bytes="10" number="1">m1@x</segment></segments></file></nzb>';
    const reformatted =
        '<?xml version="1.0"?>\n<nzb>\n  <file subject="other">\n'
        '    <segments><segment number="1" bytes="10">&lt;m1@x&gt;</segment></segments>\n'
        '  </file>\n</nzb>';
    test('ignores formatting and subjects', () {
      expect(nzbSegmentFingerprint(a), isNotNull);
      expect(nzbSegmentFingerprint(a), nzbSegmentFingerprint(reformatted));
    });
    test('different message IDs differ', () {
      expect(
        nzbSegmentFingerprint(a),
        isNot(nzbSegmentFingerprint(a.replaceAll('m1@x', 'm2@x'))),
      );
    });
    test('incomplete NZB returns null', () {
      expect(nzbSegmentFingerprint('<nzb><file></file></nzb>'), isNull);
      expect(nzbSegmentFingerprint('not xml'), isNull);
    });
  });
}

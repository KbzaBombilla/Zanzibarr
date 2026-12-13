import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';

void main() {
  group('resolveNzbTitle', () {
    test('uses the biggest video of a Reborn manifest', () {
      final result = resolveNzbTitle(
        fileName: '01abfe62345ed96c15533d1b051c7a0b.nzb',
        manifestJson:
            '{"format":1,"files":['
            '{"original_name":"sample.txt","size":10},'
            '{"original_name":"extras/Mi Pelicula (2021) [tmdbid=1] 1080p.mkv",'
            '"size":1000}]}',
      );
      expect(result.title, 'Mi Pelicula');
      expect(result.year, 2021);
      expect(result.releaseName, 'Mi Pelicula (2021) [tmdbid=1] 1080p.mkv');
    });

    test('prefers a video over a bigger non-video file', () {
      final result = resolveNzbTitle(
        fileName: 'x.nzb',
        manifestJson:
            '{"files":[{"original_name":"Big.Archive.2001.rar","size":9000},'
            '{"original_name":"Real.Film.2015.mkv","size":10}]}',
      );
      expect(result.title, 'Real Film');
      expect(result.year, 2015);
    });

    test('falls back to the NZB meta title', () {
      final result = resolveNzbTitle(
        fileName: 'abc.nzb',
        nzbHead:
            '<nzb><head><meta type="title">Some.Movie.2019.1080p.WEB-DL-GRP'
            '</meta></head>',
      );
      expect(result.title, 'Some Movie');
      expect(result.year, 2019);
    });

    test('falls back to the file name', () {
      final result = resolveNzbTitle(fileName: 'Other.Movie.2020.2160p.nzb');
      expect(result.title, 'Other Movie');
      expect(result.year, 2020);
    });

    test('ignores a broken manifest', () {
      final result = resolveNzbTitle(
        fileName: 'Plain.Title.2001.nzb',
        manifestJson: '{nope',
      );
      expect(result.title, 'Plain Title');
      expect(result.year, 2001);
    });
  });

  group('LocalLibraryStore', () {
    late Directory root;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('zanzibarr_library_');
    });

    tearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    test('scans imported NZBs with sidecars and added folders', () async {
      final store = LocalLibraryStore(directory: root);
      final library = await store.libraryDirectory();
      File('${library.path}/abc.nzb').writeAsStringSync('<nzb></nzb>');
      File(
        '${library.path}/abc.manifest.json',
      ).writeAsStringSync('{"files":[{"original_name":"Zeta.Film.2018.mkv"}]}');

      final external = Directory('${root.path}/external')..createSync();
      File('${external.path}/Alpha.Movie.2010.nzb').writeAsStringSync('<nzb/>');
      File('${external.path}/notes.txt').writeAsStringSync('not an nzb');
      await store.addFolder(external.path);
      await store.addFolder(external.path); // no duplicates

      final items = await store.scan();
      expect(items.map((i) => i.title), ['Alpha Movie', 'Zeta Film']);
      expect(items.first.imported, isFalse);
      expect(items.first.folder, external.path);
      expect(items.last.imported, isTrue);
      expect(await store.loadFolders(), [external.path]);

      await store.removeFolder(external.path);
      expect((await store.scan()).map((i) => i.title), ['Zeta Film']);
    });

    test('remove deletes an imported NZB and its sidecar only', () async {
      final store = LocalLibraryStore(directory: root);
      final library = await store.libraryDirectory();
      final nzb = File('${library.path}/abc.nzb')..writeAsStringSync('<nzb/>');
      final sidecar = File('${library.path}/abc.manifest.json')
        ..writeAsStringSync('{"files":[]}');

      final item = (await store.scan()).single;
      await store.remove(item);
      expect(nzb.existsSync(), isFalse);
      expect(sidecar.existsSync(), isFalse);
      expect(await store.scan(), isEmpty);
    });

    test('a missing added folder is skipped', () async {
      final store = LocalLibraryStore(directory: root);
      await store.addFolder('${root.path}/does-not-exist');
      expect(await store.scan(), isEmpty);
    });
  });
}

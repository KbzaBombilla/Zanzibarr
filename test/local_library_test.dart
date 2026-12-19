import 'dart:convert';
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

  group('parseLibraryRelease', () {
    test('Reborn episode: 01x04 with tmdbid and episode title', () {
      final info = parseLibraryRelease(
        '01x04 - Episodio 4 [tmdbid=285636] 1080p [lat, eng] [Atmos, EAC3] '
        '[6ch, 6ch] (h264) (1,69 G).mkv',
      );
      expect(info.tmdbId, 285636);
      expect(info.season, 1);
      expect(info.episode, 4);
      expect(info.seriesTitle, isNull);
      expect(info.episodeTitle, 'Episodio 4');
    });

    test('scene episode: S02E10 with series title', () {
      final info = parseLibraryRelease('Some.Show.S02E10.1080p.WEB-DL-GRP.mkv');
      expect(info.season, 2);
      expect(info.episode, 10);
      expect(info.seriesTitle, 'Some Show');
      expect(info.episodeTitle, isNull);
    });

    test('legacy chapter labels and acronym spelling identify the same series', () {
      final first = parseLibraryRelease(
        'S.W.A.T. Exiles [HDTV 720p][Cap.101].mkv',
      );
      final second = parseLibraryRelease(
        'S.W.A.T Exiles [HDTV 720p][Cap.0102].mkv',
      );
      final explicit = parseLibraryRelease(
        'S-W-A-T-Exiles-1-Temporada-720p-1x03-(HDTV-720p).mkv',
      );
      expect(first.seriesTitle, 'SWAT Exiles');
      expect(second.seriesTitle, first.seriesTitle);
      expect(explicit.seriesTitle, first.seriesTitle);
      expect([first.season, second.season, explicit.season], [1, 1, 1]);
      expect([first.episode, second.episode, explicit.episode], [1, 2, 3]);
    });

    test('chapter labels do not invent seasons for ambiguous or zero codes', () {
      for (final name in [
        'Film.Cap.01.720p.mkv',
        'Film.Cap.20261.720p.mkv',
        'Film.Cap.100.720p.mkv',
        'Film.Cap.001.720p.mkv',
      ]) {
        expect(parseLibraryRelease(name).season, isNull, reason: name);
      }
    });

    test('movie: tmdbid but no episode; resolutions are not episodes', () {
      final info = parseLibraryRelease(
        'Oso vicioso (2023) [tmdbid=804150] 1920x1080 [spa] (h264).mkv',
      );
      expect(info.tmdbId, 804150);
      expect(info.season, isNull);
      expect(info.episode, isNull);
    });
  });

  group('groupSeries', () {
    LocalLibraryItem ep(String path, int? id, int s, int e, [String t = '']) =>
        LocalLibraryItem(
          nzbPath: path,
          releaseName: path,
          title: t,
          year: null,
          imported: true,
          tmdbId: id,
          season: s,
          episode: e,
        );

    test('merges TV groups after metadata resolves, retaining episode copies', () {
      final raw = groupSeries([
        for (var n = 1; n <= 7; n++) ep('main$n', null, 1, n, 'Example Show'),
        ep('alternate5', null, 1, 5, 'Example.Show'),
        ep('unrelated', null, 1, 1, 'Another Show'),
      ]);
      expect(mergeResolvedSeries(raw, {}), hasLength(3));
      final merged = mergeResolvedSeries(raw, {
        'title:example show': 101,
        'title:example.show': 101,
        'title:another show': 102,
      });
      expect(merged, hasLength(2));
      final series = merged.singleWhere((s) => s.tmdbId == 101);
      expect(series.episodeCount, 7);
      expect(series.episodes, hasLength(8));
      expect(series.episodes.where((e) => e.episode == 5).map((e) => e.nzbPath),
          unorderedEquals(['main5', 'alternate5']));
      expect(series.aliases, containsAll(['title:example show', 'title:example.show']));
      expect(raw, hasLength(3));
    });

    test('prefers explicit IDs and does not merge conflicting IDs', () {
      final raw = groupSeries([
        ep('a', 101, 2, 1),
        ep('b', null, 1, 1, 'Alias'),
        ep('c', 102, 1, 1),
      ]);
      final result = mergeResolvedSeries(raw, {
        'title:alias': 101,
        'tmdb:102': 101,
      });
      expect(result, hasLength(2));
      final series = result.singleWhere((s) => s.tmdbId == 101);
      expect(series.key, 'tmdb:101');
      expect(series.episodes.map((e) => e.nzbPath), ['b', 'a']);
      expect(series.aliases, contains('title:alias'));
    });

    test('next episode preserves versions and does not skip missing chapters', () {
      final current = ep('a', 1, 1, 1);
      final next = ep('b', 1, 1, 2);
      final copy = ep('b2', 1, 1, 2);
      final later = ep('c', 1, 1, 3);
      final season2 = ep('d', 1, 2, 1);
      expect(nextLibraryEpisode([current, next, copy, later], current),
          [next, copy]);
      expect(nextLibraryEpisode([current, later, season2], current), isEmpty);
      expect(nextLibraryEpisode([current, season2], current,
          expectedSeasonEpisodes: 3), isEmpty);
      expect(nextLibraryEpisode([current, season2], current,
          expectedSeasonEpisodes: 1), [season2]);
    });

    test('groups by tmdbid, sorts episodes, ignores movies', () {
      final movie = LocalLibraryItem(
        nzbPath: 'm',
        releaseName: 'm',
        title: 'Movie',
        year: 2020,
        imported: true,
      );
      final series = groupSeries([
        ep('a2', 1, 2, 1),
        movie,
        ep('a1', 1, 1, 3),
        ep('b1', null, 1, 1, 'Named Show'),
        ep('a0', 1, 1, 1),
      ]);
      expect(series, hasLength(2));
      // Adı olan önce, adsız (TMDB'den gelecek) sonra.
      expect(series.first.title, 'Named Show');
      final first = series.last;
      expect(first.tmdbId, 1);
      expect(first.episodes.map((e) => e.nzbPath), ['a0', 'a1', 'a2']);
      expect(first.seasons, [1, 2]);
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

    test('catalog arrivals establish baseline and remember new files', () async {
      final store = LocalLibraryStore(directory: root);
      LocalLibraryItem item(String name) => LocalLibraryItem(
          nzbPath: '${root.path}/$name.nzb', releaseName: name,
          title: name, year: null, imported: true);
      final a = item('first');
      final b = item('second');
      expect((await store.recordCatalogArrivals([a]))[a.nzbPath], 0);
      final second = await store.recordCatalogArrivals([a, b]);
      expect(second[a.nzbPath], 0);
      expect(second[b.nzbPath], greaterThan(0));
      expect(await LocalLibraryStore(directory: root).recordCatalogArrivals([a, b]), second);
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

    test('a manifest added after a scan is picked up on rescan', () async {
      final store = LocalLibraryStore(directory: root);
      final library = await store.libraryDirectory();
      File('${library.path}/0f1e2d.nzb').writeAsStringSync('<nzb/>');
      expect((await store.scan()).single.title, '0f1e2d');

      File('${library.path}/0f1e2d.manifest.json').writeAsStringSync(
        '{"files":[{"original_name":"Late.Manifest.2012.mkv"}]}',
      );
      final fresh = LocalLibraryStore(directory: root);
      expect((await fresh.scan()).single.title, 'Late Manifest');
    });

    test('batched scan keeps every file of a large folder', () async {
      final store = LocalLibraryStore(directory: root);
      final external = Directory('${root.path}/bulk')..createSync();
      for (var i = 0; i < 150; i++) {
        final n = i.toString().padLeft(3, '0');
        File('${external.path}/Film.$n.2000.nzb').writeAsStringSync('<nzb/>');
      }
      await store.addFolder(external.path);
      final items = await store.scan();
      expect(items, hasLength(150));
      expect(items.first.title, 'Film 000');
      expect(items.last.title, 'Film 149');
    });

    test('itemAtPath marks only library files as imported', () async {
      final store = LocalLibraryStore(directory: root);
      final library = await store.libraryDirectory();
      final own = File('${library.path}/Own.Film.2001.nzb')
        ..writeAsStringSync('<nzb/>');
      final external = Directory('${root.path}/ext')..createSync();
      final other = File('${external.path}/Other.Film.2002.nzb')
        ..writeAsStringSync('<nzb/>');
      expect((await store.itemAtPath(own.path))!.imported, isTrue);
      expect((await store.itemAtPath(other.path))!.imported, isFalse);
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

    test('scan marks Reborn episodes with series info', () async {
      final store = LocalLibraryStore(directory: root);
      final library = await store.libraryDirectory();
      File('${library.path}/e1.nzb').writeAsStringSync('<nzb/>');
      File('${library.path}/e1.manifest.json').writeAsStringSync(
        '{"files":[{"original_name":"01x02 - El billete [tmdbid=263346] '
        '1080p [spa] (h264) (1,97 G).mkv","size":5}]}',
      );
      final item = (await store.scan()).single;
      expect(item.isEpisode, isTrue);
      expect(item.tmdbId, 263346);
      expect(item.episodeTitle, 'El billete');
      expect(item.title, '');
    });

    test('legacy chapters group as one series with separate episodes', () async {
      final store = LocalLibraryStore(directory: root);
      final library = await store.libraryDirectory();
      for (final entry in {
        'a': 'S.W.A.T. Exiles [HDTV 720p][Cap.101].mkv',
        'b': 'S.W.A.T Exiles [HDTV 720p][Cap.102].mkv',
      }.entries) {
        File('${library.path}/${entry.key}.nzb').writeAsStringSync('<nzb/>');
        File('${library.path}/${entry.key}.manifest.json').writeAsStringSync(
          '{"files":[{"original_name":"${entry.value}","size":5}]}',
        );
      }
      final series = groupSeries(await store.scan()).single;
      expect(series.title, 'SWAT Exiles');
      expect(series.seasons, [1]);
      expect(series.episodes.map((item) => item.episode), [1, 2]);
    });

    test('old parsed cache is refreshed without changing NZB files', () async {
      final store = LocalLibraryStore(directory: root);
      final library = await store.libraryDirectory();
      final nzb = File('${library.path}/chapter.nzb')
        ..writeAsStringSync('<nzb/>');
      final sidecar = File('${library.path}/chapter.manifest.json')
        ..writeAsStringSync(
          '{"files":[{"original_name":"Example [Cap.101].mkv","size":5}]}',
        );
      expect((await store.scan()).single.isEpisode, isTrue);
      final cache = File('${library.path}/read_cache_v4.json');
      final records = jsonDecode(cache.readAsStringSync()) as Map;
      final record = records[nzb.path] as Map;
      record.remove('parserVersion');
      final item = record['item'] as Map;
      item['season'] = null;
      item['episode'] = null;
      item['title'] = 'Example Cap 101';
      cache.writeAsStringSync(jsonEncode(records));
      final reloaded = LocalLibraryStore(directory: root);
      final parsed = (await reloaded.scan()).single;
      expect(parsed.season, 1);
      expect(parsed.episode, 1);
      expect(parsed.title, 'Example');
      expect(nzb.readAsStringSync(), '<nzb/>');
      expect(sidecar.existsSync(), isTrue);
    });

    test('a missing added folder is skipped', () async {
      final store = LocalLibraryStore(directory: root);
      await store.addFolder('${root.path}/does-not-exist');
      expect(await store.scan(), isEmpty);
    });
  });
}

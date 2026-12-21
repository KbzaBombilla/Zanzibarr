import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/player/library_episode_run.dart';

LocalLibraryItem item(String path, int id, int season, int episode, String quality) =>
    LocalLibraryItem(nzbPath: path, releaseName: '$path $quality', title: 'Show',
      year: null, imported: true, tmdbId: id, season: season, episode: episode);

void main() {
  test('only the active library episode can request advancement', () {
    final run = LibraryEpisodeRun('first', 'Episode 2');
    LibraryEpisodeRun.active = run;
    addTearDown(() => LibraryEpisodeRun.active = null);
    expect(LibraryEpisodeRun.nextLabelFor('wrong'), isNull);
    expect(LibraryEpisodeRun.advanceFromPlayer('wrong'), isFalse);
    expect(run.advance, isFalse);
    expect(LibraryEpisodeRun.nextLabelFor('first'), 'Episode 2');
    expect(LibraryEpisodeRun.advanceFromPlayer('first'), isTrue);
    expect(run.advance, isTrue);
  });
  test('the cloud catalog run accepts only its own prepared NZB', () {
    final run = LibraryEpisodeRun('cloud:episode-1', 'Episode 2');
    LibraryEpisodeRun.active = run;
    addTearDown(() => LibraryEpisodeRun.active = null);
    expect(LibraryEpisodeRun.nextLabelFor('/cache/episode1.nzb'), isNull);
    run.bindPreparedPath('/cache/episode1.nzb');
    expect(LibraryEpisodeRun.nextLabelFor('/cache/episode1.nzb'), 'Episode 2');
    expect(LibraryEpisodeRun.advanceFromPlayer('/cache/unrelated.nzb'), isFalse);
    expect(LibraryEpisodeRun.advanceFromPlayer('/cache/episode1.nzb'), isTrue);
    expect(run.advance, isTrue);
  });

  test('resume follows next episode and prefers the same resolution', () {
    final library = [
      item('first', 10, 1, 1, '1080p'),
      item('wrong-series', 11, 1, 2, '1080p'),
      item('4k', 10, 1, 2, '4K'),
      item('hd', 10, 1, 2, '1080p'),
    ];
    expect(nextFromLibrarySnapshot(library, 'first')?.nzbPath, 'hd');
    expect(nextFromLibrarySnapshot(library, 'hd'), isNull);
  });
  test('does not jump over a missing episode or unverified season boundary', () {
    final library = [
      item('first', 10, 1, 1, '1080p'),
      item('third', 10, 1, 3, '1080p'),
      item('season2', 10, 2, 1, '1080p'),
    ];
    expect(nextFromLibrarySnapshot(library, 'first'), isNull);
    expect(nextFromLibrarySnapshot(library, 'third'), isNull);
    expect(nextFromLibrarySnapshot(library, 'absent'), isNull);
  });
}

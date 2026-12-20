import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/movie_progress.dart';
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

LocalLibraryItem _movie(String path, {int? tmdb = 603}) => LocalLibraryItem(
    nzbPath: path, releaseName: path, title: 'Matrix', year: 1999,
    imported: true, tmdbId: tmdb);

void main() {
  test('identity is the TMDB film, never the file or an episode', () {
    expect(MovieProgressStore.identityFor(_movie('/a/matrix.1080p.nzb')), 'tmdb:603');
    expect(MovieProgressStore.identityFor(_movie('/a/matrix.2160p.nzb')), 'tmdb:603');
    expect(MovieProgressStore.identityFor(_movie('/a/x.nzb', tmdb: null)), isNull);
    expect(MovieProgressStore.identityFor(const LocalLibraryItem(nzbPath: '/s.nzb',
        releaseName: 's', title: 's', year: null, imported: true, tmdbId: 1,
        season: 1, episode: 2)), isNull);
  });

  test('a different cut does not inherit the position', () {
    expect(MovieProgressStore.compatibleDurations(8160, 8200), isTrue);
    expect(MovieProgressStore.compatibleDurations(8160, 8160 + 90), isTrue);
    // Director's cut: +20 min.
    expect(MovieProgressStore.compatibleDurations(8160, 9360), isFalse);
    expect(MovieProgressStore.compatibleDurations(0, 8160), isFalse);
  });

  test('1080p progress resumes on the 4K copy of the same cut', () async {
    final store = MovieProgressStore(storage: _Memory());
    await store.record('tmdb:603', position: const Duration(minutes: 40),
        duration: const Duration(minutes: 136));
    expect(await store.resumeFor('tmdb:603', const Duration(minutes: 136, seconds: 30)),
        const Duration(minutes: 40));
    expect(await store.resumeFor('tmdb:603', const Duration(minutes: 160)), isNull);
    expect(await store.resumeFor('tmdb:604', const Duration(minutes: 136)), isNull);
  });

  test('finishing marks seen; manual marks win over playback', () async {
    final store = MovieProgressStore(storage: _Memory());
    await store.record('tmdb:1', position: const Duration(minutes: 133),
        duration: const Duration(minutes: 136));
    var entry = (await store.load())['tmdb:1']!;
    expect(entry.watched, isTrue);
    expect(entry.started, isFalse);

    await store.setWatched('tmdb:1', false);
    entry = (await store.load())['tmdb:1']!;
    expect(entry.watched, isFalse);

    await store.setWatched('tmdb:2', true);
    expect((await store.load())['tmdb:2']!.watched, isTrue);

    // A new playback after «pendiente» shows the real progress again.
    await store.record('tmdb:1', position: const Duration(minutes: 10),
        duration: const Duration(minutes: 136));
    entry = (await store.load())['tmdb:1']!;
    expect(entry.manual, isNull);
    expect(entry.started, isTrue);
  });

  test('corrupt storage reads as empty, never throws', () async {
    final memory = _Memory()..values[MovieProgressStore.storageKey] = '{nope';
    expect(await MovieProgressStore(storage: memory).load(), isEmpty);
  });
}

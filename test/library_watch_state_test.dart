import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/catalog/catalog_service.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/library_watch_state.dart';

LocalLibraryItem ep(String path, int episode) => LocalLibraryItem(
  nzbPath: path, releaseName: path, title: 'Series', year: null,
  imported: true, season: 1, episode: episode,
);

void main() {
  const seasons = [CatalogSeason(seasonNumber: 1, name: 'S1', episodeCount: 2)];
  test('quality variants count once; new episodes reopen watched state', () {
    final files = [ep('a', 1), ep('a4k', 1), ep('b', 2)];
    final complete = LibraryWatchState(files, {'a', 'b'});
    expect(complete.watched.length, 2);
    expect(complete.allAvailableWatched, isTrue);
    expect(complete.seriesFinished('Ended', seasons), isTrue);
    expect(complete.seriesFinished('Returning Series', seasons), isFalse);
    final imported = LibraryWatchState([...files, ep('c', 3)], {'a', 'b'});
    expect(imported.allAvailableWatched, isFalse);
  });
  test('partial library never claims the entire ended series was watched', () {
    final partial = LibraryWatchState([ep('b', 2)], {'b'});
    expect(partial.allAvailableWatched, isTrue);
    expect(partial.seriesFinished('Ended', seasons), isFalse);
    expect(partial.seriesFinished(null, seasons), isFalse);
    expect(LibraryWatchState([], {}).allAvailableWatched, isFalse);
  });
}

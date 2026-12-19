import '../catalog/catalog_service.dart';
import 'local_library.dart';

/// Count logical episodes, not files: 1080p and 4K are the same episode.
class LibraryWatchState {
  LibraryWatchState(Iterable<LocalLibraryItem> episodes, Set<String> watchedPaths) {
    for (final item in episodes) {
      final season = item.season;
      final episode = item.episode;
      if (season == null || episode == null) continue;
      final key = (season, episode);
      available.add(key);
      if (watchedPaths.contains(item.nzbPath)) watched.add(key);
    }
  }

  final Set<(int, int)> available = {};
  final Set<(int, int)> watched = {};

  bool get allAvailableWatched =>
      available.isNotEmpty && watched.length == available.length;

  /// Do not label an ongoing or partially imported show as finished.
  bool seriesFinished(String? status, Iterable<CatalogSeason> seasons) {
    if (!allAvailableWatched || (status != 'Ended' && status != 'Canceled')) {
      return false;
    }
    final regular = seasons.where((s) => s.seasonNumber > 0).toList();
    if (regular.isEmpty || regular.any((s) => s.episodeCount <= 0)) return false;
    for (final season in regular) {
      for (var n = 1; n <= season.episodeCount; n++) {
        if (!watched.contains((season.seasonNumber, n))) return false;
      }
    }
    return true;
  }
}

import '../metadata/metadata_service.dart';
import 'saga_discovery_screen.dart';

/// Ranking only intersects the public TMDB chart with available library IDs.
List<DiscoveryEntry> cinematicPopular(
  Iterable<DiscoveryEntry> library, Iterable<int> chart,
) {
  final entries = {for (final item in library) if (item.movie) item.id: item};
  return [
    for (final id in chart.toSet())
      if (entries.containsKey(id)) entries[id]!,
  ].take(10).toList();
}

List<DiscoveryEntry> cinematicBest(Iterable<DiscoveryEntry> library) {
  final entries = library.where((entry) =>
    (entry.metadata?.tmdbVotes ?? 0) >= 500 &&
    entry.metadata?.tmdbRating != null).toList()
    ..sort((a, b) {
      final order = b.metadata!.tmdbRating!.compareTo(a.metadata!.tmdbRating!);
      if (order != 0) return order;
      final votes = b.metadata!.tmdbVotes!.compareTo(a.metadata!.tmdbVotes!);
      return votes != 0 ? votes : a.id.compareTo(b.id);
    });
  return entries;
}

int cinematicRank(String key, DateTime day) {
  var hash = day.year * 10000 + day.month * 100 + day.day;
  for (final unit in key.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return hash;
}

bool cinematicHasArt(MediaMetadata? data) =>
    data?.backdropUrl() != null || data?.posterUrl() != null;

typedef CinematicCollection = ({
  String title, List<DiscoveryEntry> entries,
});

/// Genre/year collections are based on existing metadata, never title guesses
/// for genres. Holiday titles require an explicit holiday-related title.
List<CinematicCollection> cinematicCollections(
  Iterable<DiscoveryEntry> library, DateTime now, {required bool spanish,}
) {
  final items = library.toList();
  bool genre(DiscoveryEntry e, List<String> names) =>
      e.metadata?.genres.any((g) => names.contains(g.toLowerCase())) ?? false;
  final week = now.subtract(Duration(days: now.weekday - 1));
  final result = <CinematicCollection>[];
  void add(String es, String en, bool Function(DiscoveryEntry) matches) {
    final entries = items.where(matches).toList()
      ..sort((a, b) => cinematicRank('${a.id}', week)
          .compareTo(cinematicRank('${b.id}', week)));
    if (entries.length >= 2 && entries.any((e) => cinematicHasArt(e.metadata))) {
      result.add((title: spanish ? es : en, entries: entries));
    }
  }
  if (now.month == 12) {
    add('Especial Navidad', 'Christmas', (e) {
      final title = e.title.toLowerCase();
      return ['navidad', 'christmas', 'noel', 'santa claus']
          .any(title.contains);
    });
  }
  if (now.month == 10) {
    add('Especial Halloween', 'Halloween',
        (e) => genre(e, ['terror', 'horror']));
  }
  add('Una noche de misterio', 'Mystery night',
      (e) => genre(e, ['misterio', 'mystery', 'thriller', 'suspense']));
  add('Cine de los 90', '90s cinema',
      (e) => e.movie && (e.year ?? 0) >= 1990 && (e.year ?? 0) <= 1999);
  add('Grandes aventuras', 'Great adventures',
      (e) => genre(e, ['aventura', 'adventure', 'aventuras']));
  add('Ciencia ficción', 'Science fiction',
      (e) => genre(e, ['ciencia ficción', 'science fiction', 'sci-fi & fantasy']));
  add('Comedia para todos', 'Comedy',
      (e) => genre(e, ['comedia', 'comedy']));
  add('Cine de los 2000', '2000s cinema',
      (e) => e.movie && (e.year ?? 0) >= 2000 && (e.year ?? 0) <= 2009);
  add('Drama', 'Drama', (e) => genre(e, ['drama']));
  // Seasonal collection stays first, other collections rotate each week.
  final seasonal = result.where((e) => ['Especial Navidad', 'Christmas',
    'Especial Halloween', 'Halloween'].contains(e.title)).toList();
  final regular = result.where((e) => !seasonal.contains(e)).toList()
    ..sort((a, b) => cinematicRank(a.title, week)
      .compareTo(cinematicRank(b.title, week)));
  return [...seasonal, ...regular].take(4).toList();
}

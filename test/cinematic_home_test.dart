import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/cinematic_home.dart';
import 'package:zanzibarr/library/saga_discovery_screen.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';

DiscoveryEntry entry(int id, {String title = 'Title', int year = 1995,
  double rating = 8, int votes = 700, List<String> genres = const ['Mystery'],
  bool art = true}) => DiscoveryEntry(id: id, title: title, year: year,
    metadata: MediaMetadata(tmdbRating: rating, tmdbVotes: votes, genres: genres,
      backdropPath: art ? '/image.jpg' : null), open: () {});

void main() {
  test('weekly chart is deduplicated and restricted to available movies', () {
    final library = [entry(1), entry(2), entry(-1)];
    expect(cinematicPopular(library, [8, 2, 2, -1, 1]).map((e) => e.id), [2, 1]);
    expect(cinematicPopular(library, [99]), isEmpty);
  });

  test('best ratings exclude too few votes and order by rating and votes', () {
    final library = [entry(1, rating: 9, votes: 499), entry(2, rating: 8),
      entry(-3, rating: 9), entry(4, rating: 8, votes: 1000)];
    expect(cinematicBest(library).map((e) => e.id), [-3, 4, 2]);
  });

  test('holiday and weekly collections contain only matching library entries', () {
    final library = [entry(1, title: 'Navidad en casa'), entry(2, title: 'Christmas Day'),
      entry(3, title: 'Other', year: 2005, genres: const ['Comedy'])];
    final result = cinematicCollections(library, DateTime(2026, 12, 22), spanish: true);
    expect(result.first.title, 'Especial Navidad');
    expect(result.first.entries.map((e) => e.id).toSet(), {1, 2});
    expect(result.map((e) => e.title).toSet().length, result.length);
    final again = cinematicCollections(library, DateTime(2026, 12, 23), spanish: true);
    expect(again.map((e) => e.title), result.map((e) => e.title));
  });

  test('empty library or only unillustrated metadata yields no fake collections', () {
    expect(cinematicCollections([], DateTime(2026, 12, 22), spanish: true), isEmpty);
    expect(cinematicCollections([entry(1, art: false), entry(2, art: false)],
      DateTime(2026, 12, 22), spanish: true), isEmpty);
  });

  test('daily rank ignores time of day', () {
    expect(cinematicRank('movie:1', DateTime(2026, 12, 22, 1)),
      cinematicRank('movie:1', DateTime(2026, 12, 22, 23)));
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/catalog_projection.dart';

void main() {
  test('large exact identities retain first match and reject contradictory IMDb', () {
    final catalog = ExactCatalogIndex<int>();
    const length = 50000;
    for (var i = 1; i <= length; i++) {
      catalog.add(i, imdb: 'tt$i', tmdb: i);
    }
    for (var i = 1; i <= length; i++) {
      if (catalog.find(imdb: 'tt$i', tmdb: i) != i) fail('missing $i');
      if (catalog.find(tmdb: i) != i) fail('missing TMDB $i');
    }
    expect(catalog.find(imdb: 'tt999999', tmdb: 1), isNull);
    final partial = ExactCatalogIndex<String>();
    partial.add('older fallback', tmdb: 7);
    partial.add('later exact', imdb: 'tt7', tmdb: 7);
    expect(partial.find(imdb: 'tt7', tmdb: 7), 'older fallback');
    expect(partial.find(imdb: 'tt7'), 'later exact');
    final absent = ExactCatalogIndex<String>()..add('unknown');
    expect(absent.find(), isNull);
  });

  test('snapshot projection computes once per immutable input revision', () {
    final projection = CatalogProjection<List<int>>();
    final snapshot = List.generate(50000, (i) => i);
    var calls = 0;
    List<int> compute() { calls++; return snapshot.reversed.toList(); }
    final first = projection.get((snapshot, 1), compute);
    for (var i = 0; i < 200; i++) {
      expect(identical(projection.get((snapshot, 1), compute), first), isTrue);
    }
    expect(calls, 1);
    expect(identical(projection.get((snapshot, 2), compute), first), isFalse);
    expect(calls, 2);
  });
}

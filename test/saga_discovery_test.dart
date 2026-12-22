import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/saga_discovery.dart';

void main() {
  test('saga narrative order differs from release; missing titles not playable', () {
    final saga = SagaDefinition.parse('[["star","Star Wars","narrativo",[1893,11,-82856],[11,1893,-82856]]]')[0];
    final local = {11,1893};
    expect(saga.available(local), [1893,11]);
    expect(saga.available(local, releaseOrder:true), [11,1893]);
    expect(saga.available({-82856}), [-82856]);
  });
  test('real sagas exclude even populated universe guides and series', () {
    const definitions = [
      SagaDefinition('harry', 'Harry Potter', 'narrativo', [1, 2, 3], [1, 2, 3]),
      SagaDefinition('tmdb:1241', 'Harry Potter - Colección', 'estreno', [3, 2, 1], [1, 2, 3]),
      SagaDefinition('wizard', 'Mundo mágico', 'narrativo', [4, 5, 1, 2, 3], [1, 2, 3, 4, 5]),
      SagaDefinition('tmdb:435259', 'Animales fantásticos', 'estreno', [4, 5], [4, 5]),
      SagaDefinition('swat', 'S.W.A.T.', 'estreno', [-6, -7], [-6, -7]),
      SagaDefinition('chicago', 'One Chicago', 'estreno', [-8, -9], [-8, -9]),
      SagaDefinition('tmdb:42', 'Real collection', 'estreno', [-10, 11, 12, 12], [-10, 12, 11]),
      SagaDefinition('mcu', 'Marvel — UCM', 'narrativo', [1, 4, 11, 12], [1, 4, 11, 12]),
    ];
    final sagas = normalizeMovieSagas(definitions, {1, 2, 4, 5, -6, -7, -8, -9, 11, 12});
    expect(sagas.map((s) => s.id), containsAll(['harry', 'tmdb:435259', 'tmdb:42']));
    expect(sagas.length, 3);
    final mixed = sagas.singleWhere((s) => s.id == 'tmdb:42');
    expect(mixed.narrative, [11, 12]);
    expect(mixed.release, [12, 11]);
    final extended = normalizeMovieSagas(definitions, {1, 2, 4, 11, 12});
    expect(extended.map((s) => s.id), unorderedEquals(['harry', 'tmdb:42']));
  });

  test('canonical order wins even when TMDB collection is listed first', () {
    const definitions = [
      SagaDefinition('tmdb:1241', 'Collection', 'estreno', [2, 1, 3], [2, 1, 3]),
      SagaDefinition('harry', 'Saga', 'narrativo', [1, 2], [2, 1]),
    ];
    final sagas = normalizeMovieSagas(definitions, {1, 2});
    expect(sagas.single.id, 'harry');
    expect(sagas.single.narrative, [1, 2, 3]);
    expect(sagas.single.release, [2, 1, 3]);
  });

  test('Spider-Man partial library cannot resurrect mixed or subset aliases', () {
    const definitions = [
      SagaDefinition('spider', 'Spider-Man universos', 'narrativo', [557, 558, 559, 315635, 429617, 634649], [557, 558, 559, 315635, 429617, 634649]),
      SagaDefinition('raimi', 'Raimi', 'narrativo', [557, 558, 559], [557, 558, 559]),
      SagaDefinition('amazing', 'Amazing', 'narrativo', [1930, 102382], [1930, 102382]),
      SagaDefinition('spidermcu', 'UCM', 'narrativo', [315635, 429617, 634649], [315635, 429617, 634649]),
      SagaDefinition('spiderverse', 'Spider-Verse', 'narrativo', [324857, 569094], [324857, 569094]),
      SagaDefinition('tmdb:556', 'Spider-Man - Colección', 'estreno', [557, 558, 559, 1930, 102382, 315635, 429617, 634649], [557, 558, 559, 1930, 102382, 315635, 429617, 634649]),
      SagaDefinition('tmdb:999', 'Spider-Man (Vengadores)', 'estreno', [315635, 429617], [315635, 429617]),
    ];
    final sagas = normalizeMovieSagas(definitions, {557, 315635, 429617, 634649});
    expect(sagas.single.id, 'spidermcu');
    expect(sagas.single.name, 'Spider-Man (Tom Holland)');
    final complete = normalizeMovieSagas(definitions, {557, 558, 559, 1930, 102382, 315635, 429617, 634649, 324857, 569094});
    expect(complete.map((s) => s.id), ['raimi', 'amazing', 'spidermcu', 'spiderverse']);
    final ids = complete.expand((s) => s.narrative).toList();
    expect(ids.length, ids.toSet().length);
  });

  test('official collections deduplicate by identity, not translated name', () {
    const definitions = [
      SagaDefinition('tmdb:5', 'Nombre', 'estreno', [1, 2], [1, 2]),
      SagaDefinition('tmdb:5', 'Other name', 'estreno', [1, 2, 3], [1, 2, 3]),
      SagaDefinition('tmdb:6', 'Alias', 'estreno', [1, 2], [1, 2]),
      SagaDefinition('tmdb:7', 'Nombre', 'estreno', [4, 5], [4, 5]),
      SagaDefinition('tmdb:8', 'Different name, same movies', 'estreno', [2, 3], [2, 3]),
      SagaDefinition('invented', 'Unknown guide', 'estreno', [6, 7], [6, 7]),
    ];
    final sagas = normalizeMovieSagas(definitions, {1, 2, 3, 4, 5, 6, 7});
    expect(sagas.map((s) => s.id), ['tmdb:5', 'tmdb:7']);
    expect(sagas.first.narrative, [1, 2, 3]);
  });

  test('Star Wars keeps official film membership and narrative order', () {
    const definitions = [
      SagaDefinition('starwars', 'Guía', 'narrativo', [-1, 1893, 11, 999], [11, 1893, -1, 999]),
      SagaDefinition('tmdb:10', 'Star Wars Collection', 'estreno', [11, 1893, 1894], [11, 1893, 1894]),
    ];
    final sagas = normalizeMovieSagas(definitions, {11, 1893, 1894, 999, -1});
    expect(sagas.single.name, 'Star Wars');
    expect(sagas.single.narrative, [1893, 11, 1894]);
    expect(sagas.single.release, [11, 1893, 1894]);
  });

  test('monthly rank combines observations, removes duplicate and TV IDs', () {
    final value = MonthlyTrendEstimate.rank({
      '2026-12-01':[5,7,5,-4],
      '2026-12-02':[7,5,9],
    });
    expect(value.days,2);
    expect(value.ids,[5,7,9]);
  });
}

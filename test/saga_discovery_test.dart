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
  test('movie sagas ignore series, deduplicate collections and hide redundant universes', () {
    const definitions = [
      SagaDefinition('harry', 'Harry Potter', 'narrativo', [1, 2, 3], [1, 2, 3]),
      SagaDefinition('tmdb:1241', 'Harry Potter - Colección', 'estreno', [3, 2, 1], [1, 2, 3]),
      SagaDefinition('wizard', 'Mundo mágico', 'narrativo', [4, 5, 1, 2, 3], [1, 2, 3, 4, 5]),
      SagaDefinition('swat', 'S.W.A.T.', 'estreno', [-6, -7], [-6, -7]),
      SagaDefinition('chicago', 'One Chicago', 'estreno', [-8, -9], [-8, -9]),
      SagaDefinition('mixed', 'Mixed', 'narrativo', [-10, 11, 12, 12], [-10, 12, 11]),
    ];
    final sagas = normalizeMovieSagas(definitions, {1, 2, -6, -7, -8, -9, 11, 12});
    expect(sagas.map((s) => s.id), ['harry', 'mixed']);
    expect(sagas.last.narrative, [11, 12]);
    expect(sagas.last.release, [12, 11]);
    final extended = normalizeMovieSagas(definitions, {1, 2, 4, 11, 12});
    expect(extended.map((s) => s.id), ['harry', 'wizard', 'mixed']);
  });
  test('curated order wins even when TMDB collection is listed first', () {
    const definitions = [
      SagaDefinition('tmdb:1', 'Collection', 'estreno', [2, 1], [2, 1]),
      SagaDefinition('curated', 'Saga', 'narrativo', [1, 2], [2, 1]),
    ];
    final sagas = normalizeMovieSagas(definitions, {1, 2});
    expect(sagas.single.id, 'curated');
    expect(sagas.single.narrative, [1, 2]);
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

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/saga_discovery.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';

void main() {
  test('saga narrative order differs from release; missing titles not playable', () {
    final saga = SagaDefinition.parse('[["star","Star Wars","narrativo",[1893,11,-82856],[11,1893,-82856]]]')[0];
    final local = {11,1893};
    expect(saga.available(local), [1893,11]);
    expect(saga.available(local, releaseOrder:true), [11,1893]);
    expect(saga.available({-82856}), [-82856]);
  });
  test('major universes replace sub-sagas and arbitrary TMDB collections', () {
    const definitions = [
      SagaDefinition('mcu', 'Marvel', 'narrativo', [3, 1, 2, 4], [1, 2, 3, 4]),
      SagaDefinition('harry', 'Harry', 'narrativo', [5, 6, 7], [5, 6, 7]),
      SagaDefinition('dc', 'DC', 'continuidades separadas', [8, 9, 10], [9, 8, 10]),
      SagaDefinition('avengers', 'Vengadores', 'estreno', [1, 2, 3], [1, 2, 3]),
      SagaDefinition('spidermcu', 'Spider-Man', 'estreno', [2, 3, 4], [2, 3, 4]),
      SagaDefinition('tmdb:1241', 'Harry alias', 'estreno', [5, 6, 7], [5, 6, 7]),
      SagaDefinition('tmdb:42', 'Collection', 'estreno', [11, 12, 13], [11, 12, 13]),
      SagaDefinition('tmdb:295', 'Two films', 'estreno', [14, 15], [14, 15]),
      SagaDefinition('swat', 'S.W.A.T.', 'estreno', [-6, -7], [-6, -7]),
    ];
    final sagas = normalizeMovieSagas(definitions, {
      1, 2, 5, 6, 8, 9, 11, 12, 13, 14, 15, -6, -7,
    });
    expect(sagas.map((s) => s.id), ['mcu', 'harry', 'dc']);
    expect(sagas.first.narrative, [3, 1, 2, 4]);
    expect(sagas.first.available({1, 2}), [1, 2]);
    expect(sagas.first.release, [1, 2, 3, 4]);
  });

  test('editorial order and identity survive aliases, duplicates and TV IDs', () {
    const definitions = [
      SagaDefinition('tmdb:1241', 'Alias', 'estreno', [2, 1, 3, 99], [2, 1, 3, 99]),
      SagaDefinition('harry', 'Saga', 'narrativo', [3, 1, 2, 2, -7], [1, 3, 1, -7]),
      SagaDefinition('harry', 'Duplicate', 'estreno', [1, 2, 3, 99], [1, 2, 3, 99]),
    ];
    final sagas = normalizeMovieSagas(definitions, {1, 2, 3, 99, -7});
    expect(sagas.single.id, 'harry');
    expect(sagas.single.narrative, [3, 1, 2]);
    expect(sagas.single.release, [1, 3, 2]);
    expect(normalizeMovieSagas(definitions, {1}), isEmpty);
  });

  test('bundled major sagas are cinematic, ordered and non-overlapping', () {
    final definitions = SagaDefinition.parse(
        File('assets/marea_sagas.json').readAsStringSync());
    final all = definitions.expand((s) => s.narrative).toSet();
    final sagas = normalizeMovieSagas(definitions, all);
    expect(sagas.map((s) => s.id), containsAll([
      'mcu', 'harry', 'dc', 'starwars', 'hobbitlotr', 'tmdb:295',
      'tmdb:9485', 'tmdb:328', 'tmdb:87359', 'tmdb:404609',
    ]));
    expect(sagas.map((s) => s.id), isNot(contains('spidermcu')));
    expect(sagas.map((s) => s.id), isNot(contains('avengers')));
    final ids = sagas.expand((s) => s.narrative).toList();
    expect(ids.length, ids.toSet().length);
    for (final saga in sagas) {
      expect(saga.narrative.length, greaterThanOrEqualTo(3));
      expect(saga.narrative.every((id) => id > 0), isTrue);
      expect(saga.release, unorderedEquals(saga.narrative));
    }
    final mcu = sagas.first;
    expect(mcu.id, 'mcu');
    expect(mcu.narrative, containsAll([1726, 24428, 315635, 634649, 969681]));
    expect(mcu.narrative.first, 1771);
    expect(mcu.release.first, 1726);
    final dc = sagas.singleWhere((s) => s.id == 'dc');
    expect(dc.narrative, containsAll([49521, 1061474, 1081003]));
    expect(dc.viewingNote(true), contains('continuidades distintas'));
    final star = sagas.singleWhere((s) => s.id == 'starwars');
    expect(star.narrative.first, 1893);
    expect(star.release.first, 11);
  });

  test('DC chooses an available Justice League cut without counting two films', () {
    const definitions = [
      SagaDefinition('dc', 'DC', 'continuidades separadas',
          [49521, 141052, 1061474], [49521, 141052, 1061474]),
    ];
    final alternate = normalizeMovieSagas(definitions, {49521, 791373});
    expect(alternate.single.narrative, [49521, 791373, 1061474]);
    final both = normalizeMovieSagas(definitions, {49521, 791373, 141052});
    expect(both.single.narrative, [49521, 141052, 1061474]);
  });

  test('new verified movie collections need three members and do not duplicate major sagas', () {
    const definitions = [
      SagaDefinition('harry', 'Harry', 'narrativo', [1,2,3], [1,2,3]),
    ];
    const data = [
      MediaMetadata(tmdbId:'1', collectionId: 100, collectionName:'Overlap'),
      MediaMetadata(tmdbId:'2', collectionId: 100, collectionName:'Overlap'),
      MediaMetadata(tmdbId:'3', collectionId: 100, collectionName:'Overlap'),
      MediaMetadata(tmdbId:'4', collectionId: 200, collectionName:'New', releaseDate:'2020-01-01'),
      MediaMetadata(tmdbId:'5', collectionId: 200, collectionName:'New', releaseDate:'2019-01-01'),
      MediaMetadata(tmdbId:'6', collectionId: 200, collectionName:'New', releaseDate:'2021-01-01'),
      MediaMetadata(tmdbId:'7', collectionId: 300, collectionName:'Only two'),
      MediaMetadata(tmdbId:'8', collectionId: 300, collectionName:'Only two'),
      MediaMetadata(tmdbId:'9', collectionId: 300, collectionName:'Only two', mediaType:'tv'),
    ];
    final sagas = withVerifiedMovieCollections(definitions, {1,2,3,4,5,6,7,8,9}, data);
    expect(sagas.map((s) => s.id), ['harry','tmdb:200']);
    expect(sagas.last.release,[5,4,6]);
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

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/movie_progress.dart';
import 'package:zanzibarr/library/saga_progress.dart';
import 'package:zanzibarr/library/saga_widgets.dart';

MovieProgressEntry _e(int id, double pos, double dur, {bool? manual, int at = 1}) =>
    MovieProgressEntry(identity: 'tmdb:$id', positionSeconds: pos,
        durationSeconds: dur, updatedAtMs: at, manual: manual);

void main() {
  // «Crónicas de Bajamar», the gallery sample: 8 films, 5 and 7 missing,
  // 1–3 seen, 4 at 46 %.
  const order = [1, 2, 3, 4, 5, 6, 7, 8];
  const available = {1, 2, 3, 4, 6, 8};
  final progress = {
    'tmdb:1': _e(1, 0, 6000, manual: true),
    'tmdb:2': _e(2, 5900, 6000),
    'tmdb:3': _e(3, 0, 6000, manual: true),
    'tmdb:4': _e(4, 2760, 6000, at: 9),
  };

  test('gallery sample: 37,5 % of the saga, 50 % of what is available', () {
    final saga = SagaProgress.compute(order, available, progress);
    expect(saga.total, 8);
    expect(saga.available, 6);
    expect(saga.watched, 3);
    expect(saga.sagaFraction, 0.375);
    expect(saga.availableFraction, 0.5);
    expect(saga.stage, SagaStage.inProgress);
    expect(saga.next!.id, 4);
    expect(saga.films[4].state, SagaFilmState.unavailable);
    expect(saga.films[3].progress, closeTo(0.46, 0.001));
  });

  test('continue = first pending film when none is started', () {
    final saga = SagaProgress.compute(order, available,
        {for (final e in progress.entries) if (e.key != 'tmdb:4') e.key: e.value});
    expect(saga.next!.id, 4);
    final fresh = SagaProgress.compute(order, available, const {});
    expect(fresh.stage, SagaStage.notStarted);
    expect(fresh.next!.id, 1);
  });

  test('all available seen vs whole saga seen', () {
    final all = {for (final id in available) 'tmdb:$id': _e(id, 0, 1, manual: true)};
    expect(SagaProgress.compute(order, available, all).stage, SagaStage.availableDone);
    final every = {for (final id in order) 'tmdb:$id': _e(id, 0, 1, manual: true)};
    final done = SagaProgress.compute(order, available, every);
    expect(done.stage, SagaStage.complete);
    expect(done.next, isNull);
    // Films seen before leaving the library still count, but are not «available».
    expect(done.available, 6);
    expect(done.watchedAvailable, 6);
  });

  test('duplicate ids and series are ignored', () {
    final saga = SagaProgress.compute([1, 1, -50, 2], {1, 2}, const {});
    expect(saga.total, 2);
  });

  test('remaining time only when every runtime is known', () {
    final saga = SagaProgress.compute(order, available, progress);
    // 4 at 46 % of 100 min + 6 + 8 at 100 min each.
    expect(saga.remainingMinutes((_) => 100), 254);
    expect(saga.remainingMinutes((id) => id == 8 ? null : 100), isNull);
  });

  testWidgets('tide gauge and stage line render with reduced motion', (tester) async {
    final saga = SagaProgress.compute(order, available, progress);
    await tester.pumpWidget(MaterialApp(home: MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: Scaffold(body: Column(children: [
        TideGauge(available: saga.availableFraction, saga: saga.sagaFraction,
            size: 112, label: 'disponible'),
        SizedBox(width: 300, child: SagaStageBar(films: saga.films)),
      ])),
    )));
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('disponible'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

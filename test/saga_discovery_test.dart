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
  test('monthly rank combines observations, removes duplicate and TV IDs', () {
    final value = MonthlyTrendEstimate.rank({
      '2026-12-01':[5,7,5,-4],
      '2026-12-02':[7,5,9],
    });
    expect(value.days,2);
    expect(value.ids,[5,7,9]);
  });
}

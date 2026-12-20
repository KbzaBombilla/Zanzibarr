import 'package:flutter_test/flutter_test.dart';
import '../lib/accounts/welcome_posters.dart';

void main() {
  test('failed and duplicate posters are skipped', () async {
    final result = await prepareWelcomePosterGroup<String>(
      ['bad', 'a', 'a', 'b', 'c', 'd', 'e', 'f'],
      (url) async => url == 'bad' ? null : url,
    );
    expect(result.map((entry) => entry.key), ['a', 'b', 'c', 'd', 'e']);
  });

  test('all failed keeps the last working group', () async {
    final result = await prepareWelcomePosterGroup<String>(
      ['bad', 'broken'],
      (url) async { throw StateError('failed'); },
      previous: [const MapEntry('old', 'image')],
    );
    expect(result.single.key, 'old');
  });

  test('partial group retains previously verified art', () async {
    final result = await prepareWelcomePosterGroup<String>(
      ['new', 'bad', 'old'],
      (url) async => url == 'new' ? url : null,
      previous: [const MapEntry('old', 'image')],
    );
    expect(result.map((entry) => entry.key), ['new', 'old']);
  });
}

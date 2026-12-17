import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/resolution_observations.dart';

void main() {
  test('decoded dimensions classify cropped video without guessing from HDR', () {
    expect(ResolutionObservations.classify(3840, 1608), 4);
    expect(ResolutionObservations.classify(1920, 804), 3);
    expect(ResolutionObservations.classify(1280, 720), 2);
    expect(ResolutionObservations.classify(0, 0), isNull);
  });
  test('observations persist by cloud content ID across container moves', () async {
    final dir = await Directory.systemTemp.createTemp('resolution-test');
    addTearDown(() => dir.delete(recursive: true));
    final id = List.filled(64, 'a').join();
    final ns = List.filled(64, 'b').join();
    final path = '/old/marea_cloud/$ns/files/$id.nzb';
    final rebased = '/new/marea_cloud/$ns/files/$id.nzb';
    final cache = ResolutionObservations(directory: dir);
    await cache.remember(path, 3840, 2160);
    final reopened = ResolutionObservations(directory: dir);
    await reopened.load();
    expect(reopened.rankFor(rebased), 4);
    expect(reopened.rankFor('/local/$id.nzb'), isNull);
  });
}

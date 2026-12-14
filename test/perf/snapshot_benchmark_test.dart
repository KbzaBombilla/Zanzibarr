// Measures the new instant-open path (catalog snapshot). Disabled unless
// ZANZIBARR_BENCH=1; see library_scale_benchmark_test.dart.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';

void main() {
  final enabled = Platform.environment['ZANZIBARR_BENCH'] == '1';
  final sizes =
      (Platform.environment['ZANZIBARR_BENCH_SIZES'] ?? '500,5000,10000,30000')
          .split(',')
          .map((s) => int.parse(s.trim()));
  for (final size in sizes) {
    test('snapshot open for $size titles', () async {
      final root = await Directory.systemTemp.createTemp('zanz_snap_');
      try {
        final dir = Directory('${root.path}/nzb_library')..createSync();
        final old = DateTime.now().subtract(const Duration(minutes: 5));
        for (var i = 0; i < size; i++) {
          final f = File('${dir.path}/Synthetic.Movie.$i.${1950 + i % 70}.1080p.nzb')
            ..writeAsStringSync('<nzb><file><segments><segment bytes="1" number="1">m$i@x</segment></segments></file></nzb>');
          f.setLastModifiedSync(old);
        }
        await LocalLibraryStore(directory: root).scan();
        final watch = Stopwatch()..start();
        final items = await LocalLibraryStore(directory: root).loadSnapshot();
        // ignore: avoid_print
        print('BENCH $size snapshot_open=${watch.elapsedMilliseconds}ms items=${items.length}');
        expect(items, hasLength(size));
      } finally {
        await root.delete(recursive: true);
      }
    }, skip: enabled ? false : 'set ZANZIBARR_BENCH=1 to run', timeout: const Timeout(Duration(minutes: 20)));
  }
}

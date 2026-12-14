// Synthetic library scale benchmark.
//
// Disabled by default so `flutter test` stays fast. Run explicitly with:
//   ZANZIBARR_BENCH=1 flutter test test/perf/library_scale_benchmark_test.dart
// Optional: ZANZIBARR_BENCH_SIZES=500,5000 to choose library sizes.
//
// The data is fully synthetic (fake message IDs, invented titles). Timings are
// printed as `BENCH <size> <phase> <ms>` lines and are collected into
// PERFORMANCE_REPORT.md by hand; nothing here asserts a speed threshold.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';

String _nzb(int i) {
  final buffer = StringBuffer()
    ..write(
      '<?xml version="1.0" encoding="UTF-8"?>\n<nzb xmlns="http://www.newzbin.com/DTD/2003/nzb">\n',
    )
    ..write(
      '<head><meta type="title">Synthetic.Title.$i.${1950 + i % 70}.1080p.WEB-DL.x264</meta></head>\n',
    )
    ..write(
      '<file poster="bench@example.invalid" date="0" subject="synthetic $i">\n<groups><group>alt.binaries.test</group></groups>\n<segments>\n',
    );
  for (var s = 1; s <= 40; s++) {
    buffer.write(
      '<segment bytes="768000" number="$s">part$s.file$i@synthetic.invalid</segment>\n',
    );
  }
  buffer.write('</segments>\n</file>\n</nzb>\n');
  return buffer.toString();
}

String _name(int i) {
  if (i % 10 < 3) {
    // 30 % episodes spread over ~1 series per 40 episodes.
    final series = i ~/ 40;
    return 'Synthetic.Show.$series.S0${1 + (i % 4)}E${(i % 20 + 1).toString().padLeft(2, '0')}.1080p.WEB.h264-GRP$i';
  }
  return 'Synthetic.Movie.$i.${1950 + i % 70}.1080p.BluRay.x264-GRP';
}

Future<void> _populate(Directory library, int size) async {
  final dir = Directory('${library.path}${Platform.pathSeparator}nzb_library');
  await dir.create(recursive: true);
  final old = DateTime.now().subtract(const Duration(minutes: 5));
  for (var i = 0; i < size; i++) {
    final file = File('${dir.path}${Platform.pathSeparator}${_name(i)}.nzb');
    await file.writeAsString(_nzb(i));
    await file.setLastModified(old);
  }
}

Future<int> _time(Future<void> Function() body) async {
  final watch = Stopwatch()..start();
  await body();
  return watch.elapsedMilliseconds;
}

void main() {
  final enabled = Platform.environment['ZANZIBARR_BENCH'] == '1';
  final sizes =
      (Platform.environment['ZANZIBARR_BENCH_SIZES'] ?? '500,5000,10000,30000')
          .split(',')
          .map((s) => int.parse(s.trim()))
          .toList();

  for (final size in sizes) {
    test(
      'library scan scales to $size synthetic titles',
      () async {
        final root = await Directory.systemTemp.createTemp('zanz_bench_');
        try {
          await _populate(root, size);
          var count = 0;
          final cold = await _time(() async {
            count = (await LocalLibraryStore(directory: root).scan()).length;
          });
          final warmStore = LocalLibraryStore(directory: root);
          final relaunch = await _time(() async {
            await warmStore.scan();
          });
          final rescan = await _time(() async {
            await warmStore.scan();
          });
          // ignore: avoid_print
          print(
            'BENCH $size items=$count cold_scan=${cold}ms relaunch_scan=${relaunch}ms rescan_same_instance=${rescan}ms',
          );
          expect(count, size);
        } finally {
          await root.delete(recursive: true);
        }
      },
      skip: enabled ? false : 'set ZANZIBARR_BENCH=1 to run',
      timeout: const Timeout(Duration(minutes: 30)),
    );
  }
}

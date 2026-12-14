// Regression: off-thread JSON/XML work used to capture `this` in
// Isolate.run and silently fail for large libraries/NZBs.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';

void main() {
  late Directory root;
  setUp(() async => root = await Directory.systemTemp.createTemp('zanz_big_'));
  tearDown(() async => root.delete(recursive: true));

  test(
    'large read cache and snapshot survive a new instance',
    () async {
      final dir = Directory('${root.path}/nzb_library')..createSync();
      final old = DateTime.now().subtract(const Duration(minutes: 2));
      for (var i = 0; i < 2100; i++) {
        File('${dir.path}/Movie.$i.2001.nzb')
          ..writeAsStringSync(
            '<nzb><file><segments><segment bytes="1" number="1">m$i@x</segment></segments></file></nzb>',
          )
          ..setLastModifiedSync(old);
      }
      await LocalLibraryStore(directory: root).scan();
      final cache = File('${dir.path}/read_cache_v4.json');
      expect(cache.existsSync(), isTrue);
      expect(cache.lengthSync(), greaterThan(256 * 1024));
      expect(
        await LocalLibraryStore(directory: root).loadSnapshot(),
        hasLength(2100),
      );
      expect(await LocalLibraryStore(directory: root).scan(), hasLength(2100));
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'a large NZB is fingerprinted off-thread and deduplicated on import',
    () async {
      final buffer = StringBuffer('<nzb><file><segments>');
      for (var s = 1; s <= 2000; s++) {
        buffer.write(
          '<segment bytes="700000" number="$s">part$s.big@x</segment>',
        );
      }
      buffer.write('</segments></file></nzb>');
      final source = File('${root.path}/Big.Pack.S01.nzb')
        ..writeAsStringSync(buffer.toString());
      expect(source.lengthSync(), greaterThan(64 * 1024));
      final store = LocalLibraryStore(directory: root);
      expect(await store.importFiles([XFile(source.path)]), 1);
      expect(await store.importFiles([XFile(source.path)]), 0);
      expect(store.lastSkippedDuplicates, 1);
    },
  );
}

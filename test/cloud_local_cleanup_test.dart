import 'dart:io';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';

String hash(String text) => sha256.convert(utf8.encode(text)).toString();

void main() {
  test('only matching private copies are removed; history and unrelated files stay', () async {
    final root = await Directory.systemTemp.createTemp('cloud-clean-test');
    addTearDown(() => root.delete(recursive: true));
    final imported = await Directory('${root.path}/imported').create();
    final inbox = await Directory('${root.path}/inbox').create();
    final nested = await Directory('${inbox.path}/nested').create();
    final external = await Directory('${root.path}/external').create();
    Future<File> file(Directory d, String name, String content) =>
        File('${d.path}/$name').writeAsString(content);
    final match = await file(imported, 'match.nzb', 'one');
    final side = await file(imported, 'match.manifest.json', 'manifest');
    final mirror = await file(nested, 'match.nzb', 'two');
    final history = await file(inbox, 'history.nzb', 'two');
    final unknown = await file(inbox, 'unknown.nzb', 'not in catalog');
    final mismatch = await file(inbox, 'different.nzb', 'one');
    final differentSide = await file(inbox, 'different.manifest.json', 'different');
    final outside = await file(external, 'match.nzb', 'two');
    final settings = await file(imported, 'favorites.json', '[]');
    final result = await removeCatalogMatchedLocalCopies(
      imported: imported, inbox: inbox,
      signatures: {'${hash('one')}|${hash('manifest')}', '${hash('two')}|-'},
      protected: (p) => p == history.path,
    );
    expect(result.removed, 2);
    expect(result.retained, 3);
    expect(result.failed, 0);
    for (final f in [match, side, mirror]) { expect(await f.exists(), isFalse); }
    for (final f in [history, unknown, mismatch, differentSide, outside, settings]) {
      expect(await f.exists(), isTrue);
    }
  });
}

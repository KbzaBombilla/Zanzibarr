import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/cloud_library.dart';

void main() {
  const token = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final nzb = sha256.convert(utf8.encode('synthetic file')).toString();
  final id = sha256.convert(utf8.encode('$nzb:')).toString();
  final entry = {'id': id, 'releaseName': 'Sample (2026) 1080p', 'nzb': nzb};

  test('only HTTPS origins and URL-safe read tokens are accepted', () {
    final config = CloudLibraryConfig('https://example.workers.dev', token);
    expect(config.endpoint.origin, 'https://example.workers.dev');
    expect(config.namespace, hasLength(64));
    for (final url in ['http://example.com', 'https://example.com/?token=x',
        'https://user@example.com', 'https://example.com/path']) {
      expect(() => CloudLibraryConfig(url, token), throwsFormatException);
    }
    expect(() => CloudLibraryConfig('https://example.com', 'short'), throwsFormatException);
  });

  test('catalog preserves content identity and rejects malformed entries', () {
    final catalog = CloudCatalog.parse({'version': 1, 'entries': [entry]});
    expect(catalog.entries.single.id, id);
    expect(catalog.entries.single.contentSignature, '$nzb|-');
    expect(catalog.entries.single.releaseName, 'Sample (2026) 1080p');
    expect(() => CloudCatalog.parse({'version': 1, 'entries': [entry, entry]}), throwsFormatException);
    expect(() => CloudEntry.fromJson({...entry, 'nzb': '../secret'}), throwsFormatException);
    expect(() => CloudEntry.fromJson({...entry, 'id': nzb}), throwsFormatException);
    expect(() => CloudCatalog.parse({'version': 2, 'entries': []}), throwsFormatException);
  });

  test('file pair identity preserves distinct manifests', () {
    final manifest = sha256.convert(utf8.encode('synthetic metadata')).toString();
    final pairId = sha256.convert(utf8.encode('$nzb:$manifest')).toString();
    final pair = CloudEntry.fromJson({...entry, 'id': pairId, 'manifest': manifest});
    expect(pair.contentSignature, '$nzb|$manifest');
    expect(pair.contentSignature, isNot(CloudEntry.fromJson(entry).contentSignature));
  });

  test('recognizes virtual cloud paths without matching local imports', () {
    expect(CloudLibrary.isCloudPath('/tmp/marea_cloud/$id/files/$id.nzb'), isTrue);
    expect(CloudLibrary.isCloudPath('/tmp/nzb_library/$id.nzb'), isFalse);
  });
}

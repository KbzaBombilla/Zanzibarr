import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:zanzibarr/remote/device_setup_settings.dart';
import 'package:zanzibarr/settings/provider_settings.dart';
import 'package:zanzibarr/library/cloud_library.dart';

class _TestCloud extends CloudLibrary {
  CloudFailure? failure;
  @override
  Future<int> verifyConnection(CloudLibraryConfig c) async {
    final reason = failure;
    if (reason != null) throw CloudConnectionException(reason);
    return 3;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const token = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final nzb = sha256.convert(utf8.encode('synthetic file')).toString();
  final id = sha256.convert(utf8.encode('$nzb:')).toString();
  final entry = {'id': id, 'releaseName': 'Sample (2026) 1080p', 'nzb': nzb};

  test('failed TV verification retains pending credentials without replacing active settings', () async {
    final stored = <String, String>{};
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
        final args = (call.arguments as Map).cast<String, dynamic>();
        final key = args['key'] as String;
        switch (call.method) {
          case 'read': return stored[key];
          case 'write': stored[key] = args['value'] as String; return null;
          case 'delete': stored.remove(key); return null;
          default: return null;
        }
      });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, null));
    final cloud = _TestCloud();
    final old = CloudLibraryConfig('https://old.example.com', token);
    final next = CloudLibraryConfig('https://new.example.com', token);
    await cloud.saveVerifiedConnection(old);
    final payload = <String, Object?>{
      'version': 1,
      'provider': const ProviderProfile(id: 'test', host: 'news.example.com',
        username: 'test', password: 'TESTPASS123').toJson(),
      'cloud': next.toJson(),
      'metadata': {'tmdbApiKey': '', 'omdbApiKey': '', 'enabled': true},
      'locale': 'es',
      'playback': {'seekStepSeconds': 10},
    };
    cloud.failure = CloudFailure.tls;
    final settings = DeviceSetupSettings(cloud: cloud);
    await expectLater(settings.apply(payload),
      throwsA(isA<DeviceSetupFailure>().having((e) => e.code, 'code', 'cloud-tls-pending')));
    expect((await cloud.config())?.endpoint.origin, old.endpoint.origin);
    expect((await cloud.pendingConfig())?.endpoint.origin, next.endpoint.origin);
    expect((await ProviderSettingsStore().load()).isComplete, isFalse);
    cloud.failure = null;
    expect(await cloud.connect((await cloud.pendingConfig())!), 3);
    expect(await cloud.pendingConfig(), isNull);
    expect((await cloud.config())?.endpoint.origin, next.endpoint.origin);
    expect(await settings.apply(payload), 3);
    expect((await settings.providers.load()).isComplete, isTrue);
  });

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

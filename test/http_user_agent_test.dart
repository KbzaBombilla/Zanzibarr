import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/settings/http_user_agent.dart';

const _channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
final _memoryStorage = <String, String>{};

void _mockSecureStorage() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
        final args = (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
        final key = args['key'] as String?;
        switch (call.method) {
          case 'read':
            return _memoryStorage[key];
          case 'write':
            _memoryStorage[key!] = args['value'] as String;
            return null;
          case 'delete':
            _memoryStorage.remove(key);
            return null;
        }
        return null;
      });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    _memoryStorage.clear();
    _mockSecureStorage();
  });

  test(
    'boş ve özel User-Agent kaydı uygulanır, sıfırlanır ve header üretir',
    () async {
      final applied = <String>[];
      final store = HttpUserAgentStore(
        apply: (value) async => applied.add(value),
      );

      expect(await store.load(), isEmpty);
      expect(applied.single, isEmpty);
      expect(httpUserAgentHeaders, isEmpty);

      await store.save('  ExamplePlayer/4.2 (TV)  ');
      expect(applied.last, 'ExamplePlayer/4.2 (TV)');
      expect(_memoryStorage['http.userAgent'], 'ExamplePlayer/4.2 (TV)');
      expect(httpUserAgentHeaders, {'User-Agent': 'ExamplePlayer/4.2 (TV)'});

      await store.save('');
      expect(applied.last, isEmpty);
      expect(_memoryStorage['http.userAgent'], isEmpty);
      expect(httpUserAgentHeaders, isEmpty);
    },
  );

  test('geçersiz karakterler ve uzun değer uygulanmadan reddedilir', () async {
    final store = HttpUserAgentStore(apply: (_) async {});
    for (final value in [
      'x' * 201,
      'bad\r\nInjected: yes',
      'bad\u0000',
      'bad\u007f',
      'Zanzibarr-ü',
    ]) {
      await expectLater(store.save(value), throwsFormatException);
    }
    expect(_memoryStorage, isEmpty);
    expect(httpUserAgentHeaders, isEmpty);
  });

  test('uygulama hatası depoya başarılı kayıt gibi yazılmaz', () async {
    final store = HttpUserAgentStore(
      apply: (_) async => throw StateError('engine not ready'),
    );
    await expectLater(store.save('Example/1.0'), throwsA(isA<StateError>()));
    expect(_memoryStorage, isEmpty);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/cast/cast_service.dart';

void main() {
  test('decodes nested platform channel maps without a type cast error', () {
    final raw = <Object?>[
      <Object?, Object?>{
        'id': 'cast-1',
        'name': 'Test TV',
        'protocol': 'chromecast',
        'address': '192.168.1.50',
        'port': 8009,
        'metadata': <Object?, Object?>{'fn': 'Test TV', 'md': 'Test model'},
      },
      <Object?, Object?>{
        'id': 'airplay-1',
        'name': 'Test AirPlay',
        'protocol': 'airplay',
        'address': '192.168.1.51',
        'port': 7000,
        'metadata': <Object?, Object?>{},
      },
    ];
    final devices = decodeBonjourDevices(raw);
    expect(devices.length, 2);
    expect(devices.first.protocol, CastProtocol.chromecast);
    expect(devices.first.metadata['fn'], 'Test TV');
    expect(devices.last.protocol, CastProtocol.airplay);
  });

  test('ignores malformed entries without losing valid devices', () {
    final devices = decodeBonjourDevices(<Object?>[
      null,
      <Object?, Object?>{'name': 'Incomplete'},
      <Object?, Object?>{
        'id': 'valid',
        'name': 'TV',
        'protocol': 'airplay',
        'address': '192.168.1.52',
        'port': 7000,
        'metadata': <Object?, Object?>{'name': 'TV', 42: null},
      },
    ]);
    expect(devices.length, 1);
    expect(devices.single.metadata, {'name': 'TV'});
    expect(decodeBonjourDevices(null), isEmpty);
  });
}

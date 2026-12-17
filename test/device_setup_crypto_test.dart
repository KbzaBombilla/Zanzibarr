import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/remote/device_setup_crypto.dart';

void main() {
  const session = DeviceSetupChallenge('0123456789abcdef0123456789abcdef', 'phone', 'tv');
  const code = 'aabb ccdd eeff 0011 2233 4455';
  const payload = <String, Object?>{'version': 1, 'password': 'TESTPASS123'};

  test('setup is encrypted and authenticated; wrong code or session fails', () async {
    final envelope = await session.seal(code, payload);
    expect(envelope.toString(), isNot(contains('TESTPASS123')));
    expect(await session.open(code, envelope), payload);
    await expectLater(session.open('123456789012345678901234', envelope), throwsA(anything));
    const wrongTv = DeviceSetupChallenge('0123456789abcdef0123456789abcdef', 'phone', 'other');
    await expectLater(wrongTv.open(code, envelope), throwsA(anything));
    final tampered = Map<String, Object?>.of(envelope)..['mac'] = 'AAAAAAAAAAAAAAAAAAAAAA==';
    await expectLater(session.open(code, tampered), throwsA(anything));
    expect(session.receipt(code, 1), isNot(session.receipt(code, 2)));
  });
}

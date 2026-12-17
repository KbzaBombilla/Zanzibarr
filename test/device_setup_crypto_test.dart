import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/remote/device_setup_crypto.dart';

void main() {
  const id = '0123456789abcdef0123456789abcdef';
  const payload = <String, Object?>{'version': 1, 'password': 'TESTPASS123'};

  test('ephemeral exchange verifies the code and encrypts the setup', () async {
    final phone = await DeviceSetupExchange.create();
    final tv = await DeviceSetupExchange.create();
    expect(DeviceSetupExchange.validPublicKey(phone.publicKey), isTrue);
    expect(DeviceSetupExchange.commitment(phone.publicKey), hasLength(64));
    expect(DeviceSetupExchange.commitment(phone.publicKey),
      isNot(DeviceSetupExchange.commitment(tv.publicKey)));
    final sender = await phone.establish(id: id, clientId: 'phone', tvId: 'tv',
      peerKey: tv.publicKey, isPhone: true);
    final receiver = await tv.establish(id: id, clientId: 'phone', tvId: 'tv',
      peerKey: phone.publicKey, isPhone: false);
    expect(sender.code, matches(RegExp(r'^\d{6}$')));
    expect(sender.matchesCode('${receiver.code.substring(0, 3)} ${receiver.code.substring(3)}'), isTrue);
    final incorrect = receiver.code == '000000' ? '111111' : '000000';
    expect(sender.matchesCode(incorrect), isFalse);

    final envelope = await sender.seal(payload);
    expect(envelope.toString(), isNot(contains('TESTPASS123')));
    expect(await receiver.open(envelope), payload);
    expect(sender.receipt(42), receiver.receipt(42));
    expect(sender.receipt(1), isNot(sender.receipt(2)));
    final wrongTv = await tv.establish(id: id, clientId: 'phone', tvId: 'other',
      peerKey: phone.publicKey, isPhone: false);
    await expectLater(wrongTv.open(envelope), throwsA(anything));
    final attacker = await DeviceSetupExchange.create();
    final foreign = await attacker.establish(id: id, clientId: 'phone', tvId: 'tv',
      peerKey: phone.publicKey, isPhone: false);
    await expectLater(foreign.open(envelope), throwsA(anything));
    final tampered = Map<String, Object?>.of(envelope)..['mac'] = 'AAAAAAAAAAAAAAAAAAAAAA==';
    await expectLater(receiver.open(tampered), throwsA(anything));
    expect(DeviceSetupExchange.validPublicKey('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA='), isFalse);
  });
}

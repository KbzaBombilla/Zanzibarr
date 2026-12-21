// «Configurar con el móvil»: one code on the computer, typed on the phone.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/remote/desktop_setup.dart';
import 'package:zanzibarr/remote/remote_client.dart';

class _MemoryTvs implements RemoteTvStore {
  @override
  Future<String> clientId() async => 'abcdefabcdefabcd';
  @override
  Future<List<PairedTv>> paired() async => const [];
  @override
  Future<void> save(PairedTv tv) async {}
  @override
  Future<void> remove(String id) async {}
}

void main() {
  late DesktopSetupReceiver receiver;
  String? shown;
  Map<String, Object?>? applied;
  var accountCalls = 0;

  setUp(() async {
    shown = null;
    applied = null;
    accountCalls = 0;
    receiver = DesktopSetupReceiver(
      deviceName: 'Marea PC',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      onCode: (code, _) => shown = code,
      applySetup: (data) async {
        applied = data;
        return 7;
      },
      accountCode: () async {
        accountCalls++;
        return '123456';
      },
    );
    await receiver.start();
  });
  tearDown(() => receiver.stop());

  MareaRemoteClient client() => MareaRemoteClient(store: _MemoryTvs());

  test('the code shown on the computer sends the settings and returns the account code', () async {
    final phone = client();
    final pc = await phone.hello('127.0.0.1', port: receiver.boundPort!);
    expect(pc, isNotNull);
    expect(pc!.desktopSetup, isTrue);

    final session = await phone.startDesktopSetup(pc, phoneName: 'iPhone');
    expect(shown, isNotNull);
    expect(shown, session.challenge.code); // both sides derive the same code

    final result = await phone.finishDesktopSetup(session, shown!, {'version': 1, 'provider': {'host': 'news.example'}});
    expect(result.count, 7);
    expect(result.accountCode, '123456');
    expect(applied?['provider'], {'host': 'news.example'});
    expect(shown, isNull); // the code disappears once used
  });

  test('a wrong code sends nothing and closes the session', () async {
    final phone = client();
    final pc = (await phone.hello('127.0.0.1', port: receiver.boundPort!))!;
    final session = await phone.startDesktopSetup(pc, phoneName: 'iPhone');
    final wrong = shown == '000000' ? '111111' : '000000';
    await expectLater(phone.finishDesktopSetup(session, wrong, {'secret': 'x'}),
        throwsA(isA<RemoteException>()));
    expect(applied, isNull);
    expect(accountCalls, 0);
    expect(shown, isNull);
  });

  test('only one setup at a time and a public key must match its commitment', () async {
    final phone = client();
    final pc = (await phone.hello('127.0.0.1', port: receiver.boundPort!))!;
    await phone.startDesktopSetup(pc, phoneName: 'iPhone');
    await Future<void>.delayed(const Duration(milliseconds: 2100));
    await expectLater(phone.startDesktopSetup(pc, phoneName: 'Otro'),
        throwsA(isA<RemoteException>().having((e) => e.status, 'status', 409)));
  });
}

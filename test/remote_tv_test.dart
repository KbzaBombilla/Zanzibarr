// "Enviar a Marea TV": pairing, signed requests and play/control over a real
// loopback HTTP server (no TV needed).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/remote/remote_client.dart';
import 'package:zanzibarr/remote/device_setup_crypto.dart';
import 'package:zanzibarr/remote/remote_playback_hub.dart';
import 'package:zanzibarr/remote/remote_protocol.dart';
import 'package:zanzibarr/remote/remote_receiver.dart';

class _MemoryKeys implements RemoteKeyStore {
  final clientsMap = <String, ({String name, String key})>{};
  @override
  Future<String> deviceId() async => 'tv01tv01tv01tv01';
  @override
  Future<Map<String, ({String name, String key})>> clients() async => Map.of(clientsMap);
  @override
  Future<void> saveClient(String id, String name, String key) async =>
      clientsMap[id] = (name: name, key: key);
  @override
  Future<void> removeClient(String id) async => clientsMap.remove(id);
}

class _MemoryTvs implements RemoteTvStore {
  final tvs = <PairedTv>[];
  @override
  Future<String> clientId() async => 'abcdefabcdefabcd';
  @override
  Future<List<PairedTv>> paired() async => List.of(tvs);
  @override
  Future<void> save(PairedTv tv) async => tvs
    ..removeWhere((t) => t.id == tv.id)
    ..add(tv);
  @override
  Future<void> remove(String id) async => tvs.removeWhere((t) => t.id == id);
}

class _Host implements RemoteReceiverHost {
  String? code;
  String? opened;
  String? openedKey;
  @override
  void showPairingCode(String code, String phoneName) => this.code = code;
  @override
  void hidePairingCode() => code = null;
  @override
  Future<void> openPlayer(String nzbPath, {String? entryKey}) async {
    opened = nzbPath;
    openedKey = entryKey;
  }
}

class _Player implements RemotePlayerHandle {
  final calls = <String>[];
  @override
  RemoteStatus get status => const RemoteStatus(
        active: true,
        title: 'Faro norte',
        position: Duration(minutes: 42),
        duration: Duration(minutes: 110),
        playing: true,
      );
  @override
  Future<void> play() async => calls.add('play');
  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> seek(Duration position) async => calls.add('seek:${position.inSeconds}');
  @override
  Future<void> stop() async => calls.add('stop');
}

void main() {
  late Directory root;
  late _Host host;
  late _MemoryKeys keys;
  late RemotePlaybackHub hub;
  late MareaRemoteReceiver receiver;
  late MareaRemoteClient client;
  late MareaTv tv;
  String? setupCode;
  void Function()? approveSetup;
  late List<Map<String, Object?>> applied;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('marea_remote_test_');
    host = _Host();
    keys = _MemoryKeys();
    hub = RemotePlaybackHub();
    setupCode = null;
    approveSetup = null;
    applied = [];
    receiver = MareaRemoteReceiver(
      host: host,
      deviceName: 'Marea TV (LG)',
      library: LocalLibraryStore(directory: root),
      keys: keys,
      hub: hub,
      port: 0,
      address: InternetAddress.loopbackIPv4,
      showSetupCode: (code, approve, cancel) {
        setupCode = code;
        approveSetup = approve;
      },
      hideSetupCode: () { setupCode = null; approveSetup = null; },
      applySetup: (data) async { applied.add(data); return 42; },
    );
    await receiver.start();
    client = MareaRemoteClient(store: _MemoryTvs());
    tv = MareaTv(id: 'x', name: 'x', host: '127.0.0.1', port: receiver.boundPort!);
  });

  tearDown(() async {
    await receiver.stop();
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<PairedTv> pair() async {
    final found = await client.hello('127.0.0.1', port: tv.port);
    final pairing = await client.startPairing(found!, phoneName: 'iPhone de prueba');
    return client.finishPairing(pairing, host.code!);
  }

  test('device setup needs a one-use physical code; cannot replay', () async {
    final paired = await pair();
    final first = await client.startDeviceSetup(paired);
    expect(setupCode, hasLength(6));
    final wrong = setupCode == '000000'
        ? '111111' : '000000';
    final data = <String, Object?>{'version': 1, 'password': 'TESTPASS123'};
    await expectLater(client.finishDeviceSetup(paired, first, wrong, data),
        throwsA(isA<RemoteException>()));
    expect(applied, isEmpty);
    expect(setupCode, isNull);
    final second = await client.startDeviceSetup(paired);
    final correct = setupCode!;
    // Even the correct code cannot change settings without approval on the TV.
    await expectLater(client.finishDeviceSetup(paired, second, correct, data),
      throwsA(isA<RemoteException>().having((e) => e.status, 'status', 409)));
    expect(applied, isEmpty);
    approveSetup!();
    final grouped = '${correct.substring(0, 3)} ${correct.substring(3)}';
    expect(await client.finishDeviceSetup(paired, second, grouped, data), 42);
    expect(applied, [data]);
    expect(setupCode, isNull);
    await expectLater(client.finishDeviceSetup(paired, second, correct, data),
        throwsA(isA<RemoteException>()));
    expect(applied, hasLength(1));
    final third = await client.startDeviceSetup(paired);
    final cancelled = setupCode!;
    await client.cancelDeviceSetup(paired, third);
    expect(setupCode, isNull);
    await expectLater(client.finishDeviceSetup(paired, third, cancelled, data),
        throwsA(isA<RemoteException>()));
  });

  test('setup rejects legacy clients and changed committed keys', () async {
    final paired = await pair();
    Future<(int, Map<String, dynamic>)> post(String route, Map<String, Object?> data) async {
      final http = HttpClient();
      try {
        final bytes = utf8.encode(jsonEncode(data));
        final path = '$kRemotePrefix$route';
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final request = await http.post('127.0.0.1', tv.port, path);
        request.headers.contentType = ContentType.json;
        request.headers.set(RemoteHeaders.client, 'abcdefabcdefabcd');
        request.headers.set(RemoteHeaders.timestamp, '$timestamp');
        request.headers.set(RemoteHeaders.signature, signRequest(
          key: paired.key, method: 'POST', path: path,
          timestampMs: timestamp, body: bytes));
        request.add(bytes);
        final response = await request.close();
        final result = jsonDecode(await utf8.decoder.bind(response).join()) as Map<String, dynamic>;
        return (response.statusCode, result);
      } finally {
        http.close(force: true);
      }
    }

    expect((await post('/setup/start', {})).$1, 426);
    expect(setupCode, isNull);
    final first = await DeviceSetupExchange.create();
    final second = await DeviceSetupExchange.create();
    final (status, response) = await post('/setup/start', {
      'version': deviceSetupVersion,
      'commitment': DeviceSetupExchange.commitment(first.publicKey),
    });
    expect(status, 200);
    expect(setupCode, isNull);
    expect((await post('/setup/reveal', {
      'id': response['id'], 'publicKey': second.publicKey,
    })).$1, 403);
    expect(setupCode, isNull);
    expect(applied, isEmpty);
  });

  test('desktop setup-only receiver refuses playback and library endpoints', () async {
    await receiver.stop();
    receiver = MareaRemoteReceiver(
      host: host, deviceName: 'Marea Desktop', keys: keys, library: LocalLibraryStore(directory: root),
      hub: hub, port: 0, address: InternetAddress.loopbackIPv4, setupOnly: true,
      showSetupCode: (code, approve, cancel) {
        setupCode = code;
        approveSetup = approve;
      },
      applySetup: (data) async { applied.add(data); return 42; },
    );
    await receiver.start();
    tv = MareaTv(id: 'x', name: 'x', host: '127.0.0.1', port: receiver.boundPort!);
    final paired = await pair();
    final challenge = await client.startDeviceSetup(paired);
    final code = setupCode!;
    approveSetup!();
    expect(await client.finishDeviceSetup(paired, challenge, code, {'version': 1}), 42);
    final http = HttpClient();
    try {
      for (final route in ['/play', '/library/import', '/control', '/status']) {
        final request = await http.post('127.0.0.1', tv.port, '$kRemotePrefix$route');
        final response = await request.close();
        expect(response.statusCode, 404);
        await response.drain<void>();
      }
    } finally { http.close(force: true); }
    expect(host.opened, isNull);
  });

  test('hello identifies the TV', () async {
    final found = await client.hello('127.0.0.1', port: tv.port);
    expect(found!.name, 'Marea TV (LG)');
    expect(found.id, 'tv01tv01tv01tv01');
  });

  test('discovery over a host list finds only the TV', () async {
    final found = await client
        .discover(hosts: ['127.0.0.1'], port: tv.port)
        .toList();
    expect(found.map((t) => t.name), ['Marea TV (LG)']);
  });

  test('a wrong code is rejected and three failures cancel pairing', () async {
    final pairing = await client.startPairing(tv, phoneName: 'iPhone');
    expect(host.code, hasLength(6));
    final wrong = host.code == '000000' ? '111111' : '000000';
    for (var i = 0; i < 3; i++) {
      await expectLater(
        client.finishPairing(pairing, wrong),
        throwsA(isA<RemoteException>()),
      );
    }
    expect(host.code, isNull);
    expect(keys.clientsMap, isEmpty);
  });

  test('pairing with the on-screen code stores the key on both sides', () async {
    final paired = await pair();
    expect(host.code, isNull);
    expect(keys.clientsMap['abcdefabcdefabcd']!.key, paired.key);
    expect(keys.clientsMap['abcdefabcdefabcd']!.name, 'iPhone de prueba');
  });

  test('play imports the NZB and opens the player at the phone position', () async {
    final paired = await pair();
    await client.play(
      paired,
      RemotePlayRequest(
        nzbName: '../../evil/Faro.norte.2022.2160p.nzb',
        nzb: Uint8List.fromList(utf8.encode('<nzb><file subject="a"><segments>'
            '<segment bytes="1" number="1">a@b</segment></segments></file></nzb>')),
        manifest: '{"files":[{"original_name":"Faro norte (2022) 2160p.mkv","size":1}]}',
        position: const Duration(minutes: 42),
      ),
    );
    final opened = host.opened!;
    expect(opened, startsWith(root.path));
    expect(opened, endsWith('Faro.norte.2022.2160p.nzb'));
    expect(File(opened).existsSync(), isTrue);
    expect(File(opened.replaceFirst(RegExp(r'\.nzb$'), '.manifest.json')).existsSync(), isTrue);
    expect(hub.takePendingSeek(), const Duration(minutes: 42));
  });

  test('control and status reach the open player', () async {
    final paired = await pair();
    await expectLater(
      client.control(paired, RemoteAction.pause),
      throwsA(isA<RemoteException>().having((e) => e.status, 'status', 409)),
    );
    final player = _Player();
    hub.attach(player);
    await client.control(paired, RemoteAction.pause);
    await client.control(paired, RemoteAction.seek, position: const Duration(seconds: 90));
    expect(player.calls, ['pause', 'seek:90']);
    final status = await client.status(paired);
    expect(status.title, 'Faro norte');
    expect(status.position, const Duration(minutes: 42));
    expect(status.playing, isTrue);
  });

  test('unsigned, stale and replayed requests are refused', () async {
    final paired = await pair();
    hub.attach(_Player());
    final port = tv.port;

    Future<int> raw({required int ts, String? sig}) async {
      final http = HttpClient();
      try {
        final request = await http.get('127.0.0.1', port, '$kRemotePrefix/status');
        request.headers.set(RemoteHeaders.client, 'abcdefabcdefabcd');
        request.headers.set(RemoteHeaders.timestamp, '$ts');
        if (sig != null) request.headers.set(RemoteHeaders.signature, sig);
        final response = await request.close();
        await response.drain<void>();
        return response.statusCode;
      } finally {
        http.close(force: true);
      }
    }

    String sign(int ts) => signRequest(
        key: paired.key, method: 'GET', path: '$kRemotePrefix/status', timestampMs: ts, body: const []);

    final now = DateTime.now().millisecondsSinceEpoch;
    expect(await raw(ts: now), 401); // no signature
    final stale = now - const Duration(minutes: 10).inMilliseconds;
    expect(await raw(ts: stale, sig: sign(stale)), 401);
    final sig = sign(now);
    expect(await raw(ts: now, sig: sig), 200);
    expect(await raw(ts: now, sig: sig), 401); // replay
  });

  test('unpair forgets the phone on the TV', () async {
    final paired = await pair();
    await client.unpair(paired);
    expect(keys.clientsMap, isEmpty);
    expect(await client.store.paired(), isEmpty);
  });

  test('sanitizeNzbName keeps a plain file name', () {
    expect(sanitizeNzbName('../a/b\\c:d.nzb'), 'c_d.nzb');
    expect(sanitizeNzbName('.hidden'), '_hidden.nzb');
    expect(sanitizeNzbName(''), 'remote.nzb');
  });
}

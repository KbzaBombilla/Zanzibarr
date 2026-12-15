// "Copiar biblioteca a la tele": the phone library reaches a real loopback
// receiver in batches, duplicates are skipped and a second run sends nothing.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/remote/library_sync.dart';
import 'package:zanzibarr/remote/remote_client.dart';
import 'package:zanzibarr/remote/remote_playback_hub.dart';
import 'package:zanzibarr/remote/remote_protocol.dart';
import 'package:zanzibarr/remote/remote_receiver.dart';

class _Keys implements RemoteKeyStore {
  final map = <String, ({String name, String key})>{};
  @override
  Future<String> deviceId() async => 'tv02tv02tv02tv02';
  @override
  Future<Map<String, ({String name, String key})>> clients() async => Map.of(map);
  @override
  Future<void> saveClient(String id, String name, String key) async => map[id] = (name: name, key: key);
  @override
  Future<void> removeClient(String id) async => map.remove(id);
}

class _Tvs implements RemoteTvStore {
  final tvs = <PairedTv>[];
  @override
  Future<String> clientId() async => '0123456789abcdef';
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
  @override
  void showPairingCode(String code, String phoneName) => this.code = code;
  @override
  void hidePairingCode() => code = null;
  @override
  Future<void> openPlayer(String nzbPath, {String? entryKey}) async {}
}

String _nzb(String id) => '<nzb><file subject="$id"><segments>'
    '<segment bytes="10" number="1">$id@example</segment></segments></file></nzb>';

void main() {
  late Directory tvRoot, phone, ledgerDir;
  late _Host host;
  late MareaRemoteReceiver receiver;
  late MareaRemoteClient client;
  late PairedTv paired;

  setUp(() async {
    tvRoot = await Directory.systemTemp.createTemp('marea_sync_tv_');
    phone = await Directory.systemTemp.createTemp('marea_sync_phone_');
    ledgerDir = await Directory.systemTemp.createTemp('marea_sync_ledger_');
    host = _Host();
    receiver = MareaRemoteReceiver(
      host: host,
      deviceName: 'Marea TV (LG)',
      library: LocalLibraryStore(directory: tvRoot),
      keys: _Keys(),
      hub: RemotePlaybackHub(),
      port: 0,
      address: InternetAddress.loopbackIPv4,
    );
    await receiver.start();
    client = MareaRemoteClient(store: _Tvs());
    final tv = await client.hello('127.0.0.1', port: receiver.boundPort!);
    final pairing = await client.startPairing(tv!, phoneName: 'iPhone');
    paired = await client.finishPairing(pairing, host.code!);
  });

  tearDown(() async {
    await receiver.stop();
    for (final dir in [tvRoot, phone, ledgerDir]) {
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  });

  Future<List<String>> tvFiles() async {
    final dir = await LocalLibraryStore(directory: tvRoot).libraryDirectory();
    return [
      for (final entity in dir.listSync())
        if (entity is File && !entity.path.contains('read_cache'))
          entity.path.split(Platform.pathSeparator).last,
    ]..sort();
  }

  test('copies new titles in batches, skips duplicates and resumes', () async {
    final sub = await Directory('${phone.path}/sub').create();
    final paths = <String>[];
    for (var i = 0; i < 70; i++) {
      final file = File('${phone.path}/Title.$i.2020.nzb');
      await file.writeAsString(_nzb('t$i'));
      paths.add(file.path);
    }
    await File('${phone.path}/Title.0.2020.manifest.json')
        .writeAsString('{"files":[{"original_name":"Title 0 (2020).mkv","size":10}]}');
    // Same file name in another folder with different content: both kept.
    final twin = File('${sub.path}/Title.1.2020.nzb')..writeAsStringSync(_nzb('other'));
    paths.add(twin.path);
    // Exact duplicate of title 2 under another name: the TV keeps one copy.
    final copy = File('${sub.path}/Copy.of.2.nzb')..writeAsStringSync(_nzb('t2'));
    paths.add(copy.path);

    var changes = 0;
    void listener() => changes++;
    LocalLibraryStore.changes.addListener(listener);
    addTearDown(() => LocalLibraryStore.changes.removeListener(listener));

    final ledger = LibrarySyncLedger(directory: ledgerDir);
    final progress = <int>[];
    final report = await LibrarySync(client: client, tv: paired, ledger: ledger)
        .run(paths, onProgress: (r) => progress.add(r.sent));

    expect(report.total, 72);
    expect(report.pending, 72);
    expect(report.sent, 72);
    expect(report.added, 71);
    expect(report.known, 1);
    expect(report.failed, 0);
    expect(progress.last, 72);
    expect(progress.where((p) => p > 0).length, greaterThanOrEqualTo(2)); // 64 per batch
    expect(changes, greaterThan(0));

    final files = await tvFiles();
    expect(files.where((f) => f.endsWith('.nzb')), hasLength(71));
    expect(files, contains('Title.0.2020.manifest.json'));
    expect(files, contains('Title.1.2020 (2).nzb'));

    // Second run: nothing new is sent.
    final again = await LibrarySync(client: client, tv: paired, ledger: ledger).run(paths);
    expect(again.skipped, 72);
    expect(again.pending, 0);
    expect(again.sent, 0);

    // A new title is the only one sent next time.
    final extra = File('${phone.path}/New.2024.nzb')..writeAsStringSync(_nzb('new'));
    final third = await LibrarySync(client: client, tv: paired, ledger: ledger)
        .run([...paths, extra.path]);
    expect(third.pending, 1);
    expect(third.added, 1);

    // Resending everything adds nothing: the TV dedupes.
    final resend = await LibrarySync(client: client, tv: paired, ledger: ledger)
        .run([...paths, extra.path], resendAll: true);
    expect(resend.sent, 73);
    expect(resend.added, 0);
    expect(resend.known, 73);
  });

  test('cancel stops before sending and keeps nothing half-done', () async {
    final path = File('${phone.path}/A.nzb')..writeAsStringSync(_nzb('a'));
    final report = await LibrarySync(
      client: client,
      tv: paired,
      ledger: LibrarySyncLedger(directory: ledgerDir),
    ).run([path.path], cancelled: () => true);
    expect(report.cancelled, isTrue);
    expect(report.sent, 0);
    expect((await tvFiles()).where((f) => f.endsWith('.nzb')), isEmpty);
  });

  test('missing files are counted, not sent', () async {
    final report = await LibrarySync(
      client: client,
      tv: paired,
      ledger: LibrarySyncLedger(directory: ledgerDir),
    ).run(['${phone.path}/gone.nzb']);
    expect(report.failed, 1);
    expect(report.sent, 0);
  });

  test('unsigned or malformed batches are refused', () async {
    final stranger = PairedTv(
      id: paired.id, name: paired.name, host: paired.host, port: paired.port,
      key: 'ff' * 32,
    );
    await expectLater(
      client.importLibrary(stranger, [
        RemoteLibraryFile(nzbName: 'x.nzb', nzb: Uint8List.fromList(utf8.encode(_nzb('x')))),
      ]),
      throwsA(isA<RemoteException>().having((e) => e.status, 'status', 401)),
    );
    expect(() => parseLibraryBatch({'files': []}), throwsFormatException);
    expect(() => parseLibraryBatch({'files': 'nope'}), throwsFormatException);
    expect(
      parseLibraryBatch({
        'files': [
          {'nzbName': '../../etc/evil', 'nzb': 'PG56Yi8+'},
        ],
      }).single.nzbName,
      'evil.nzb',
    );
  });
}

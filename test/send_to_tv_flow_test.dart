// End to end on loopback: catalog → "Send to TV" → pairing code → the TV
// receiver imports the NZB and opens it → remote control screen.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/library/local_library.dart';
import 'package:zanzibarr/library/local_library_screen.dart';
import 'package:zanzibarr/metadata/metadata_service.dart';
import 'package:zanzibarr/remote/remote_client.dart';
import 'package:zanzibarr/remote/remote_playback_hub.dart';
import 'package:zanzibarr/remote/remote_protocol.dart';
import 'package:zanzibarr/remote/remote_receiver.dart';
import 'package:zanzibarr/remote/send_to_tv.dart';

import 'l10n_test_helper.dart';

class _MemoryKeys implements RemoteKeyStore {
  final map = <String, ({String name, String key})>{};
  @override
  Future<String> deviceId() async => 'tv01tv01tv01tv01';
  @override
  Future<Map<String, ({String name, String key})>> clients() async => Map.of(map);
  @override
  Future<void> saveClient(String id, String name, String key) async => map[id] = (name: name, key: key);
  @override
  Future<void> removeClient(String id) async => map.remove(id);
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

/// Discovery limited to the loopback receiver (no LAN scan in tests).
class _LoopbackClient extends MareaRemoteClient {
  _LoopbackClient(this.port, RemoteTvStore store) : super(store: store);
  final int port;
  @override
  Stream<MareaTv> discover({List<String>? hosts, int port = kRemotePort, int concurrency = 48,
      Duration perHost = const Duration(milliseconds: 700)}) =>
      super.discover(hosts: ['127.0.0.1'], port: this.port);
}

class _Host implements RemoteReceiverHost {
  String? code;
  String? opened;
  @override
  void showPairingCode(String code, String phoneName) => this.code = code;
  @override
  void hidePairingCode() => code = null;
  @override
  Future<void> openPlayer(String nzbPath, {String? entryKey}) async => opened = nzbPath;
}

class _Player implements RemotePlayerHandle {
  bool playing = true;
  @override
  RemoteStatus get status => RemoteStatus(
      active: true, title: 'Faro norte', position: const Duration(minutes: 3),
      duration: const Duration(minutes: 100), playing: playing);
  @override
  Future<void> play() async => playing = true;
  @override
  Future<void> pause() async => playing = false;
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> stop() async {}
}

Future<void> _deleteWithRetry(Directory dir) async {
  for (var attempt = 0; attempt < 20; attempt++) {
    try {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
      return;
    } on FileSystemException {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}

void main() {
  testWidgets('send a movie to the TV, pair and control it', (tester) async {
    // Widget tests stub HttpClient with 400s; this test talks to a real
    // loopback receiver on purpose.
    final previousOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = previousOverrides);
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final phoneRoot = Directory.systemTemp.createTempSync('marea_phone_');
    final tvRoot = Directory.systemTemp.createTempSync('marea_tv_');
    addTearDown(() => _deleteWithRetry(phoneRoot));
    addTearDown(() => _deleteWithRetry(tvRoot));
    final library = Directory('${phoneRoot.path}/nzb_library')..createSync();
    File('${library.path}/faro.nzb').writeAsStringSync('<nzb><file subject="x"><segments>'
        '<segment bytes="1" number="1">a@b</segment></segments></file></nzb>');
    File('${library.path}/faro.manifest.json').writeAsStringSync(
        '{"files":[{"original_name":"Faro norte (2022) 2160p.mkv","size":1}]}');

    final host = _Host();
    final hub = RemotePlaybackHub.instance;
    final player = _Player();
    hub.attach(player);
    addTearDown(() => hub.detach(player));
    final receiver = MareaRemoteReceiver(
      host: host,
      deviceName: 'Marea TV (LG)',
      library: LocalLibraryStore(directory: tvRoot),
      keys: _MemoryKeys(),
      port: 0,
      address: InternetAddress.loopbackIPv4,
    );
    await tester.runAsync(receiver.start);
    addTearDown(() => tester.runAsync(receiver.stop));

    final tvs = _MemoryTvs();
    SendToTv.enabled = true;
    SendToTv.clientFactory = () => _LoopbackClient(receiver.boundPort!, tvs);
    addTearDown(() {
      SendToTv.enabled = false;
      SendToTv.clientFactory = MareaRemoteClient.new;
    });

    final metadata = MetadataService(persistCache: false);
    addTearDown(metadata.dispose);

    Future<void> settle(bool Function() done) async {
      await tester.runAsync(() async {
        for (var i = 0; i < 100 && !done(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 30));
          await tester.pump();
        }
      });
      await tester.pump();
    }

    await tester.runAsync(() async {
      await tester.pumpWidget(l10nTestApp(LocalLibraryScreen(
        store: LocalLibraryStore(directory: phoneRoot),
        metadata: metadata,
        onPlay: (path) async {},
      )));
    });
    await settle(() => find.text('Faro norte').evaluate().isNotEmpty);
    await tester.tap(find.text('Faro norte'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(OutlinedButton, 'Send to TV'));
    await settle(() => find.text('Search again').evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    expect(find.text('Tap to pair'), findsOneWidget);

    await tester.tap(find.text('Marea TV (LG)'));
    await settle(() => host.code != null && find.text('Pair').evaluate().isNotEmpty);
    await tester.enterText(find.byType(TextField).last, host.code!);
    await tester.tap(find.widgetWithText(FilledButton, 'Pair'));
    await settle(() => host.opened != null && find.text('Stop on the TV').evaluate().isNotEmpty);

    expect(host.opened, startsWith(tvRoot.path));
    expect(tvs.tvs.single.name, 'Marea TV (LG)');
    await settle(() => find.text('Playing on the TV').evaluate().isNotEmpty);
    expect(find.text('Playing on the TV'), findsOneWidget);

    await tester.tap(find.byTooltip('Pause'));
    await settle(() => find.text('Paused').evaluate().isNotEmpty);
    expect(player.playing, isFalse);

    // Leave the remote screen so its polling timer stops.
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
  });
}

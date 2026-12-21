import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'remote_protocol.dart';
import 'desktop_setup.dart';
import 'device_setup_crypto.dart';

/// A Marea TV answering on the local network.
class MareaTv {
  const MareaTv({required this.id, required this.name, required this.host,
      this.port = kRemotePort, this.desktopSetup = false});

  final String id;
  final String name;
  final String host;
  final int port;

  /// A Windows/macOS computer waiting for «Configurar con el móvil».
  final bool desktopSetup;
}

/// A started desktop setup: the computer now shows [challenge.code].
class DesktopSetupSession {
  const DesktopSetupSession(this.computer, this.challenge);
  final MareaTv computer;
  final DeviceSetupChallenge challenge;
}

/// A TV this phone has paired with (the key stays in secure storage).
class PairedTv extends MareaTv {
  const PairedTv({
    required super.id,
    required super.name,
    required super.host,
    super.port,
    required this.key,
  });

  final String key;

  PairedTv withHost(String host, int port) =>
      PairedTv(id: id, name: name, host: host, port: port, key: key);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'host': host, 'port': port, 'key': key};

  static PairedTv? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], name = json['name'], host = json['host'], key = json['key'];
    if (id is! String || name is! String || host is! String || key is! String) return null;
    return PairedTv(
      id: id,
      name: name,
      host: host,
      port: (json['port'] as num?)?.toInt() ?? kRemotePort,
      key: key,
    );
  }
}

class RemoteException implements Exception {
  const RemoteException(this.status, this.message);
  final int status;
  final String message;

  @override
  String toString() => 'RemoteException($status, $message)';
}

/// Phone-side storage: this phone's id and the TVs it is paired with.
abstract class RemoteTvStore {
  Future<String> clientId();
  Future<List<PairedTv>> paired();
  Future<void> save(PairedTv tv);
  Future<void> remove(String id);
}

class SecureRemoteTvStore implements RemoteTvStore {
  SecureRemoteTvStore({FlutterSecureStorage? storage, this.prefix = 'marea_remote_phone'})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final String prefix;

  @override
  Future<String> clientId() async {
    final existing = await _storage.read(key: '${prefix}_id');
    if (existing != null && existing.length == 16) return existing;
    final id = randomHex(8);
    await _storage.write(key: '${prefix}_id', value: id);
    return id;
  }

  @override
  Future<List<PairedTv>> paired() async {
    try {
      final raw = await _storage.read(key: '${prefix}_tvs');
      if (raw == null) return [];
      return (jsonDecode(raw) as List).map(PairedTv.fromJson).whereType<PairedTv>().toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _write(List<PairedTv> tvs) => _storage.write(
        key: '${prefix}_tvs',
        value: jsonEncode([for (final tv in tvs) tv.toJson()]),
      );

  @override
  Future<void> save(PairedTv tv) async {
    final all = await paired()..removeWhere((t) => t.id == tv.id);
    await _write([...all, tv]);
  }

  @override
  Future<void> remove(String id) async {
    final all = await paired()..removeWhere((t) => t.id == id);
    await _write(all);
  }
}

/// An open pairing: the TV is showing a code; finish it with that code.
class RemotePairing {
  const RemotePairing({
    required this.tv,
    required this.pairingId,
    required this.tvNonce,
    required this.phoneNonce,
  });

  final MareaTv tv;
  final String pairingId;
  final String tvNonce;
  final String phoneNonce;
}

/// Phone-side client: discovery, pairing, sending and remote control.
class MareaRemoteClient {
  MareaRemoteClient({RemoteTvStore? store, DateTime Function()? clock})
      : store = store ?? SecureRemoteTvStore(),
        _clock = clock ?? DateTime.now;

  final RemoteTvStore store;
  final DateTime Function() _clock;

  Future<(int, Object?)> _send(
    String host,
    int port,
    String method,
    String route, {
    Object? body,
    PairedTv? auth,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final path = '$kRemotePrefix$route';
    final bytes = body == null ? <int>[] : utf8.encode(jsonEncode(body));
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.openUrl(method, Uri(scheme: 'http', host: host, port: port, path: path)).timeout(timeout);
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      if (auth != null) {
        final ts = _clock().millisecondsSinceEpoch;
        request.headers.set(RemoteHeaders.client, await store.clientId());
        request.headers.set(RemoteHeaders.timestamp, '$ts');
        request.headers.set(
          RemoteHeaders.signature,
          signRequest(key: auth.key, method: method, path: path, timestampMs: ts, body: bytes),
        );
      }
      request.contentLength = bytes.length;
      request.add(bytes);
      final response = await request.close().timeout(timeout);
      final text = await response.transform(utf8.decoder).join().timeout(timeout);
      Object? json;
      try {
        json = text.isEmpty ? null : jsonDecode(text);
      } catch (_) {}
      return (response.statusCode, json);
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, Object?>> _ok(Future<(int, Object?)> call) async {
    final (status, json) = await call;
    final map = json is Map<String, Object?> ? json : const <String, Object?>{};
    if (status != 200) {
      throw RemoteException(status, map['error'] is String ? map['error'] as String : 'error');
    }
    return map;
  }

  /// Asks one address whether a Marea TV is listening there.
  Future<MareaTv?> hello(String host, {int port = kRemotePort, Duration timeout = const Duration(milliseconds: 800)}) async {
    try {
      final (status, json) = await _send(host, port, 'GET', '/hello', timeout: timeout);
      if (status != 200 || json is! Map || json['app'] != 'marea') return null;
      final id = json['id'], name = json['name'];
      if (id is! String || name is! String) return null;
      return MareaTv(id: id, name: name, host: host, port: port,
          desktopSetup: json['desktopSetup'] == desktopSetupVersion);
    } catch (_) {
      return null;
    }
  }

  /// Opens a setup session on a waiting computer; it then shows a code.
  Future<DesktopSetupSession> startDesktopSetup(MareaTv computer,
      {required String phoneName}) async {
    final exchange = await DeviceSetupExchange.create();
    final clientId = await store.clientId();
    final response = await _ok(_send(computer.host, computer.port, 'POST',
        '/desktop-setup/start', body: {
      'version': desktopSetupVersion,
      'commitment': DeviceSetupExchange.commitment(exchange.publicKey),
      'clientId': clientId,
      'phoneName': phoneName,
    }));
    final id = response['id'], publicKey = response['publicKey'];
    if (response['version'] != desktopSetupVersion ||
        id is! String || !RegExp(r'^[a-f0-9]{32}$').hasMatch(id) ||
        response['deviceId'] != computer.id || publicKey is! String ||
        !DeviceSetupExchange.validPublicKey(publicKey)) {
      throw const RemoteException(502, 'invalid setup challenge');
    }
    try {
      final challenge = await exchange.establish(id: id, clientId: clientId,
          tvId: computer.id, peerKey: publicKey, isPhone: true);
      await _ok(_send(computer.host, computer.port, 'POST',
          '/desktop-setup/reveal', body: {'id': id, 'publicKey': exchange.publicKey}));
      return DesktopSetupSession(computer, challenge);
    } catch (_) {
      try {
        await _ok(_send(computer.host, computer.port, 'POST',
            '/desktop-setup/cancel', body: {'id': id}));
      } catch (_) {}
      rethrow;
    }
  }

  /// Sends the settings once the code typed by the user matches. Returns the
  /// Cloud file count and the computer's account link code (if it sent one).
  Future<({int count, String? accountCode})> finishDesktopSetup(
      DesktopSetupSession session, String code, Map<String, Object?> settings) async {
    final challenge = session.challenge;
    if (!challenge.matchesCode(code)) {
      try { await cancelDesktopSetup(session); } catch (_) {}
      throw const RemoteException(403, 'invalid setup code');
    }
    final response = await _ok(_send(session.computer.host, session.computer.port,
        'POST', '/desktop-setup/finish', body: await challenge.seal(settings),
        timeout: const Duration(minutes: 2)));
    final count = response['count'], proof = response['receipt'], reply = response['reply'];
    if (count is! int || count < 0 || proof is! String ||
        !safeEquals(proof, challenge.receipt(count)) || reply is! Map<String, Object?>) {
      throw const RemoteException(502, 'invalid setup receipt');
    }
    final opened = await challenge.openReply(reply);
    final account = opened['accountCode'];
    return (
      count: count,
      accountCode: account is String && RegExp(r'^\d{6}$').hasMatch(account) ? account : null,
    );
  }

  Future<void> cancelDesktopSetup(DesktopSetupSession session) async {
    await _ok(_send(session.computer.host, session.computer.port, 'POST',
        '/desktop-setup/cancel', body: {'id': session.challenge.id}));
  }

  /// Private IPv4 /24 networks of this device (home Wi-Fi), own address excluded.
  static Future<List<String>> candidateHosts() async {
    final hosts = <String>[];
    try {
      final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          final parts = address.address.split('.').map(int.tryParse).toList();
          if (parts.length != 4 || parts.contains(null)) continue;
          final a = parts[0]!, b = parts[1]!;
          final private = a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
          if (!private) continue;
          final prefix = '${parts[0]}.${parts[1]}.${parts[2]}';
          for (var i = 1; i < 255; i++) {
            final host = '$prefix.$i';
            if (host != address.address && !hosts.contains(host)) hosts.add(host);
          }
        }
      }
    } catch (_) {}
    return hosts;
  }

  /// Scans the local network (no multicast entitlement needed on iOS).
  Stream<MareaTv> discover({
    List<String>? hosts,
    int port = kRemotePort,
    int concurrency = 48,
    Duration perHost = const Duration(milliseconds: 700),
  }) async* {
    final queue = List<String>.of(hosts ?? await candidateHosts());
    final found = StreamController<MareaTv>();
    var active = 0;
    void pump() {
      while (active < concurrency && queue.isNotEmpty) {
        final host = queue.removeAt(0);
        active++;
        hello(host, port: port, timeout: perHost).then((tv) {
          if (tv != null && !found.isClosed) found.add(tv);
        }).whenComplete(() {
          active--;
          if (queue.isEmpty && active == 0) {
            unawaited(found.close());
          } else {
            pump();
          }
        });
      }
      if (queue.isEmpty && active == 0 && !found.isClosed) unawaited(found.close());
    }

    pump();
    yield* found.stream;
  }

  Future<RemotePairing> startPairing(MareaTv tv, {required String phoneName}) async {
    final phoneNonce = randomHex(16);
    final json = await _ok(_send(tv.host, tv.port, 'POST', '/pair/start', body: {
      'phoneNonce': phoneNonce,
      'phoneName': phoneName,
      'clientId': await store.clientId(),
    }));
    final pairingId = json['pairingId'], tvNonce = json['tvNonce'];
    if (pairingId is! String || tvNonce is! String) {
      throw const RemoteException(502, 'bad pairing reply');
    }
    return RemotePairing(tv: tv, pairingId: pairingId, tvNonce: tvNonce, phoneNonce: phoneNonce);
  }

  /// Completes pairing with the code shown on the TV and remembers the TV.
  Future<PairedTv> finishPairing(RemotePairing pairing, String code) async {
    final key = derivePairingKey(code.trim(), pairing.tvNonce, pairing.phoneNonce);
    final json = await _ok(_send(pairing.tv.host, pairing.tv.port, 'POST', '/pair/finish', body: {
      'pairingId': pairing.pairingId,
      'proof': pairingProof(key, 'phone'),
    }));
    final tvProof = json['tvProof'];
    if (tvProof is! String || !safeEquals(tvProof, pairingProof(key, 'tv'))) {
      throw const RemoteException(502, 'tv proof');
    }
    final tv = PairedTv(id: pairing.tv.id, name: pairing.tv.name, host: pairing.tv.host, port: pairing.tv.port, key: key);
    await store.save(tv);
    return tv;
  }

  Future<DeviceSetupChallenge> startDeviceSetup(PairedTv tv) async {
    final exchange = await DeviceSetupExchange.create();
    final response = await _ok(_send(tv.host, tv.port, 'POST', '/setup/start', auth: tv,
      body: {'version': deviceSetupVersion,
        'commitment': DeviceSetupExchange.commitment(exchange.publicKey)}));
    final id = response['id'];
    if (response['version'] != deviceSetupVersion) {
      // An older TV can already have opened its long-code dialog.
      if (id is String && RegExp(r'^[a-f0-9]{32}$').hasMatch(id)) {
        try {
          await _ok(_send(tv.host, tv.port, 'POST', '/setup/cancel',
            auth: tv, body: {'id': id}));
        } catch (_) {}
      }
      throw const RemoteException(426, 'setup version mismatch');
    }
    final publicKey = response['publicKey'];
    if (id is! String || !RegExp(r'^[a-f0-9]{32}$').hasMatch(id) ||
        response['tvId'] != tv.id || publicKey is! String ||
        !DeviceSetupExchange.validPublicKey(publicKey)) {
      throw const RemoteException(502, 'invalid setup challenge');
    }
    try {
      final challenge = await exchange.establish(id: id,
        clientId: await store.clientId(), tvId: tv.id,
        peerKey: publicKey, isPhone: true);
      await _ok(_send(tv.host, tv.port, 'POST', '/setup/reveal', auth: tv,
        body: {'id': id, 'publicKey': exchange.publicKey}));
      return challenge;
    } catch (_) {
      try {
        await _ok(_send(tv.host, tv.port, 'POST', '/setup/cancel',
          auth: tv, body: {'id': id}));
      } catch (_) {}
      rethrow;
    }
  }

  Future<int> finishDeviceSetup(PairedTv tv, DeviceSetupChallenge challenge,
      String code, Map<String, Object?> settings) async {
    // No credentials are sent until the user verifies the TV's physical code.
    if (!challenge.matchesCode(code)) {
      try { await cancelDeviceSetup(tv, challenge); } catch (_) {}
      throw const RemoteException(403, 'invalid setup code');
    }
    final encrypted = await challenge.seal(settings);
    final response = await _ok(_send(tv.host, tv.port, 'POST', '/setup/finish',
      auth: tv, body: encrypted, timeout: const Duration(minutes: 2)));
    final count = response['count'];
    final proof = response['receipt'];
    if (count is! int || count < 0 || proof is! String ||
        !safeEquals(proof, challenge.receipt(count))) {
      throw const RemoteException(502, 'invalid setup receipt');
    }
    return count;
  }

  Future<void> cancelDeviceSetup(PairedTv tv, DeviceSetupChallenge challenge) async {
    await _ok(_send(tv.host, tv.port, 'POST', '/setup/cancel',
      auth: tv, body: {'id': challenge.id}));
  }

  Future<void> play(PairedTv tv, RemotePlayRequest request) => _ok(_send(
        tv.host, tv.port, 'POST', '/play',
        body: request.toJson(), auth: tv, timeout: const Duration(seconds: 30),
      ));

  /// Copies a batch of library titles; the TV skips the ones it already has.
  Future<RemoteLibraryReply> importLibrary(PairedTv tv, List<RemoteLibraryFile> files) async =>
      RemoteLibraryReply.fromJson(await _ok(_send(
        tv.host, tv.port, 'POST', '/library/import',
        body: {'files': [for (final file in files) file.toJson()]},
        auth: tv, timeout: const Duration(minutes: 2),
      )));

  Future<void> control(PairedTv tv, RemoteAction action, {Duration? position}) => _ok(_send(
        tv.host, tv.port, 'POST', '/control',
        body: {'action': action.name, if (position != null) 'positionMs': position.inMilliseconds},
        auth: tv,
      ));

  Future<RemoteStatus> status(PairedTv tv) async =>
      RemoteStatus.fromJson(await _ok(_send(tv.host, tv.port, 'GET', '/status', auth: tv, timeout: const Duration(seconds: 4))));

  Future<void> unpair(PairedTv tv) async {
    try {
      await _ok(_send(tv.host, tv.port, 'POST', '/unpair', auth: tv));
    } finally {
      await store.remove(tv.id);
    }
  }
}

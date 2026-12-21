import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../library/local_library.dart';
import 'remote_playback_hub.dart';
import 'remote_protocol.dart';
import 'device_setup_crypto.dart';
import 'device_setup_settings.dart';

/// UI side of the TV receiver, implemented by the TV app shell.
abstract class RemoteReceiverHost {
  /// Shows the pairing code on the TV screen until [hidePairingCode].
  void showPairingCode(String code, String phoneName);
  void hidePairingCode();

  /// Opens the player for a library file, replacing any open player.
  Future<void> openPlayer(String nzbPath, {String? entryKey});
}

/// Paired phones and the TV's own id. Keys live in secure storage.
abstract class RemoteKeyStore {
  Future<String> deviceId();
  Future<Map<String, ({String name, String key})>> clients();
  Future<void> saveClient(String id, String name, String key);
  Future<void> removeClient(String id);
}

class SecureRemoteKeyStore implements RemoteKeyStore {
  SecureRemoteKeyStore({FlutterSecureStorage? storage, this.prefix = 'marea_remote_tv'})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final String prefix;

  @override
  Future<String> deviceId() async {
    final existing = await _storage.read(key: '${prefix}_id');
    if (existing != null && existing.isNotEmpty) return existing;
    final id = randomHex(8);
    await _storage.write(key: '${prefix}_id', value: id);
    return id;
  }

  @override
  Future<Map<String, ({String name, String key})>> clients() async {
    try {
      final raw = await _storage.read(key: '${prefix}_clients');
      if (raw == null) return {};
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final entry in json.entries)
          if (entry.value is Map)
            entry.key: (
              name: (entry.value as Map)['name'] as String? ?? '',
              key: (entry.value as Map)['key'] as String? ?? '',
            ),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _write(Map<String, ({String name, String key})> clients) =>
      _storage.write(
        key: '${prefix}_clients',
        value: jsonEncode({
          for (final e in clients.entries) e.key: {'name': e.value.name, 'key': e.value.key},
        }),
      );

  @override
  Future<void> saveClient(String id, String name, String key) async {
    final all = await clients();
    all[id] = (name: name, key: key);
    await _write(all);
  }

  @override
  Future<void> removeClient(String id) async {
    final all = await clients();
    if (all.remove(id) != null) await _write(all);
  }
}

class _Pairing {
  _Pairing({
    required this.id,
    required this.code,
    required this.tvNonce,
    required this.phoneNonce,
    required this.phoneName,
    required this.clientId,
    required this.expires,
  });

  final String id;
  final String code;
  final String tvNonce;
  final String phoneNonce;
  final String phoneName;
  final String clientId;
  final DateTime expires;
  int attempts = 0;
}

class _DeviceSetup {
  _DeviceSetup(this.id, this.clientId, this.tvId, this.commitment,
      this.exchange, this.expires);
  final String id;
  final String clientId;
  final String tvId;
  final String commitment;
  final DeviceSetupExchange exchange;
  final DateTime expires;
  DeviceSetupChallenge? challenge;
  bool revealing = false;
  bool approved = false;
}

class _HttpError implements Exception {
  const _HttpError(this.status, this.message);
  final int status;
  final String message;
}

/// LAN receiver that runs inside the Marea TV app.
class MareaRemoteReceiver {
  MareaRemoteReceiver({
    required this.host,
    required this.deviceName,
    LocalLibraryStore? library,
    RemoteKeyStore? keys,
    RemotePlaybackHub? hub,
    this.port = kRemotePort,
    InternetAddress? address,
    DateTime Function()? clock,
    this.showSetupCode,
    this.hideSetupCode,
    this.applySetup,
    this.setupOnly = false,
  })  : _library = library ?? LocalLibraryStore.shared,
        _keys = keys ?? SecureRemoteKeyStore(),
        _hub = hub ?? RemotePlaybackHub.instance,
        _address = address ?? InternetAddress.anyIPv4,
        _clock = clock ?? DateTime.now;

  final RemoteReceiverHost host;
  final String deviceName;
  /// Desktop imports expose pairing and setup only, never playback or NZB transfer.
  final bool setupOnly;
  final int port;
  final LocalLibraryStore _library;
  final RemoteKeyStore _keys;
  final RemotePlaybackHub _hub;
  final InternetAddress _address;
  final DateTime Function() _clock;
  final void Function(String code, void Function() approve, void Function() cancel)? showSetupCode;
  final void Function()? hideSetupCode;
  final Future<int> Function(Map<String, Object?> data)? applySetup;
  _DeviceSetup? _setup;
  Timer? _setupTimer;
  bool _setupBusy = false;

  HttpServer? _server;
  _Pairing? _pairing;
  DateTime? _lastPairingStart;
  final _recentSignatures = <String>{}; // insertion-ordered (LinkedHashSet)

  // Library imports run one at a time: /play and "copy library" may overlap.
  Future<void> _importQueue = Future<void>.value();

  Future<T> _serialImport<T>(Future<T> Function() task) {
    final result = _importQueue.then((_) => task());
    _importQueue = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Port actually bound (differs from [port] when 0 was requested in tests).
  int? get boundPort => _server?.port;

  Future<void> start() async {
    if (_server != null) return;
    final server = await HttpServer.bind(_address, port);
    _server = server;
    server.listen((request) => unawaited(_handle(request)));
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    _cancelPairing();
    _cancelSetup();
    await server?.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      final path = request.uri.path;
      if (!path.startsWith(kRemotePrefix)) throw const _HttpError(404, 'not found');
      final route = path.substring(kRemotePrefix.length);
      final method = request.method.toUpperCase();
      if (setupOnly && !const {'/hello', '/pair/start', '/pair/finish',
        '/setup/start', '/setup/reveal', '/setup/finish', '/setup/cancel'}.contains(route)) {
        throw const _HttpError(404, 'not found');
      }
      Object? result;
      if (method == 'GET' && route == '/hello') {
        result = {
          'app': 'marea',
          'protocol': kRemoteProtocolVersion,
          'deviceSetup': applySetup != null && showSetupCode != null,
          'deviceSetupVersion': deviceSetupVersion,
          'name': deviceName,
          'id': await _keys.deviceId(),
        };
      } else if (method == 'POST' && route == '/pair/start') {
        result = await _pairStart(_json(await _readBody(request, 4096)));
      } else if (method == 'POST' && route == '/pair/finish') {
        result = await _pairFinish(_json(await _readBody(request, 4096)));
      } else {
        final large = route == '/play' || route == '/library/import';
        final limit = large ? kRemoteMaxNzbBytes * 4 ~/ 3 + 2 * 1024 * 1024 : route == '/setup/finish' ? 36 * 1024 : 16 * 1024;
        final body = await _readBody(request, limit);
        final client = await _authenticate(request, path, body);
        if (method == 'POST' && route == '/setup/start') {
          result = await _setupStart(client, _json(body));
        } else if (method == 'POST' && route == '/setup/reveal') {
          result = await _setupReveal(client, _json(body));
        } else if (method == 'POST' && route == '/setup/finish') {
          result = await _setupFinish(client, _json(body));
        } else if (method == 'POST' && route == '/setup/cancel') {
          final session = _setup;
          if (session != null && session.clientId == client &&
              session.id == _json(body)['id']) _cancelSetup();
          result = {'ok': true};
        } else if (method == 'POST' && route == '/play') {
          result = await _play(_json(body));
        } else if (method == 'POST' && route == '/library/import') {
          result = await _importLibrary(_json(body));
        } else if (method == 'POST' && route == '/control') {
          result = await _control(_json(body));
        } else if (method == 'GET' && route == '/status') {
          result = _hub.status.toJson();
        } else if (method == 'POST' && route == '/unpair') {
          if (_setup?.clientId == client) _cancelSetup();
          await _keys.removeClient(client);
          result = {'ok': true};
        } else {
          throw const _HttpError(404, 'not found');
        }
      }
      response.statusCode = 200;
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode(result));
    } on _HttpError catch (error) {
      response.statusCode = error.status;
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode({'error': error.message}));
    } catch (_) {
      // Never leak internal details (paths, stack traces) to the network.
      response.statusCode = 400;
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode({'error': 'bad request'}));
    } finally {
      try {
        await response.close();
      } catch (_) {}
    }
  }

  Future<List<int>> _readBody(HttpRequest request, int limit) async {
    if (request.contentLength > limit) throw const _HttpError(413, 'too large');
    final bytes = <int>[];
    await for (final chunk in request) {
      bytes.addAll(chunk);
      if (bytes.length > limit) throw const _HttpError(413, 'too large');
    }
    return bytes;
  }

  Map<String, Object?> _json(List<int> body) {
    if (body.isEmpty) return const {};
    final value = jsonDecode(utf8.decode(body));
    if (value is! Map<String, Object?>) throw const FormatException('json');
    return value;
  }

  static String _cleanName(Object? value) {
    final text = value is String ? value : '';
    final clean = text.replaceAll(RegExp(r'[\x00-\x1f]'), '').trim();
    if (clean.isEmpty) return 'iPhone';
    return clean.length > 60 ? clean.substring(0, 60) : clean;
  }

  static bool _isHex(Object? value, int length) =>
      value is String && value.length == length && RegExp(r'^[0-9a-f]+$').hasMatch(value);

  Future<Object> _pairStart(Map<String, Object?> body) async {
    final now = _clock();
    final last = _lastPairingStart;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      throw const _HttpError(429, 'slow down');
    }
    if (!_isHex(body['phoneNonce'], 32) || !_isHex(body['clientId'], 16)) {
      throw const _HttpError(400, 'bad pairing request');
    }
    _lastPairingStart = now;
    final pairing = _Pairing(
      id: randomHex(8),
      code: randomPairingCode(),
      tvNonce: randomHex(16),
      phoneNonce: body['phoneNonce'] as String,
      phoneName: _cleanName(body['phoneName']),
      clientId: body['clientId'] as String,
      expires: now.add(const Duration(minutes: 2)),
    );
    _pairing = pairing;
    host.showPairingCode(pairing.code, pairing.phoneName);
    return {
      'pairingId': pairing.id,
      'tvNonce': pairing.tvNonce,
      'id': await _keys.deviceId(),
      'name': deviceName,
    };
  }

  Future<Object> _pairFinish(Map<String, Object?> body) async {
    final pairing = _pairing;
    if (pairing == null || body['pairingId'] != pairing.id) {
      throw const _HttpError(409, 'no pairing');
    }
    if (_clock().isAfter(pairing.expires)) {
      _cancelPairing();
      throw const _HttpError(410, 'expired');
    }
    final proof = body['proof'];
    final key = derivePairingKey(pairing.code, pairing.tvNonce, pairing.phoneNonce);
    if (proof is! String || !safeEquals(proof, pairingProof(key, 'phone'))) {
      pairing.attempts++;
      if (pairing.attempts >= 3) _cancelPairing();
      throw const _HttpError(403, 'wrong code');
    }
    await _keys.saveClient(pairing.clientId, pairing.phoneName, key);
    _cancelPairing();
    return {'tvProof': pairingProof(key, 'tv')};
  }

  void _cancelPairing() {
    if (_pairing == null) return;
    _pairing = null;
    host.hidePairingCode();
  }

  Future<String> _authenticate(HttpRequest request, String path, List<int> body) async {
    final client = request.headers.value(RemoteHeaders.client);
    final ts = int.tryParse(request.headers.value(RemoteHeaders.timestamp) ?? '');
    final signature = request.headers.value(RemoteHeaders.signature);
    if (client == null || ts == null || signature == null) {
      throw const _HttpError(401, 'unauthorized');
    }
    final key = (await _keys.clients())[client]?.key;
    if (key == null || key.isEmpty) throw const _HttpError(401, 'unauthorized');
    final skew = (_clock().millisecondsSinceEpoch - ts).abs();
    if (skew > kRemoteClockSkew.inMilliseconds) throw const _HttpError(401, 'clock');
    final expected = signRequest(
      key: key,
      method: request.method,
      path: path,
      timestampMs: ts,
      body: body,
    );
    if (!safeEquals(signature, expected)) throw const _HttpError(401, 'unauthorized');
    if (!_recentSignatures.add(signature)) throw const _HttpError(401, 'replay');
    while (_recentSignatures.length > 512) {
      _recentSignatures.remove(_recentSignatures.first);
    }
    return client;
  }

  void _cancelSetup() {
    _setupTimer?.cancel();
    _setupTimer = null;
    if (_setup == null) return;
    _setup = null;
    hideSetupCode?.call();
  }

  Future<Object> _setupStart(String client, Map<String, Object?> body) async {
    if (applySetup == null || showSetupCode == null) {
      throw const _HttpError(404, 'device setup unavailable');
    }
    if (body['version'] != deviceSetupVersion) {
      throw const _HttpError(426, 'setup version mismatch');
    }
    if (!_isHex(body['commitment'], 64)) {
      throw const _HttpError(400, 'invalid setup commitment');
    }
    if (_setupBusy || (_setup != null && _clock().isBefore(_setup!.expires))) {
      throw const _HttpError(409, 'setup already in progress');
    }
    _cancelSetup();
    _setupBusy = true;
    try {
      final tvId = await _keys.deviceId();
      final exchange = await DeviceSetupExchange.create();
      final session = _DeviceSetup(randomHex(16), client, tvId,
        body['commitment'] as String, exchange,
        _clock().add(const Duration(minutes: 3)));
      _setup = session;
      _setupTimer = Timer(const Duration(minutes: 3), _cancelSetup);
      return {'id': session.id, 'tvId': tvId, 'version': deviceSetupVersion,
        'publicKey': exchange.publicKey};
    } finally {
      _setupBusy = false;
    }
  }

  Future<Object> _setupReveal(String client, Map<String, Object?> body) async {
    final session = _setup;
    if (session == null || session.clientId != client ||
        body['id'] != session.id || _clock().isAfter(session.expires)) {
      throw const _HttpError(403, 'setup expired or unauthorized');
    }
    if (session.revealing || session.challenge != null) {
      throw const _HttpError(409, 'setup already in progress');
    }
    session.revealing = true;
    final publicKey = body['publicKey'];
    try {
      if (publicKey is! String || !DeviceSetupExchange.validPublicKey(publicKey) ||
          !safeEquals(session.commitment, DeviceSetupExchange.commitment(publicKey))) {
        throw const FormatException('invalid commitment');
      }
      final challenge = await session.exchange.establish(id: session.id,
        clientId: client, tvId: session.tvId, peerKey: publicKey, isPhone: false);
      if (!identical(_setup, session) || _clock().isAfter(session.expires)) {
        throw const FormatException('expired session');
      }
      session.challenge = challenge;
      showSetupCode!(challenge.code, () {
        if (identical(_setup, session)) session.approved = true;
      }, () {
        if (identical(_setup, session)) _cancelSetup();
      });
      return {'ok': true};
    } catch (_) {
      if (identical(_setup, session)) _cancelSetup();
      throw const _HttpError(403, 'invalid setup exchange');
    }
  }

  Future<Object> _setupFinish(String client, Map<String, Object?> body) async {
    final session = _setup;
    if (session == null || session.clientId != client ||
        body['id'] != session.id || _clock().isAfter(session.expires)) {
      throw const _HttpError(403, 'setup expired or unauthorized');
    }
    final challenge = session.challenge;
    if (challenge == null || !session.approved) {
      throw const _HttpError(409, 'setup approval required');
    }
    // Consume before decrypting: one attempt, no replay even on failure.
    _setupBusy = true;
    _cancelSetup();
    try {
      Map<String, Object?> data;
      try {
        data = await challenge.open(body);
      } catch (_) {
        throw const _HttpError(403, 'invalid setup exchange');
      }
      final int count;
      try {
        count = await applySetup!(data);
      } on DeviceSetupFailure catch (error) {
        throw _HttpError(422, error.code);
      } catch (_) {
        throw const _HttpError(422, 'settings could not be applied');
      }
      return {'count': count, 'receipt': challenge.receipt(count)};
    } finally {
      _setupBusy = false;
    }
  }

  Future<Object> _play(Map<String, Object?> body) async {
    final play = RemotePlayRequest.fromJson(body);
    final staging = await Directory.systemTemp.createTemp('marea_remote_');
    try {
      final stem = play.nzbName.substring(0, play.nzbName.length - 4);
      final nzb = File('${staging.path}${Platform.pathSeparator}${play.nzbName}');
      await nzb.writeAsBytes(play.nzb, flush: true);
      final files = [XFile(nzb.path)];
      if (play.manifest != null) {
        final manifest = File('${staging.path}${Platform.pathSeparator}$stem.manifest.json');
        await manifest.writeAsString(play.manifest!, flush: true);
        files.add(XFile(manifest.path));
      }
      final imported = <String, File>{};
      await _serialImport(() => _library.importFiles(files, imported: imported));
      LocalLibraryStore.changes.value++;
      final target = imported[stem.toLowerCase()];
      if (target == null) throw const _HttpError(422, 'not imported');
      _hub.pendingSeek = play.position;
      await host.openPlayer(target.path, entryKey: play.entryKey);
      return {'ok': true};
    } finally {
      try {
        await staging.delete(recursive: true);
      } catch (_) {}
    }
  }

  /// Saves a batch of the phone's library. The library drops copies it already
  /// has (same segments and manifest) or that were removed on the TV.
  Future<Object> _importLibrary(Map<String, Object?> body) async {
    final batch = parseLibraryBatch(body);
    final staging = await Directory.systemTemp.createTemp('marea_sync_');
    try {
      var added = 0, known = 0, round = 0;
      var pending = batch;
      // importFiles pairs a manifest with its NZB by file name, so titles
      // sharing a name (from different phone folders) go in separate rounds.
      while (pending.isNotEmpty) {
        final names = <String>{};
        final now = <RemoteLibraryFile>[], later = <RemoteLibraryFile>[];
        for (final file in pending) {
          (names.add(file.nzbName.toLowerCase()) ? now : later).add(file);
        }
        final dir = await Directory(
          '${staging.path}${Platform.pathSeparator}${round++}',
        ).create();
        final files = <XFile>[];
        for (final file in now) {
          final nzb = File('${dir.path}${Platform.pathSeparator}${file.nzbName}');
          await nzb.writeAsBytes(file.nzb, flush: true);
          files.add(XFile(nzb.path));
          if (file.manifest != null) {
            final stem = file.nzbName.substring(0, file.nzbName.length - 4);
            final manifest = File('${dir.path}${Platform.pathSeparator}$stem.manifest.json');
            await manifest.writeAsString(file.manifest!, flush: true);
            files.add(XFile(manifest.path));
          }
        }
        final (newOnes, skipped) = await _serialImport(() async {
          final count = await _library.importFiles(files);
          return (count, _library.lastSkippedDuplicates);
        });
        added += newOnes;
        known += skipped;
        pending = later;
      }
      if (added > 0) LocalLibraryStore.changes.value++;
      return RemoteLibraryReply(added: added, known: known).toJson();
    } finally {
      try {
        await staging.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<Object> _control(Map<String, Object?> body) async {
    final action = RemoteAction.values.where((a) => a.name == body['action']).firstOrNull;
    if (action == null) throw const _HttpError(400, 'action');
    final ms = (body['positionMs'] as num?)?.toInt();
    final ok = await _hub.control(
      action,
      position: ms == null ? null : Duration(milliseconds: ms < 0 ? 0 : ms),
    );
    if (!ok) throw const _HttpError(409, 'nothing playing');
    return {'ok': true};
  }
}

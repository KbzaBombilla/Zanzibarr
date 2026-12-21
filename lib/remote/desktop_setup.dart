import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'device_setup_crypto.dart';
import 'device_setup_settings.dart';
import 'remote_protocol.dart';

/// «Configurar con el móvil» for Windows/macOS/Linux: one six-digit code.
///
/// The computer listens on the LAN only while its welcome screen asks for it.
/// The phone commits to an ephemeral X25519 key, the computer answers with
/// its own, and both derive the same six-digit code from the shared secret
/// (the TV device-setup exchange, without the separate pairing step). The
/// computer shows the code; the phone sends nothing until the user types it.
/// A man in the middle would show a different code, so a wrong code aborts.
///
/// After the phone's encrypted settings are applied, the computer answers
/// with its Marea account link code, encrypted for the phone only, and the
/// phone authorises it with its own session. No email or password is typed
/// on the computer and no secret crosses the network in clear.
const desktopSetupVersion = 1;

class DesktopSetupReceiver {
  DesktopSetupReceiver({
    required this.deviceName,
    required this.onCode,
    required this.applySetup,
    required this.accountCode,
    this.port = kRemotePort,
    InternetAddress? address,
    DateTime Function()? clock,
  })  : _address = address ?? InternetAddress.anyIPv4,
        _clock = clock ?? DateTime.now;

  final String deviceName;

  /// Shows the six-digit code (null hides it: cancelled or expired).
  final void Function(String? code, String phoneName) onCode;

  /// Applies the decrypted settings; returns the Cloud file count.
  final Future<int> Function(Map<String, Object?> data) applySetup;

  /// A fresh Marea account link code for this computer, or null when the
  /// account step is not needed (already signed in).
  final Future<String?> Function() accountCode;

  final int port;
  final InternetAddress _address;
  final DateTime Function() _clock;
  final String _id = randomHex(16);

  HttpServer? _server;
  _Session? _session;
  DateTime? _lastStart;
  bool _finishing = false;
  Timer? _expiry;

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
    _cancel();
    await server?.close(force: true);
  }

  void _cancel() {
    _expiry?.cancel();
    _expiry = null;
    final had = _session != null;
    _session = null;
    if (had) onCode(null, '');
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      final path = request.uri.path;
      if (!path.startsWith(kRemotePrefix)) throw const _Http(404, 'not found');
      final route = path.substring(kRemotePrefix.length);
      final method = request.method.toUpperCase();
      Object result;
      if (method == 'GET' && route == '/hello') {
        result = {
          'app': 'marea',
          'protocol': kRemoteProtocolVersion,
          'kind': 'desktop',
          'desktopSetup': desktopSetupVersion,
          'name': deviceName,
          'id': _id,
        };
      } else if (method == 'POST' && route == '/desktop-setup/start') {
        result = await _start(_json(await _read(request, 4096)));
      } else if (method == 'POST' && route == '/desktop-setup/reveal') {
        result = await _reveal(_json(await _read(request, 4096)));
      } else if (method == 'POST' && route == '/desktop-setup/finish') {
        result = await _finish(_json(await _read(request, 36 * 1024)));
      } else if (method == 'POST' && route == '/desktop-setup/cancel') {
        final body = _json(await _read(request, 4096));
        if (_session != null && body['id'] == _session!.id) _cancel();
        result = {'ok': true};
      } else {
        throw const _Http(404, 'not found');
      }
      response.statusCode = 200;
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode(result));
    } on _Http catch (error) {
      response.statusCode = error.status;
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode({'error': error.message}));
    } catch (_) {
      // Never leak internal details to the network.
      response.statusCode = 400;
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode({'error': 'bad request'}));
    } finally {
      try {
        await response.close();
      } catch (_) {}
    }
  }

  Future<List<int>> _read(HttpRequest request, int limit) async {
    if (request.contentLength > limit) throw const _Http(413, 'too large');
    final bytes = <int>[];
    await for (final chunk in request) {
      bytes.addAll(chunk);
      if (bytes.length > limit) throw const _Http(413, 'too large');
    }
    return bytes;
  }

  Map<String, Object?> _json(List<int> body) {
    if (body.isEmpty) return const {};
    final value = jsonDecode(utf8.decode(body));
    if (value is! Map<String, Object?>) throw const FormatException('json');
    return value;
  }

  static bool _hex(Object? value, int length) =>
      value is String && value.length == length && RegExp(r'^[0-9a-f]+$').hasMatch(value);

  static String _name(Object? value) {
    final text = value is String ? value : '';
    final clean = text.replaceAll(RegExp(r'[\x00-\x1f]'), '').trim();
    if (clean.isEmpty) return 'iPhone';
    return clean.length > 60 ? clean.substring(0, 60) : clean;
  }

  bool _live(_Session? s) => s != null && _clock().isBefore(s.expires);

  Future<Object> _start(Map<String, Object?> body) async {
    final now = _clock();
    final last = _lastStart;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      throw const _Http(429, 'slow down');
    }
    if (body['version'] != desktopSetupVersion) {
      throw const _Http(426, 'setup version mismatch');
    }
    if (!_hex(body['commitment'], 64) || !_hex(body['clientId'], 16)) {
      throw const _Http(400, 'bad setup request');
    }
    if (_finishing || _live(_session)) throw const _Http(409, 'setup already in progress');
    _lastStart = now;
    _cancel();
    final exchange = await DeviceSetupExchange.create();
    final session = _Session(
      id: randomHex(16),
      clientId: body['clientId'] as String,
      phoneName: _name(body['phoneName']),
      commitment: body['commitment'] as String,
      exchange: exchange,
      expires: now.add(const Duration(minutes: 3)),
    );
    _session = session;
    _expiry = Timer(const Duration(minutes: 3), () {
      if (identical(_session, session)) _cancel();
    });
    return {
      'id': session.id,
      'deviceId': _id,
      'version': desktopSetupVersion,
      'publicKey': exchange.publicKey,
    };
  }

  Future<Object> _reveal(Map<String, Object?> body) async {
    final session = _session;
    if (!_live(session) || body['id'] != session!.id) {
      throw const _Http(403, 'setup expired');
    }
    if (session.challenge != null || session.revealing) {
      throw const _Http(409, 'setup already in progress');
    }
    session.revealing = true;
    final publicKey = body['publicKey'];
    try {
      if (publicKey is! String || !DeviceSetupExchange.validPublicKey(publicKey) ||
          !safeEquals(session.commitment, DeviceSetupExchange.commitment(publicKey))) {
        throw const FormatException('invalid commitment');
      }
      final challenge = await session.exchange.establish(
        id: session.id,
        clientId: session.clientId,
        tvId: _id,
        peerKey: publicKey,
        isPhone: false,
      );
      if (!identical(_session, session)) throw const FormatException('expired');
      session.challenge = challenge;
      onCode(challenge.code, session.phoneName);
      return {'ok': true};
    } catch (_) {
      if (identical(_session, session)) _cancel();
      throw const _Http(403, 'invalid setup exchange');
    }
  }

  Future<Object> _finish(Map<String, Object?> body) async {
    final session = _session;
    if (!_live(session) || body['id'] != session!.id) {
      throw const _Http(403, 'setup expired');
    }
    final challenge = session.challenge;
    if (challenge == null) throw const _Http(409, 'setup not revealed');
    // Consume before decrypting: one attempt, no replay even on failure.
    _finishing = true;
    _cancel();
    try {
      Map<String, Object?> data;
      try {
        data = await challenge.open(body);
      } catch (_) {
        throw const _Http(403, 'invalid setup exchange');
      }
      final int count;
      try {
        count = await applySetup(data);
      } on DeviceSetupFailure catch (error) {
        throw _Http(422, error.code);
      } catch (_) {
        throw const _Http(422, 'settings could not be applied');
      }
      String? code;
      try {
        code = await accountCode();
      } catch (_) {
        code = null; // Settings are saved; the account can still be linked by hand.
      }
      final reply = await challenge.sealReply({'accountCode': ?code});
      return {'count': count, 'receipt': challenge.receipt(count), 'reply': reply};
    } finally {
      _finishing = false;
    }
  }
}

class _Session {
  _Session({
    required this.id,
    required this.clientId,
    required this.phoneName,
    required this.commitment,
    required this.exchange,
    required this.expires,
  });
  final String id, clientId, phoneName, commitment;
  final DeviceSetupExchange exchange;
  final DateTime expires;
  DeviceSetupChallenge? challenge;
  bool revealing = false;
}

class _Http implements Exception {
  const _Http(this.status, this.message);
  final int status;
  final String message;
}

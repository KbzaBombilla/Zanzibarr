// "Enviar a Marea TV": the phone hands a title to a Marea TV app on the same
// local network; the TV streams from Usenet itself (original quality, its own
// credentials) and the phone becomes a remote control.
//
// Security model (home LAN):
// - Pairing: the TV shows a 6-digit code on screen. Both sides derive a
//   32-byte key from the code and two random nonces; the code and the key are
//   never sent over the network. A sniffer that records the pairing exchange
//   could brute-force the 10^6 codes offline, so pairing should be done on a
//   trusted network (documented trade-off; no extra dependencies).
// - Every later request carries an HMAC-SHA256 of method, path, timestamp and
//   body hash. The TV rejects stale timestamps (±120 s) and replays.
// - Device setup v2 uses committed ephemeral X25519 keys, a six-digit
//   physical verification code, explicit TV approval and AES-GCM. The code
//   and legacy pairing key are not encryption keys for credentials.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

const int kRemotePort = 47820;
const String kRemotePrefix = '/marea/v1';
const int kRemoteProtocolVersion = 1;

/// Largest NZB accepted by the receiver (season packs can be several MB).
const int kRemoteMaxNzbBytes = 32 * 1024 * 1024;

const Duration kRemoteClockSkew = Duration(seconds: 120);

final Random _random = Random.secure();

String randomHex(int bytes) {
  final buffer = StringBuffer();
  for (var i = 0; i < bytes; i++) {
    buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

/// Six digits, zero-padded, uniformly random.
String randomPairingCode() =>
    _random.nextInt(1000000).toString().padLeft(6, '0');

/// Shared key from the on-screen code and both nonces (hex string).
String derivePairingKey(String code, String tvNonce, String phoneNonce) {
  final hmac = Hmac(sha256, utf8.encode('marea-pair:$code'));
  return hmac.convert(utf8.encode('$tvNonce|$phoneNonce')).toString();
}

/// Proof that one side knows the derived key, bound to a role label.
String pairingProof(String key, String label) =>
    Hmac(sha256, utf8.encode(key)).convert(utf8.encode(label)).toString();

String bodyHash(List<int> body) => sha256.convert(body).toString();

String signRequest({
  required String key,
  required String method,
  required String path,
  required int timestampMs,
  required List<int> body,
}) {
  final data = '${method.toUpperCase()}\n$path\n$timestampMs\n${bodyHash(body)}';
  return Hmac(sha256, utf8.encode(key)).convert(utf8.encode(data)).toString();
}

/// Constant-time comparison of two hex strings.
bool safeEquals(String a, String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}

/// Headers used by signed requests.
abstract final class RemoteHeaders {
  static const client = 'x-marea-client';
  static const timestamp = 'x-marea-ts';
  static const signature = 'x-marea-sig';
}

/// What the TV is doing, as reported to the remote control.
class RemoteStatus {
  const RemoteStatus({
    required this.active,
    this.title = '',
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.playing = false,
    this.buffering = false,
  });

  static const idle = RemoteStatus(active: false);

  final bool active;
  final String title;
  final Duration position;
  final Duration duration;
  final bool playing;
  final bool buffering;

  Map<String, Object?> toJson() => {
        'active': active,
        'title': title,
        'positionMs': position.inMilliseconds,
        'durationMs': duration.inMilliseconds,
        'playing': playing,
        'buffering': buffering,
      };

  factory RemoteStatus.fromJson(Map<String, Object?> json) => RemoteStatus(
        active: json['active'] == true,
        title: json['title'] is String ? json['title'] as String : '',
        position: Duration(milliseconds: (json['positionMs'] as num?)?.toInt() ?? 0),
        duration: Duration(milliseconds: (json['durationMs'] as num?)?.toInt() ?? 0),
        playing: json['playing'] == true,
        buffering: json['buffering'] == true,
      );
}

/// Remote-control actions understood by the TV.
enum RemoteAction { play, pause, seek, stop }

/// A title handed to the TV.
class RemotePlayRequest {
  const RemotePlayRequest({
    required this.nzbName,
    required this.nzb,
    this.manifest,
    this.entryKey,
    this.position = Duration.zero,
  });

  final String nzbName;
  final Uint8List nzb;
  final String? manifest;
  final String? entryKey;
  final Duration position;

  Map<String, Object?> toJson() => {
        'nzbName': nzbName,
        'nzb': base64Encode(nzb),
        if (manifest != null) 'manifest': manifest,
        if (entryKey != null) 'entryKey': entryKey,
        'positionMs': position.inMilliseconds,
      };

  /// Validates untrusted input; throws [FormatException] when malformed.
  factory RemotePlayRequest.fromJson(Map<String, Object?> json) {
    final name = json['nzbName'];
    final data = json['nzb'];
    if (name is! String || data is! String) {
      throw const FormatException('missing nzb');
    }
    final safeName = sanitizeNzbName(name);
    final bytes = base64Decode(data);
    if (bytes.isEmpty || bytes.length > kRemoteMaxNzbBytes) {
      throw const FormatException('nzb size');
    }
    final manifest = json['manifest'];
    final entryKey = json['entryKey'];
    final position = (json['positionMs'] as num?)?.toInt() ?? 0;
    return RemotePlayRequest(
      nzbName: safeName,
      nzb: bytes,
      manifest: manifest is String && manifest.length <= 1024 * 1024 ? manifest : null,
      entryKey: entryKey is String && entryKey.length <= 4096 ? entryKey : null,
      position: Duration(milliseconds: position < 0 ? 0 : position),
    );
  }
}

/// File name only, no separators or control characters, always `.nzb`.
String sanitizeNzbName(String name) {
  var base = name.split(RegExp(r'[\\/]')).last.trim();
  base = base.replaceAll(RegExp(r'[\x00-\x1f<>:"|?*]'), '_');
  if (base.startsWith('.')) base = '_${base.substring(1)}';
  if (!base.toLowerCase().endsWith('.nzb')) base = '$base.nzb';
  if (base.length <= 4) base = 'remote.nzb';
  if (base.length > 180) base = '${base.substring(0, 176)}.nzb';
  return base;
}

/// Raw NZB bytes per "copy library" request; one larger title goes alone.
const int kRemoteLibraryBatchBytes = 8 * 1024 * 1024;

/// Titles per "copy library" request.
const int kRemoteLibraryBatchItems = 64;

/// One library title (NZB plus optional manifest) copied to the TV.
class RemoteLibraryFile {
  const RemoteLibraryFile({required this.nzbName, required this.nzb, this.manifest});

  final String nzbName;
  final Uint8List nzb;
  final String? manifest;

  Map<String, Object?> toJson() => {
        'nzbName': nzbName,
        'nzb': base64Encode(nzb),
        if (manifest != null) 'manifest': manifest,
      };

  /// Validates untrusted input; throws [FormatException] when malformed.
  factory RemoteLibraryFile.fromJson(Object? json) {
    if (json is! Map) throw const FormatException('file');
    final name = json['nzbName'];
    final data = json['nzb'];
    if (name is! String || data is! String) throw const FormatException('missing nzb');
    final bytes = base64Decode(data);
    if (bytes.isEmpty || bytes.length > kRemoteMaxNzbBytes) {
      throw const FormatException('nzb size');
    }
    final manifest = json['manifest'];
    return RemoteLibraryFile(
      nzbName: sanitizeNzbName(name),
      nzb: bytes,
      manifest: manifest is String && manifest.length <= 1024 * 1024 ? manifest : null,
    );
  }
}

/// Parses a "copy library" request body; throws [FormatException].
List<RemoteLibraryFile> parseLibraryBatch(Map<String, Object?> json) {
  final files = json['files'];
  if (files is! List || files.isEmpty || files.length > kRemoteLibraryBatchItems) {
    throw const FormatException('files');
  }
  final parsed = files.map(RemoteLibraryFile.fromJson).toList();
  final total = parsed.fold<int>(0, (sum, f) => sum + f.nzb.length);
  if (parsed.length > 1 && total > kRemoteLibraryBatchBytes) {
    throw const FormatException('batch size');
  }
  return parsed;
}

/// What the TV did with one "copy library" request.
class RemoteLibraryReply {
  const RemoteLibraryReply({required this.added, required this.known});

  /// New titles saved on the TV.
  final int added;

  /// Titles the TV already had (or that were removed there on purpose).
  final int known;

  Map<String, Object?> toJson() => {'added': added, 'known': known};

  factory RemoteLibraryReply.fromJson(Map<String, Object?> json) => RemoteLibraryReply(
        added: (json['added'] as num?)?.toInt() ?? 0,
        known: (json['known'] as num?)?.toInt() ?? 0,
      );
}

import 'dart:convert';
import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart' as crypt;

const deviceSetupVersion = 2;

/// The phone commits to its ephemeral public key before seeing the TV key.
/// Neither side transmits its private key or the six-digit verification code.
class DeviceSetupExchange {
  DeviceSetupExchange._(this._keyPair, this.publicKey);
  final crypt.KeyPair _keyPair;
  final String publicKey;

  static Future<DeviceSetupExchange> create() async {
    final pair = await crypt.X25519().newKeyPair();
    final public = await pair.extractPublicKey();
    return DeviceSetupExchange._(pair, base64Encode(public.bytes));
  }

  static String commitment(String publicKey) =>
      hash.sha256.convert(utf8.encode('marea-setup-v2-phone:$publicKey')).toString();

  static bool validPublicKey(Object? key) {
    if (key is! String || key.length != 44) return false;
    try {
      final bytes = base64Decode(key);
      return bytes.length == 32 && base64Encode(bytes) == key &&
          bytes.any((byte) => byte != 0);
    } catch (_) {
      return false;
    }
  }

  Future<DeviceSetupChallenge> establish({
    required String id,
    required String clientId,
    required String tvId,
    required String peerKey,
    required bool isPhone,
  }) async {
    if (!validPublicKey(peerKey)) throw const FormatException('Invalid setup key');
    final secret = await crypt.X25519().sharedSecretKey(
      keyPair: _keyPair,
      remotePublicKey: crypt.SimplePublicKey(base64Decode(peerKey), type: crypt.KeyPairType.x25519),
    );
    final bytes = await secret.extractBytes();
    if (bytes.length != 32 || bytes.every((byte) => byte == 0)) {
      throw const FormatException('Invalid shared secret');
    }
    final phone = isPhone ? publicKey : peerKey;
    final tv = isPhone ? peerKey : publicKey;
    return DeviceSetupChallenge._(id, clientId, tvId, phone, tv, bytes);
  }
}

/// The PIN is a short authentication string derived from the ephemeral
/// X25519 secret, not the encryption key. Separate labels bind every derived
/// value to the complete session transcript.
class DeviceSetupChallenge {
  DeviceSetupChallenge._(this.id, this.clientId, this.tvId, this._phoneKey,
      this._tvKey, this._secret);
  final String id;
  final String clientId;
  final String tvId;
  final String _phoneKey;
  final String _tvKey;
  final List<int> _secret;

  String get binding => 'marea-device-setup-v2:$id:$clientId:$tvId:$_phoneKey:$_tvKey';

  static String normalizeCode(String input) =>
      input.replaceAll(RegExp(r'[\s-]'), '');

  List<int> _key(String purpose) => hash.Hmac(hash.sha256, _secret)
      .convert(utf8.encode('$binding:$purpose')).bytes;

  String get code {
    final bytes = _key('physical-code');
    final number = bytes.take(4).fold<int>(0, (n, b) => n * 256 + b);
    return (number % 1000000).toString().padLeft(6, '0');
  }

  bool matchesCode(String input) {
    final normalized = normalizeCode(input);
    if (normalized.length != 6) return false;
    var difference = 0;
    final expected = code;
    for (var i = 0; i < 6; i++) {
      difference |= normalized.codeUnitAt(i) ^ expected.codeUnitAt(i);
    }
    return difference == 0;
  }

  Future<Map<String, Object?>> seal(Map<String, Object?> data) =>
      _seal(data, 'encryption', binding);

  Future<Map<String, Object?>> open(Map<String, Object?> envelope) =>
      _open(envelope, 'encryption', binding);

  /// Receiver → phone direction (desktop setup reply). Its own key and AAD,
  /// so a phone envelope can never be reflected back as a reply.
  Future<Map<String, Object?>> sealReply(Map<String, Object?> data) =>
      _seal(data, 'reply-encryption', '$binding:reply');

  Future<Map<String, Object?>> openReply(Map<String, Object?> envelope) =>
      _open(envelope, 'reply-encryption', '$binding:reply');

  Future<Map<String, Object?>> _seal(
      Map<String, Object?> data, String purpose, String aad) async {
    final algorithm = crypt.AesGcm.with256bits();
    final box = await algorithm.encrypt(
      utf8.encode(jsonEncode(data)),
      secretKey: crypt.SecretKey(_key(purpose)),
      aad: utf8.encode(aad),
    );
    return {
      'id': id,
      'nonce': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
  }

  Future<Map<String, Object?>> _open(
      Map<String, Object?> envelope, String purpose, String aad) async {
    if (envelope['id'] != id) throw const FormatException('Invalid setup session');
    final nonce = base64Decode(envelope['nonce'] as String);
    final cipher = base64Decode(envelope['ciphertext'] as String);
    final mac = base64Decode(envelope['mac'] as String);
    if (nonce.length != 12 || mac.length != 16 || cipher.length > 24000) {
      throw const FormatException('Invalid encrypted setup');
    }
    final plain = await crypt.AesGcm.with256bits().decrypt(
      crypt.SecretBox(cipher, nonce: nonce, mac: crypt.Mac(mac)),
      secretKey: crypt.SecretKey(_key(purpose)),
      aad: utf8.encode(aad),
    );
    final value = jsonDecode(utf8.decode(plain));
    if (value is! Map<String, Object?>) throw const FormatException('Invalid setup');
    return value;
  }

  String receipt(int count) =>
      hash.Hmac(hash.sha256, _key('receipt'))
          .convert(utf8.encode('applied:$binding:$count')).toString();
}

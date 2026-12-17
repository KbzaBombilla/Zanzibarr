import 'dart:convert';
import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart' as crypt;

/// A separate, high-entropy physical authorization, never the legacy six
/// digit remote-control PIN. AES-GCM authenticates and encrypts the payload.
class DeviceSetupChallenge {
  const DeviceSetupChallenge(this.id, this.clientId, this.tvId);
  final String id;
  final String clientId;
  final String tvId;

  String get binding => 'marea-device-setup-v1:$id:$clientId:$tvId';

  static String normalizeCode(String input) =>
      input.replaceAll(RegExp(r'[\s-]'), '').toLowerCase();

  List<int> _key(String code, String purpose) {
    final normalized = normalizeCode(code);
    if (!RegExp(r'^[a-f0-9]{24}$').hasMatch(normalized)) {
      throw const FormatException('Invalid setup code');
    }
    return hash.Hmac(hash.sha256, utf8.encode(normalized))
        .convert(utf8.encode('$binding:$purpose')).bytes;
  }

  Future<Map<String, Object?>> seal(String code, Map<String, Object?> data) async {
    final algorithm = crypt.AesGcm.with256bits();
    final box = await algorithm.encrypt(
      utf8.encode(jsonEncode(data)),
      secretKey: crypt.SecretKey(_key(code, 'encryption')),
      aad: utf8.encode(binding),
    );
    return {
      'id': id,
      'nonce': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
  }

  Future<Map<String, Object?>> open(String code, Map<String, Object?> envelope) async {
    if (envelope['id'] != id) throw const FormatException('Invalid setup session');
    final nonce = base64Decode(envelope['nonce'] as String);
    final cipher = base64Decode(envelope['ciphertext'] as String);
    final mac = base64Decode(envelope['mac'] as String);
    if (nonce.length != 12 || mac.length != 16 || cipher.length > 24000) {
      throw const FormatException('Invalid encrypted setup');
    }
    final plain = await crypt.AesGcm.with256bits().decrypt(
      crypt.SecretBox(cipher, nonce: nonce, mac: crypt.Mac(mac)),
      secretKey: crypt.SecretKey(_key(code, 'encryption')),
      aad: utf8.encode(binding),
    );
    final value = jsonDecode(utf8.decode(plain));
    if (value is! Map<String, Object?>) throw const FormatException('Invalid setup');
    return value;
  }

  String receipt(String code, int count) =>
      hash.Hmac(hash.sha256, _key(code, 'receipt'))
          .convert(utf8.encode('applied:$binding:$count')).toString();
}

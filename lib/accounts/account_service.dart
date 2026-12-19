import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../library/cloud_library.dart';

class AccountSession {
  AccountSession(this.endpoint, this.token, this.sessionId);
  final Uri endpoint;
  final String token;
  final String sessionId;
}

class AccountRequestException implements Exception {
  const AccountRequestException(this.status);
  final int status;
  @override
  String toString() => 'Accounts request failed ($status)';
}

/// The accounts Worker uses its own origin and session token, never the R2
/// catalog token. All credentials stay in OS secure storage.
class AccountService {
  AccountService({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'marea.accounts.session.v1';
  static final _tokenPattern = RegExp(r'^[a-f0-9]{64}$');
  static final _idPattern = RegExp(r'^[0-9a-f-]{36}$');

  static Uri _endpoint(String input) {
    final uri = Uri.parse(input.trim());
    if (uri.scheme != 'https' || uri.host.isEmpty ||
        uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const FormatException('Invalid accounts HTTPS URL');
    }
    return Uri.parse(uri.origin);
  }

  Future<AccountSession?> session() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) return null;
    final value = jsonDecode(raw);
    if (value is! Map || value['endpoint'] is! String ||
        value['token'] is! String || value['sessionId'] is! String ||
        !_tokenPattern.hasMatch(value['token'] as String) ||
        !_idPattern.hasMatch(value['sessionId'] as String)) return null;
    return AccountSession(_endpoint(value['endpoint'] as String),
        value['token'] as String, value['sessionId'] as String);
  }

  Future<Map<String, dynamic>> _request(Uri endpoint, String path,
      {String method = 'GET', String? token, Map<String, Object?>? data}) async {
    final client = await CloudLibrary.createTrustedHttpClient();
    client.connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.openUrl(method, endpoint.resolve(path))
          .timeout(const Duration(seconds: 15));
      request.followRedirects = false;
      if (token != null) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      if (data != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(data));
      }
      final response = await request.close().timeout(const Duration(seconds: 15));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AccountRequestException(response.statusCode);
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 15))) {
        if (bytes.length + chunk.length > 1024 * 1024) {
          throw const FormatException('Accounts response too large');
        }
        bytes.add(chunk);
      }
      final result = jsonDecode(utf8.decode(bytes.takeBytes()));
      if (result is! Map<String, dynamic>) {
        throw const FormatException('Invalid accounts response');
      }
      return result;
    } finally {
      client.close(force: true);
    }
  }

  Future<AccountSession> activate(String endpoint, String code, String device) async {
    final origin = _endpoint(endpoint);
    final raw = code.trim().toLowerCase();
    if (!_tokenPattern.hasMatch(raw) || device.trim().isEmpty ||
        device.trim().length > 64) throw const FormatException('Invalid invitation');
    final response = await _request(origin, '/v1/activate', method: 'POST',
        data: {'code': raw, 'device': device.trim()});
    final token = response['token'];
    final id = response['sessionId'];
    if (token is! String || !_tokenPattern.hasMatch(token) ||
        id is! String || !_idPattern.hasMatch(id)) {
      throw const FormatException('Invalid session');
    }
    final session = AccountSession(origin, token, id);
    await me(session);
    await _storage.write(key: _key, value: jsonEncode({
      'endpoint': session.endpoint.origin, 'token': session.token,
      'sessionId': session.sessionId,
    }));
    return session;
  }

  Future<Map<String, dynamic>> me(AccountSession session) =>
      _request(session.endpoint, '/v1/me', token: session.token);

  Future<Map<String, dynamic>> devices(AccountSession session) =>
      _request(session.endpoint, '/v1/devices', token: session.token);

  Future<void> createProfile(AccountSession session, String name) async {
    if (name.trim().isEmpty || name.trim().length > 64) {
      throw const FormatException('Invalid profile');
    }
    await _request(session.endpoint, '/v1/profiles',
        method: 'POST', token: session.token, data: {'name': name.trim()});
  }

  Future<void> revoke(AccountSession session, String id) async {
    if (!_idPattern.hasMatch(id)) throw const FormatException('Invalid device');
    try {
      await _request(session.endpoint, '/v1/devices/$id',
          method: 'DELETE', token: session.token);
    } on AccountRequestException catch (error) {
      // A revoked/expired current session can safely be forgotten locally.
      if (id != session.sessionId || error.status != 401) rethrow;
    }
    if (id == session.sessionId) await _storage.delete(key: _key);
  }
}

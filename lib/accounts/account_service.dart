import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/foundation.dart';

import '../library/cloud_library.dart';

class AccountSession {
  AccountSession(this.endpoint, this.token, this.sessionId);
  final Uri endpoint;
  final String token;
  final String sessionId;
}

class AccountProfile {
  const AccountProfile(this.session, this.id);
  final AccountSession session;
  final String id;
}

class AccountRequestException implements Exception {
  const AccountRequestException(this.status, [this.reason]);
  final int status;
  final String? reason;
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
  static const _profileKey = 'marea.accounts.profile.v1';
  static const _originKey = 'marea.accounts.origin.v1';
  static const _configuredEndpoint = String.fromEnvironment('MAREA_ACCOUNTS_URL');
  static const builtInEndpoint = _configuredEndpoint == ''
      ? 'https://marea-accounts.kilada.workers.dev' : _configuredEndpoint;
  static final changes = ValueNotifier<int>(0);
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
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AccountRequestException(response.statusCode, result['error'] as String?);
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
    return _accept(origin, response);
  }

  Future<String> configuredEndpoint() async {
    if (builtInEndpoint.isNotEmpty) return _endpoint(builtInEndpoint).origin;
    return (await session())?.endpoint.origin ?? await _storage.read(key: _originKey) ?? '';
  }

  Future<AccountSession> _accept(Uri origin, Map<String, dynamic> response) async {
    final token = response['token'];
    final id = response['sessionId'];
    if (token is! String || !_tokenPattern.hasMatch(token) ||
        id is! String || !_idPattern.hasMatch(id)) {
      throw const FormatException('Invalid session');
    }
    final session = AccountSession(origin, token, id);
    final info = await me(session);
    final profiles = info['profiles'];
    final first = profiles is List && profiles.isNotEmpty ? profiles.first : null;
    await _storage.delete(key: _profileKey);
    await _storage.write(key: _key, value: jsonEncode({
      'endpoint': session.endpoint.origin, 'token': session.token,
      'sessionId': session.sessionId,
    }));
    await _storage.write(key: _originKey, value: origin.origin);
    if (first is Map && first['id'] is String && _idPattern.hasMatch(first['id'] as String)) {
      await _storage.write(key: _profileKey, value: first['id'] as String);
    }
    changes.value++;
    return session;
  }

  Future<void> register(String endpoint, String email, String password, String profile) async {
    final origin = _endpoint(endpoint);
    await _request(origin, '/v1/register', method: 'POST',
      data: {'email':email.trim(), 'password':password, 'profileName':profile.trim()});
    await _storage.write(key: _originKey, value: origin.origin);
  }

  Future<AccountSession> login(String endpoint, String email, String password, String device) async {
    final origin = _endpoint(endpoint);
    return _accept(origin, await _request(origin, '/v1/login', method: 'POST',
      data: {'email':email.trim(), 'password':password, 'device':device}));
  }

  Future<void> setPassword(AccountSession session, String password) async {
    await _request(session.endpoint, '/v1/password', method: 'POST', token: session.token,
      data: {'password':password});
  }

  Future<Map<String,dynamic>> startPair(String endpoint, String device) =>
      _request(_endpoint(endpoint), '/v1/pair/start', method:'POST', data:{'device':device});

  Future<AccountSession?> pollPair(String endpoint, String deviceToken) async {
    final origin = _endpoint(endpoint);
    final result = await _request(origin, '/v1/pair/poll', method:'POST', data:{'deviceToken':deviceToken});
    if (result['pending']==true) return null;
    return _accept(origin,result);
  }

  Future<void> approvePair(AccountSession session, String code) async {
    await _request(session.endpoint, '/v1/pair/approve', method:'POST',token:session.token,
      data:{'code':code.trim()});
  }

  Future<AccountProfile?> activeProfile() async {
    final current=await session();
    if(current==null) return null;
    final id=await _storage.read(key:_profileKey);
    if(id==null || !_idPattern.hasMatch(id)) return null;
    return AccountProfile(current,id);
  }

  Future<void> selectProfile(AccountSession current,String id) async {
    final info=await me(current);
    final profiles=info['profiles'];
    if(profiles is! List || !profiles.any((p)=>p is Map && p['id']==id)) {
      throw const FormatException('Unknown profile');
    }
    final latest = await session();
    if (latest?.sessionId != current.sessionId || latest?.endpoint != current.endpoint) {
      throw const FormatException('Session changed');
    }
    await _storage.write(key:_profileKey,value:id);
    changes.value++;
  }

  Future<Map<String,dynamic>> syncPage(AccountProfile profile,String kind,[String? cursor]) =>
    _request(profile.session.endpoint,'/v1/profiles/${profile.id}/sync/$kind${cursor==null?'':'/$cursor'}',token:profile.session.token);

  Future<Map<String,dynamic>> syncWrite(AccountProfile profile,String kind,String key,int version,Map<String,dynamic> value) =>
    _request(profile.session.endpoint,'/v1/profiles/${profile.id}/sync/$kind/$key',method:'PUT',token:profile.session.token,
      data:{'expectedVersion':version,'value':value});

  Future<Map<String, dynamic>> me(AccountSession session) =>
      _request(session.endpoint, '/v1/me', token: session.token);

  Future<Map<String, dynamic>> ownerAccounts(AccountSession session) =>
      _request(session.endpoint, '/v1/owner/accounts', token: session.token);

  Future<void> ownerAccountAction(AccountSession session, String id, String action) async {
    if (!_idPattern.hasMatch(id) || !['approve','disable'].contains(action)) {
      throw const FormatException('Invalid account action');
    }
    await _request(session.endpoint, '/v1/owner/accounts/$id/$action',
        method: 'POST', token: session.token, data: {});
  }

  Future<Map<String, dynamic>> devices(AccountSession session) =>
      _request(session.endpoint, '/v1/devices', token: session.token);

  Future<void> createProfile(AccountSession session, String name) async {
    if (name.trim().isEmpty || name.trim().length > 64) {
      throw const FormatException('Invalid profile');
    }
    await _request(session.endpoint, '/v1/profiles',
        method: 'POST', token: session.token, data: {'name': name.trim()});
  }

  /// Forget only the session that was actually rejected; a newer login
  /// must not be erased by an outdated server response.
  Future<void> forgetLocalSession(AccountSession rejected) async {
    final current = await session();
    if (current?.sessionId != rejected.sessionId || current?.endpoint != rejected.endpoint) return;
    await _storage.delete(key: _key);
    await _storage.delete(key: _profileKey);
    changes.value++;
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
    if (id == session.sessionId) {
      await forgetLocalSession(session);
    }
  }
}

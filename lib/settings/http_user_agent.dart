import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../src/rust/api/simple.dart';

const defaultHttpUserAgent = 'zanzibarr/1.1 (+https://zanzibarr.app)';
var _currentHttpUserAgent = '';

/// Only a custom value is added to Dart HTTP requests. Empty restores each
/// client's previous behavior; Rust uses [defaultHttpUserAgent] instead.
Map<String, String> get httpUserAgentHeaders => {
  if (_currentHttpUserAgent.isNotEmpty) 'User-Agent': _currentHttpUserAgent,
};

String normalizeHttpUserAgent(String value) {
  final normalized = value.trim();
  if (normalized.isEmpty) return normalized;
  if (normalized.length > 200) {
    throw const FormatException('User-Agent must be at most 200 characters');
  }
  for (final unit in normalized.codeUnits) {
    if (unit < 0x20 || unit > 0x7e) {
      throw const FormatException(
        'User-Agent must contain only visible ASCII characters',
      );
    }
  }
  return normalized;
}

Future<void> applyHttpUserAgent(String value) async {
  final normalized = normalizeHttpUserAgent(value);
  setHttpUserAgent(userAgent: normalized);
  _currentHttpUserAgent = normalized;
}

typedef HttpUserAgentApply = Future<void> Function(String value);

class HttpUserAgentStore {
  HttpUserAgentStore({FlutterSecureStorage? storage, HttpUserAgentApply? apply})
    : _storage = storage ?? const FlutterSecureStorage(),
      _apply = apply ?? applyHttpUserAgent;

  final FlutterSecureStorage _storage;
  final HttpUserAgentApply _apply;

  static const _key = 'http.userAgent';

  Future<String> load() async {
    final value = await _storage.read(key: _key) ?? '';
    await _apply(value);
    final normalized = normalizeHttpUserAgent(value);
    _currentHttpUserAgent = normalized;
    return normalized;
  }

  Future<void> save(String value) async {
    final normalized = normalizeHttpUserAgent(value);
    await _apply(normalized);
    _currentHttpUserAgent = normalized;
    await _storage.write(key: _key, value: normalized);
  }
}

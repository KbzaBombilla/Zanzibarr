import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Locale, ThemeMode;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../metadata/metadata_service.dart';
import 'http_user_agent.dart';
import 'indexer_settings.dart';
import 'opensubtitles_settings.dart';
import 'provider_settings.dart';
import 'ui_preferences.dart';

/// Token-gated LAN interface for editing the application's real settings.
///
/// A phone or PC can replace the TV keyboard. All platforms, including native
/// TV, start it explicitly from Settings so app startup never creates a
/// listener or writes a CKMC token. Secrets are never returned by the API: an
/// unchanged `***` value preserves the stored secret. The transport is HTTP,
/// so the UI tells users to use a trusted LAN.
class WebSettingsServer {
  WebSettingsServer({
    FlutterSecureStorage? storage,
    ProviderSettingsStore? providerStore,
    IndexerSettingsStore? indexerStore,
    OpenSubtitlesSettingsStore? osStore,
    MetadataSettingsStore? metadataStore,
    UiPreferencesStore? uiStore,
    HttpUserAgentApply? httpApply,
    InternetAddress? bindAddress,
    this.startPort = _defaultPort,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _providers = providerStore ?? ProviderSettingsStore(),
       _indexers = indexerStore ?? IndexerSettingsStore(),
       _os = osStore ?? OpenSubtitlesSettingsStore(),
       _metadata = metadataStore ?? MetadataSettingsStore(),
       _ui = uiStore ?? UiPreferencesStore(),
       _httpUserAgent = HttpUserAgentStore(
         apply: httpApply ?? applyHttpUserAgent,
       ),
       _bindAddress = bindAddress ?? InternetAddress.anyIPv4;

  static const _tokenKey = 'web.token';
  static const _mask = '***';
  static const _assetPath = 'assets/settings_ui/index.html';
  static const _defaultPort = 8099;
  static const _portTries = 10;
  static const _maxBodyBytes = 1024 * 1024;
  static const _maxProfiles = 32;
  static const _tokenAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  static final WebSettingsServer shared = WebSettingsServer();

  final FlutterSecureStorage _storage;
  final ProviderSettingsStore _providers;
  final IndexerSettingsStore _indexers;
  final OpenSubtitlesSettingsStore _os;
  final MetadataSettingsStore _metadata;
  final UiPreferencesStore _ui;
  final HttpUserAgentStore _httpUserAgent;
  final InternetAddress _bindAddress;
  final int startPort;

  HttpServer? _server;
  Future<void>? _starting;
  Future<void> _pendingWrite = Future<void>.value();
  String _token = '';
  String? activeUrl;
  String? activeError;

  bool get isRunning => _server != null;
  String get token => _token;
  int get port => _server?.port ?? 0;

  /// Starts one listener. Concurrent callers share the same startup operation.
  Future<void> start() => _starting ??= _start().whenComplete(() {
    _starting = null;
  });

  Future<void> _start() async {
    if (_server != null) return;
    activeError = null;
    try {
      _token = await _ensureToken();
      HttpServer? server;
      String? lastError;
      final tries = startPort == 0 ? 1 : _portTries;
      for (var i = 0; i < tries; i++) {
        try {
          server = await HttpServer.bind(
            _bindAddress,
            startPort == 0 ? 0 : startPort + i,
            shared: false,
          );
          break;
        } on SocketException catch (error) {
          lastError = error.message;
        }
      }
      if (server == null) {
        final ports = startPort == 0
            ? '0'
            : '$startPort-${startPort + _portTries - 1}';
        activeError = 'port $ports: ${lastError ?? 'unknown error'}';
        debugPrint('WebSettingsServer: ${activeError!}');
        return;
      }
      server.idleTimeout = const Duration(seconds: 30);
      final String host;
      try {
        host = await _lanHost();
      } catch (_) {
        await server.close(force: true);
        rethrow;
      }
      _server = server;
      activeUrl = 'http://$host:${server.port}/?t=$_token';
      unawaited(_serve(server));
    } catch (error, stack) {
      final server = _server;
      _server = null;
      activeUrl = null;
      await server?.close(force: true);
      activeError = error.toString();
      debugPrint('WebSettingsServer: startup failed: $error\n$stack');
    }
  }

  Future<void> stop() async {
    await _starting;
    final server = _server;
    _server = null;
    activeUrl = null;
    activeError = null;
    await server?.close(force: true);
  }

  Future<void> _serve(HttpServer server) async {
    try {
      await for (final request in server) {
        unawaited(
          _handle(request).catchError((Object error) {
            debugPrint('WebSettingsServer: request failed: $error');
          }),
        );
      }
    } on HttpException {
      // Listener closed.
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    _setSecurityHeaders(response);
    try {
      final path = request.uri.path;
      final isHtml =
          (path == '/' || path == '/index.html') &&
          (request.method == 'GET' || request.method == 'HEAD');
      if (!_validHost(request) ||
          !_authorized(request, allowQueryToken: isHtml)) {
        await _json(response, HttpStatus.forbidden, {'error': 'forbidden'});
        return;
      }
      if (path == '/api/settings') {
        switch (request.method) {
          case 'GET':
            await _json(response, HttpStatus.ok, await _readSettings());
            return;
          case 'PUT':
            if (!_sameOriginMutation(request)) {
              await _json(response, HttpStatus.forbidden, {
                'error': 'cross-site request',
              });
              return;
            }
            if (request.headers.contentType?.mimeType.toLowerCase() !=
                ContentType.json.mimeType) {
              await _json(response, HttpStatus.unsupportedMediaType, {
                'error': 'application/json is required',
              });
              return;
            }
            if (request.contentLength > _maxBodyBytes) {
              await _json(response, HttpStatus.requestEntityTooLarge, {
                'error': 'request body is too large',
              });
              return;
            }
            final decoded = await _readJsonObject(request);
            final counts = await _serializeWrite(() => _apply(decoded));
            await _json(response, HttpStatus.ok, {'ok': true, ...counts});
            return;
          default:
            await _json(response, HttpStatus.methodNotAllowed, {
              'error': 'method not allowed',
            });
            return;
        }
      }
      if (isHtml) {
        final html = await rootBundle.loadString(_assetPath);
        response.headers.contentType = ContentType.html;
        if (request.method == 'GET') response.write(html);
        await response.close();
        return;
      }
      await _json(response, HttpStatus.notFound, {'error': 'not found'});
    } on _BodyTooLarge {
      await _safeJson(response, HttpStatus.requestEntityTooLarge, {
        'error': 'request body is too large',
      });
    } on _SettingsApplyException catch (error) {
      debugPrint('WebSettingsServer: write/rollback failed: ${error.cause}');
      await _safeJson(response, HttpStatus.internalServerError, {
        'error': error.rollbackFailed.isEmpty
            ? 'settings could not be saved; changes were rolled back'
            : 'settings were only partially applied',
        'rolledBack': error.rollbackFailed.isEmpty,
        'partial': error.rollbackFailed.isNotEmpty,
        'affected': error.affected,
        'rollbackFailed': error.rollbackFailed,
      });
    } on FormatException catch (error) {
      await _safeJson(response, HttpStatus.badRequest, {
        'error': error.message,
      });
    } on Object catch (error) {
      // Do not include request URLs (their query contains the access token) or
      // arbitrary response/storage text in the client-facing error.
      debugPrint('WebSettingsServer: ${request.uri.path} failed: $error');
      await _safeJson(response, HttpStatus.internalServerError, {
        'error': 'settings could not be saved',
      });
    }
  }

  Future<Map<String, dynamic>> _readJsonObject(HttpRequest request) async {
    final bytes = BytesBuilder(copy: false);
    var tooLarge = false;
    await for (final chunk in request) {
      if (tooLarge) continue;
      if (bytes.length + chunk.length > _maxBodyBytes) {
        // Stop retaining data, but drain the declared/chunked request so the
        // client can reliably receive the 413 response instead of a reset.
        tooLarge = true;
        bytes.clear();
        continue;
      }
      bytes.add(chunk);
    }
    if (tooLarge) throw const _BodyTooLarge();
    try {
      final parsed = jsonDecode(utf8.decode(bytes.takeBytes()));
      if (parsed is! Map) {
        throw const FormatException('JSON body must be an object');
      }
      return parsed.cast<String, dynamic>();
    } on FormatException {
      throw const FormatException('invalid JSON body');
    }
  }

  bool _authorized(HttpRequest request, {required bool allowQueryToken}) {
    if (_token.isEmpty) return false;
    if (request.headers.value('x-token') == _token) return true;
    return allowQueryToken && request.uri.queryParameters['t'] == _token;
  }

  bool _validHost(HttpRequest request) {
    final expected = Uri.tryParse(activeUrl ?? '');
    final header = request.headers.value(HttpHeaders.hostHeader);
    if (expected == null || header == null) return false;
    try {
      final actual = Uri.parse('http://$header');
      return actual.userInfo.isEmpty &&
          actual.host.toLowerCase() == expected.host.toLowerCase() &&
          actual.port == expected.port;
    } on FormatException {
      return false;
    }
  }

  bool _sameOriginMutation(HttpRequest request) {
    final fetchSite = request.headers.value('sec-fetch-site');
    if (fetchSite != null &&
        fetchSite != 'same-origin' &&
        fetchSite != 'none') {
      return false;
    }
    final origin = request.headers.value('origin');
    if (origin == null) return true; // Non-browser API clients have no Origin.
    final expected = Uri.tryParse(activeUrl ?? '');
    if (expected == null) return false;
    try {
      final actual = Uri.parse(origin);
      return actual.scheme == expected.scheme &&
          actual.host.toLowerCase() == expected.host.toLowerCase() &&
          actual.port == expected.port &&
          actual.path.isEmpty &&
          !actual.hasQuery &&
          !actual.hasFragment;
    } on FormatException {
      return false;
    }
  }

  Future<T> _serializeWrite<T>(Future<T> Function() action) {
    final result = _pendingWrite.then((_) => action());
    _pendingWrite = result.then((_) {}, onError: (_, _) {});
    return result;
  }

  Future<Map<String, Object?>> _readSettings() async {
    final providers = await _providers.loadProfiles();
    final indexers = await _indexers.loadProfiles();
    final os = await _os.load();
    final metadata = await _metadata.load();
    final userAgent = await _httpUserAgent.load();
    final (themeMode, locale) = await _ui.load();
    final activeProviderId = providers.isEmpty
        ? null
        : (await _providers.activeProfileOf(providers)).id;
    return {
      'providers': [
        for (final profile in providers)
          {
            'id': profile.id,
            'label': profile.label,
            'host': profile.host,
            'port': profile.port,
            'username': profile.username,
            'password': _hidden(profile.password),
            'maxConnections': profile.maxConnections,
          },
      ],
      'activeProviderId': activeProviderId,
      'indexers': [
        for (final profile in indexers)
          {
            'id': profile.id,
            'label': profile.label,
            'baseUrl': profile.baseUrl,
            'apiKey': _hidden(profile.apiKey),
            'enabled': profile.enabled,
          },
      ],
      'metadata': {
        'enabled': metadata.enabled,
        'tmdbApiKey': _hidden(metadata.tmdbApiKey),
        'omdbApiKey': _hidden(metadata.omdbApiKey),
      },
      'opensubtitles': {
        'baseUrl': os.baseUrl,
        'apiKey': _hidden(os.apiKey),
        'username': os.username,
        'password': _hidden(os.password),
        'languages': os.languages,
      },
      'http': {'userAgent': userAgent},
      'ui': {'themeMode': themeMode.name, 'locale': locale.languageCode},
    };
  }

  /// Prepares and validates every supplied section before the first write.
  /// Each attempted section also gets a rollback snapshot. Secure storage has
  /// no cross-key transaction, so a write failure rolls back in reverse order;
  /// any rollback failure is reported explicitly instead of being hidden.
  Future<Map<String, int>> _apply(Map<String, dynamic> body) async {
    final providerUpdate =
        body.containsKey('providers') || body.containsKey('activeProviderId')
        ? await _prepareProviders(
            body.containsKey('providers') ? _maps(body['providers']) : null,
            activeRaw: body['activeProviderId'],
            activeProvided: body.containsKey('activeProviderId'),
          )
        : null;
    final indexerUpdate = body.containsKey('indexers')
        ? await _prepareIndexers(_maps(body['indexers']))
        : null;
    final metadataUpdate = body.containsKey('metadata')
        ? await _prepareMetadata(_map(body['metadata']))
        : null;
    final osUpdate = body.containsKey('opensubtitles')
        ? await _prepareOpenSubtitles(_map(body['opensubtitles']))
        : null;
    final uiUpdate = body.containsKey('ui')
        ? await _prepareUi(_map(body['ui']))
        : null;
    final userAgentUpdate = body.containsKey('http')
        ? await _prepareHttpUserAgent(_map(body['http']))
        : null;

    final touched = <String>[];
    final undo = <(String, Future<void> Function())>[];
    try {
      // FRB apply failures happen before profile writes. If a later write
      // fails, the prior runtime and persisted User-Agent are restored too.
      if (userAgentUpdate != null) {
        touched.add('http');
        undo.add(('http', () => _httpUserAgent.save(userAgentUpdate.previous)));
        await _httpUserAgent.save(userAgentUpdate.next);
      }
      if (providerUpdate != null) {
        touched.add('providers');
        undo.add((
          'providers',
          () => _providers.replaceProfiles(
            providerUpdate.previousProfiles,
            activeProfileId: providerUpdate.previousActiveId,
          ),
        ));
        await _providers.replaceProfiles(
          providerUpdate.profiles,
          activeProfileId: providerUpdate.activeId,
        );
      }
      if (indexerUpdate != null) {
        touched.add('indexers');
        undo.add((
          'indexers',
          () => _indexers.replaceProfiles(indexerUpdate.previous),
        ));
        await _indexers.replaceProfiles(indexerUpdate.next);
      }
      if (metadataUpdate != null) {
        touched.add('metadata');
        undo.add(('metadata', () => _metadata.save(metadataUpdate.previous)));
        await _metadata.save(metadataUpdate.next);
      }
      if (osUpdate != null) {
        touched.add('opensubtitles');
        undo.add(('opensubtitles', () => _os.save(osUpdate.previous)));
        await _os.save(osUpdate.next);
      }
      if (uiUpdate != null) {
        touched.add('ui');
        undo.add((
          'ui',
          () async {
            await _ui.saveThemeMode(uiUpdate.previousThemeMode);
            await _ui.saveLocale(uiUpdate.previousLocale);
          },
        ));
        await _ui.saveThemeMode(uiUpdate.themeMode);
        await _ui.saveLocale(uiUpdate.locale);
      }
    } catch (error) {
      final rollbackFailed = <String>[];
      for (final action in undo.reversed) {
        try {
          await action.$2();
        } catch (_) {
          rollbackFailed.add(action.$1);
        }
      }
      throw _SettingsApplyException(error, touched, rollbackFailed);
    }

    return {
      'providers': (await _providers.loadProfiles()).length,
      'indexers': (await _indexers.loadProfiles()).length,
    };
  }

  Future<_ProviderUpdate> _prepareProviders(
    List<Map<String, dynamic>>? incoming, {
    required Object? activeRaw,
    required bool activeProvided,
  }) async {
    final existing = await _providers.loadProfiles();
    final byId = {for (final profile in existing) profile.id: profile};
    if (incoming != null && incoming.length > _maxProfiles) {
      throw const FormatException('too many provider profiles');
    }
    final updated = <ProviderProfile>[];
    final seen = <String>{};
    for (final raw in incoming ?? const <Map<String, dynamic>>[]) {
      final rawId = _string(raw, 'id', fallback: '', maxLength: 128).trim();
      final previous = byId[rawId];
      if (rawId.isNotEmpty && previous == null) {
        throw const FormatException('unknown provider profile id');
      }
      final id = rawId.isEmpty ? _newId(byId.keys.followedBy(seen)) : rawId;
      if (!seen.add(id)) {
        throw const FormatException('duplicate provider profile id');
      }
      final label = _string(raw, 'label', fallback: previous?.label ?? '');
      final host = _string(
        raw,
        'host',
        fallback: previous?.host ?? '',
        maxLength: 253,
      ).trim();
      final username = _string(
        raw,
        'username',
        fallback: previous?.username ?? '',
        maxLength: 512,
      ).trim();
      final password = _secret(raw, 'password', previous?.password ?? '');
      final isBlank =
          label.trim().isEmpty &&
          host.isEmpty &&
          username.isEmpty &&
          password.isEmpty;
      if (isBlank && previous == null) continue;
      _validateProviderHost(host);
      if (username.isEmpty || password.isEmpty) {
        throw const FormatException('provider credentials are incomplete');
      }
      updated.add(
        ProviderProfile(
          id: id,
          label: label.trim(),
          host: host,
          port: _integer(
            raw,
            'port',
            fallback: previous?.port ?? 563,
            minimum: 1,
            maximum: 65535,
          ),
          username: username,
          password: password,
          maxConnections: _integer(
            raw,
            'maxConnections',
            fallback: previous?.maxConnections ?? 10,
            minimum: 1,
            maximum: 60,
          ),
        ),
      );
    }

    final profiles = incoming == null ? existing : updated;
    final storedActive = await _providers.activeProfileId();
    final requested = activeProvided
        ? _rawString(
            activeRaw,
            field: 'activeProviderId',
            maxLength: 128,
          ).trim()
        : (storedActive ?? '');
    if (profiles.isNotEmpty &&
        requested.isNotEmpty &&
        !profiles.any((profile) => profile.id == requested)) {
      throw const FormatException('active provider profile does not exist');
    }
    final activeId = profiles.isEmpty
        ? null
        : requested.isNotEmpty
        ? requested
        : profiles.any((profile) => profile.id == storedActive)
        ? storedActive
        : profiles.first.id;
    return _ProviderUpdate(profiles, activeId, existing, storedActive);
  }

  Future<_Update<List<IndexerProfile>>> _prepareIndexers(
    List<Map<String, dynamic>> incoming,
  ) async {
    final existing = await _indexers.loadProfiles();
    final byId = {for (final profile in existing) profile.id: profile};
    if (incoming.length > _maxProfiles) {
      throw const FormatException('too many indexer profiles');
    }
    final updated = <IndexerProfile>[];
    final seen = <String>{};
    for (final raw in incoming) {
      final rawId = _string(raw, 'id', fallback: '', maxLength: 128).trim();
      final previous = byId[rawId];
      if (rawId.isNotEmpty && previous == null) {
        throw const FormatException('unknown indexer profile id');
      }
      final id = rawId.isEmpty ? _newId(byId.keys.followedBy(seen)) : rawId;
      if (!seen.add(id)) {
        throw const FormatException('duplicate indexer profile id');
      }
      final label = _string(raw, 'label', fallback: previous?.label ?? '');
      final baseUrl = _validateHttpUrl(
        _string(
          raw,
          'baseUrl',
          fallback: previous?.baseUrl ?? '',
          maxLength: 2048,
        ).trim(),
        field: 'indexer',
      );
      final apiKey = _secret(raw, 'apiKey', previous?.apiKey ?? '').trim();
      final enabled = raw.containsKey('enabled')
          ? _bool(raw['enabled'], field: 'indexer enabled')
          : (previous?.enabled ?? true);
      if (previous == null &&
          label.trim().isEmpty &&
          baseUrl.isEmpty &&
          apiKey.isEmpty) {
        continue;
      }
      updated.add(
        IndexerProfile(
          id: id,
          label: label.trim(),
          baseUrl: baseUrl,
          apiKey: apiKey,
          enabled: enabled,
        ),
      );
    }
    return _Update(updated, existing);
  }

  Future<_Update<MetadataSettings>> _prepareMetadata(
    Map<String, dynamic> map,
  ) async {
    final current = await _metadata.load();
    final next = MetadataSettings(
      enabled: map.containsKey('enabled')
          ? _bool(map['enabled'], field: 'metadata enabled')
          : current.enabled,
      tmdbApiKey: _secret(map, 'tmdbApiKey', current.tmdbApiKey).trim(),
      omdbApiKey: _secret(map, 'omdbApiKey', current.omdbApiKey).trim(),
    );
    return _Update(next, current);
  }

  Future<_Update<OpenSubtitlesSettings>> _prepareOpenSubtitles(
    Map<String, dynamic> map,
  ) async {
    final current = await _os.load();
    final languages = map.containsKey('languages')
        ? _languageList(map['languages'])
        : current.languages;
    final next = OpenSubtitlesSettings(
      baseUrl: _validateHttpUrl(
        _string(
          map,
          'baseUrl',
          fallback: current.baseUrl,
          maxLength: 2048,
        ).trim(),
        field: 'OpenSubtitles',
      ),
      apiKey: _secret(map, 'apiKey', current.apiKey).trim(),
      username: _string(
        map,
        'username',
        fallback: current.username,
        maxLength: 512,
      ).trim(),
      password: _secret(map, 'password', current.password),
      languages: languages,
    );
    return _Update(next, current);
  }

  Future<_Update<String>> _prepareHttpUserAgent(
    Map<String, dynamic> map,
  ) async {
    final previous = await _httpUserAgent.load();
    final value = map.containsKey('userAgent')
        ? _rawString(map['userAgent'], field: 'User-Agent', maxLength: 4096)
        : previous;
    return _Update(normalizeHttpUserAgent(value), previous);
  }

  Future<_UiUpdate> _prepareUi(Map<String, dynamic> map) async {
    final (currentTheme, currentLocale) = await _ui.load();
    final themeName = _string(
      map,
      'themeMode',
      fallback: currentTheme.name,
      maxLength: 16,
    );
    final themeMode = switch (themeName) {
      'dark' => ThemeMode.dark,
      'light' => ThemeMode.light,
      _ => throw const FormatException('invalid theme mode'),
    };
    final code = _string(
      map,
      'locale',
      fallback: currentLocale.languageCode,
      maxLength: 16,
    );
    final locales = supportedAppLocales
        .map((entry) => entry.$1)
        .where((locale) => locale.languageCode == code);
    if (locales.isEmpty) throw const FormatException('invalid locale');
    return _UiUpdate(themeMode, locales.first, currentTheme, currentLocale);
  }

  Future<String> _ensureToken() async {
    try {
      final stored = await _storage.read(key: _tokenKey);
      // 26 base32 characters carry 130 bits. Shorter tokens from development
      // builds are replaced rather than kept as a weak LAN credential.
      if (stored != null &&
          stored.length == 26 &&
          stored.codeUnits.every(
            (unit) => _tokenAlphabet.contains(String.fromCharCode(unit)),
          )) {
        return stored;
      }
    } catch (error) {
      debugPrint('WebSettingsServer: token could not be read: $error');
    }
    final random = Random.secure();
    final token = List.generate(
      26,
      (_) => _tokenAlphabet[random.nextInt(_tokenAlphabet.length)],
    ).join();
    try {
      await _storage.write(key: _tokenKey, value: token);
    } catch (error) {
      debugPrint('WebSettingsServer: token could not be written: $error');
    }
    return token;
  }

  Future<String> _lanHost() async {
    if (_bindAddress.address != InternetAddress.anyIPv4.address) {
      return _bindAddress.address;
    }
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      final addresses = [
        for (final interface in interfaces)
          for (final address in interface.addresses) address.address,
      ];
      for (final address in addresses) {
        if (_isPrivateLan(address)) return address;
      }
      if (addresses.isNotEmpty) return addresses.first;
    } on SocketException {
      // Network interfaces could not be inspected.
    }
    return '127.0.0.1';
  }

  static bool _isPrivateLan(String address) {
    if (address.startsWith('192.168.') || address.startsWith('10.')) {
      return true;
    }
    final parts = address.split('.');
    if (parts.length == 4 && parts[0] == '172') {
      final second = int.tryParse(parts[1]);
      return second != null && second >= 16 && second <= 31;
    }
    return false;
  }

  static void _setSecurityHeaders(HttpResponse response) {
    response.headers.set('cache-control', 'no-store');
    response.headers.set('x-content-type-options', 'nosniff');
    response.headers.set('x-frame-options', 'DENY');
    response.headers.set('referrer-policy', 'no-referrer');
    response.headers.set(
      'content-security-policy',
      "default-src 'self'; connect-src 'self'; img-src 'self' data:; "
          "style-src 'unsafe-inline'; script-src 'unsafe-inline'; "
          "base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
    );
  }

  static Future<void> _json(
    HttpResponse response,
    int status,
    Object body,
  ) async {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    await response.close();
  }

  static Future<void> _safeJson(
    HttpResponse response,
    int status,
    Object body,
  ) async {
    try {
      await _json(response, status, body);
    } on StateError {
      // Response was already closed.
    }
  }

  static Map<String, dynamic> _map(Object? raw) {
    if (raw is! Map) throw const FormatException('settings section is invalid');
    return raw.cast<String, dynamic>();
  }

  static List<Map<String, dynamic>> _maps(Object? raw) {
    if (raw is! List) throw const FormatException('profile list is invalid');
    return [for (final item in raw) _map(item)];
  }

  static String _string(
    Map<String, dynamic> map,
    String key, {
    required String fallback,
    int maxLength = 4096,
  }) {
    if (!map.containsKey(key)) return fallback;
    return _rawString(map[key], field: key, maxLength: maxLength);
  }

  static String _rawString(
    Object? raw, {
    required String field,
    required int maxLength,
  }) {
    if (raw is! String || raw.length > maxLength || raw.contains('\u0000')) {
      throw FormatException('invalid $field');
    }
    return raw;
  }

  static String _secret(Map<String, dynamic> map, String key, String current) {
    final incoming = _string(map, key, fallback: current);
    return incoming == _mask ? current : incoming;
  }

  static bool _bool(Object? raw, {required String field}) {
    if (raw is! bool) throw FormatException('invalid $field');
    return raw;
  }

  static int _integer(
    Map<String, dynamic> map,
    String key, {
    required int fallback,
    required int minimum,
    required int maximum,
  }) {
    if (!map.containsKey(key)) return fallback;
    final raw = map[key];
    final value = switch (raw) {
      int parsed => parsed,
      String text => int.tryParse(text),
      _ => null,
    };
    if (value == null || value < minimum || value > maximum) {
      throw FormatException('invalid $key');
    }
    return value;
  }

  static void _validateProviderHost(String host) {
    final hostname = RegExp(
      r'^(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)'
      r'(?:\.(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?))*\.?$',
    );
    if (host.isEmpty ||
        host.length > 253 ||
        host.contains(RegExp(r'\s')) ||
        !hostname.hasMatch(host)) {
      throw const FormatException('invalid provider host');
    }
  }

  static String _validateHttpUrl(String value, {required String field}) {
    if (value.isEmpty) return value;
    if (value.length > 2048 || value.contains(RegExp(r'\s'))) {
      throw FormatException('invalid $field URL');
    }
    try {
      final uri = Uri.parse(value);
      if (!(uri.isScheme('http') || uri.isScheme('https')) ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          uri.hasFragment) {
        throw FormatException('invalid $field URL');
      }
      // Force validation of a malformed explicit port as well.
      final _ = uri.port;
    } on FormatException {
      throw FormatException('invalid $field URL');
    }
    return value;
  }

  static List<String> _languageList(Object? raw) {
    if (raw is! List || raw.length > 10) {
      throw const FormatException('invalid subtitle languages');
    }
    final result = <String>[];
    for (final item in raw) {
      if (item is! String) {
        throw const FormatException('invalid subtitle language');
      }
      final code = item.trim().toLowerCase();
      if (code.isEmpty ||
          code.length > 6 ||
          !code.codeUnits.every(
            (unit) =>
                (unit >= 0x30 && unit <= 0x39) ||
                (unit >= 0x61 && unit <= 0x7a),
          )) {
        throw const FormatException('invalid subtitle language');
      }
      if (!result.contains(code)) result.add(code);
    }
    return result;
  }

  static String _newId(Iterable<String> existing) {
    final ids = existing.toSet();
    var id = ProviderProfile.newId();
    while (ids.contains(id)) {
      id = '${ProviderProfile.newId()}x';
    }
    return id;
  }

  static String _hidden(String value) => value.isEmpty ? '' : _mask;
}

class _Update<T> {
  const _Update(this.next, this.previous);
  final T next;
  final T previous;
}

class _ProviderUpdate {
  const _ProviderUpdate(
    this.profiles,
    this.activeId,
    this.previousProfiles,
    this.previousActiveId,
  );
  final List<ProviderProfile> profiles;
  final String? activeId;
  final List<ProviderProfile> previousProfiles;
  final String? previousActiveId;
}

class _UiUpdate {
  const _UiUpdate(
    this.themeMode,
    this.locale,
    this.previousThemeMode,
    this.previousLocale,
  );
  final ThemeMode themeMode;
  final Locale locale;
  final ThemeMode previousThemeMode;
  final Locale previousLocale;
}

class _SettingsApplyException implements Exception {
  const _SettingsApplyException(this.cause, this.affected, this.rollbackFailed);
  final Object cause;
  final List<String> affected;
  final List<String> rollbackFailed;
}

class _BodyTooLarge implements Exception {
  const _BodyTooLarge();
}

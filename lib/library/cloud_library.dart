import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../storage/container_paths.dart';

const _maxCatalog = 16 * 1024 * 1024;
const _maxFile = 32 * 1024 * 1024;
final _digest = RegExp(r'^[a-f0-9]{64}$');

enum CloudFailure { auth, missing, rateLimit, http, tls, network, timeout, catalog, storage }

class CloudConnectionException implements Exception {
  const CloudConnectionException(this.reason);
  final CloudFailure reason;
  @override
  String toString() => 'Cloud connection: ${reason.name}';
}

/// Safe, fixed diagnostics; never render URLs, response bodies or tokens.
String cloudFailureText(CloudFailure reason, {required bool spanish}) {
  final (es, en) = switch (reason) {
    CloudFailure.auth => ('El Worker rechazó el token de lectura (401/403).', 'The Worker rejected the read token (401/403).'),
    CloudFailure.missing => ('El Worker no encuentra el catálogo (404).', 'The Worker could not find the catalog (404).'),
    CloudFailure.rateLimit => ('El Worker está limitando las peticiones (429).', 'The Worker is rate limiting requests (429).'),
    CloudFailure.http => ('El Worker devolvió un error HTTP.', 'The Worker returned an HTTP error.'),
    CloudFailure.tls => ('La TV no pudo validar el certificado HTTPS. Comprueba también la fecha y hora.', 'The TV could not validate the HTTPS certificate. Also check the clock.'),
    CloudFailure.network => ('No se pudo llegar al Worker. Comprueba Internet y DNS.', 'Could not reach the Worker. Check Internet and DNS.'),
    CloudFailure.timeout => ('El Worker tardó demasiado en responder.', 'The Worker took too long to respond.'),
    CloudFailure.catalog => ('El catálogo recibido no es válido o supera el límite.', 'The catalog was invalid or exceeded the limit.'),
    CloudFailure.storage => ('No se pudo guardar o leer la configuración o el catálogo en el dispositivo.', 'Could not save or read settings or the catalog on this device.'),
  };
  return spanish ? es : en;
}

class CloudLibraryConfig {
  CloudLibraryConfig(String endpoint, this.token)
      : endpoint = Uri.parse(endpoint.trim()) {
    if (this.endpoint.scheme != 'https' ||
        this.endpoint.host.isEmpty ||
        this.endpoint.userInfo.isNotEmpty ||
        this.endpoint.hasQuery || this.endpoint.hasFragment ||
        (this.endpoint.path.isNotEmpty && this.endpoint.path != '/') ||
        token.length < 32 || token.length > 256 ||
        !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(token)) {
      throw const FormatException('Invalid HTTPS endpoint or access token');
    }
  }

  final Uri endpoint;
  final String token;
  String get namespace => sha256.convert(utf8.encode(endpoint.origin)).toString();
  Map<String, String> toJson() => {'endpoint': endpoint.origin, 'token': token};
}

class CloudEntry {
  const CloudEntry({required this.id, required this.releaseName,
    required this.nzb, this.manifest});
  final String id;
  final String releaseName;
  final String nzb;
  final String? manifest;

  /// Matches the local file-pair signature, without fetching remote objects.
  String get contentSignature => '$nzb|${manifest ?? "-"}';

  factory CloudEntry.fromJson(Object? value) {
    if (value is! Map) throw const FormatException('Invalid catalog entry');
    final id = value['id'];
    final name = value['releaseName'];
    final nzb = value['nzb'];
    final manifest = value['manifest'];
    if (id is! String || !_digest.hasMatch(id) ||
        name is! String || name.trim().isEmpty || name.length > 2048 ||
        nzb is! String || !_digest.hasMatch(nzb) ||
        (manifest != null && (manifest is! String || !_digest.hasMatch(manifest)))) {
      throw const FormatException('Invalid catalog entry');
    }
    final expected = sha256.convert(utf8.encode('$nzb:${manifest ?? ""}')).toString();
    if (id != expected) throw const FormatException('Invalid catalog identity');
    return CloudEntry(id: id, releaseName: name, nzb: nzb,
        manifest: manifest as String?);
  }
  Map<String, Object?> toJson() => {
    'id': id, 'releaseName': releaseName, 'nzb': nzb, 'manifest': manifest,
  };
}

class CloudCatalog {
  const CloudCatalog(this.entries, this.updatedAt, this.etag);
  final List<CloudEntry> entries;
  final DateTime updatedAt;
  final String? etag;

  factory CloudCatalog.parse(Object? value, {String? etag, DateTime? now}) {
    if (value is! Map || value['version'] != 1 || value['entries'] is! List) {
      throw const FormatException('Unsupported cloud catalog');
    }
    final raw = value['entries'] as List;
    if (raw.length > 50000) throw const FormatException('Catalog too large');
    final entries = raw.map(CloudEntry.fromJson).toList(growable: false);
    if (entries.map((e) => e.id).toSet().length != entries.length) {
      throw const FormatException('Duplicate cloud identity');
    }
    return CloudCatalog(entries, now ?? DateTime.now().toUtc(), etag);
  }
}

class CloudLibrary {
  CloudLibrary({FlutterSecureStorage? storage, Directory? directory})
      : _storage = storage ?? const FlutterSecureStorage(), _directory = directory;
  static final shared = CloudLibrary();
  final FlutterSecureStorage _storage;
  final Directory? _directory;
  static const _key = 'marea.cloud.read.v1';
  static const _pendingKey = 'marea.cloud.pending.read.v1';
  static const _webos = String.fromEnvironment('ZANZIBARR_TV_OS') == 'webos';
  static Future<SecurityContext>? _webosTrust;
  Future<int?>? _refreshing;
  final Map<String, Future<String>> _downloads = {};

  Future<CloudLibraryConfig?> _readConfig(String key) async {
    final raw = await _storage.read(key: key);
    if (raw == null || raw.isEmpty) return null;
    final value = jsonDecode(raw) as Map;
    return CloudLibraryConfig(value['endpoint'] as String, value['token'] as String);
  }

  Future<CloudLibraryConfig?> config() => _readConfig(_key);

  Future<CloudLibraryConfig?> pendingConfig() => _readConfig(_pendingKey);

  Future<void> _writeConfig(String key, CloudLibraryConfig value) async {
    try {
      await _storage.write(key: key, value: jsonEncode(value.toJson()));
      final saved = await _readConfig(key);
      if (saved?.endpoint.origin != value.endpoint.origin || saved?.token != value.token) {
        throw const CloudConnectionException(CloudFailure.storage);
      }
    } catch (_) {
      throw const CloudConnectionException(CloudFailure.storage);
    }
  }

  /// A user-authorized transfer can be retried without retyping the token.
  /// Pending credentials never replace the active connection before validation.
  Future<void> rememberPending(CloudLibraryConfig c) => _writeConfig(_pendingKey, c);

  Future<void> clearPending() => _storage.delete(key: _pendingKey);

  static Future<SecurityContext> _loadWebosTrust() async {
    // The isolated webOS build packages the Ubuntu CA store. Supplement the
    // platform roots; do not disable certificate/hostname verification.
    final bundle = await rootBundle.load('assets/marea-cloud-ca-bundle.pem');
    return SecurityContext(withTrustedRoots: true)
      ..setTrustedCertificatesBytes(bundle.buffer.asUint8List(bundle.offsetInBytes, bundle.lengthInBytes));
  }

  /// Reuse native webOS CA handling for the separate HTTPS account service.
  static Future<HttpClient> createTrustedHttpClient() => _httpClient();

  static Future<HttpClient> _httpClient() async {
    if (!_webos) return HttpClient();
    try {
      return HttpClient(context: await (_webosTrust ??= _loadWebosTrust()));
    } catch (_) {
      _webosTrust = null;
      throw const CloudConnectionException(CloudFailure.tls);
    }
  }

  Future<Directory> _root(CloudLibraryConfig config) async {
    final support = _directory ?? await getApplicationSupportDirectory();
    return Directory('${support.path}/marea_cloud/${config.namespace}');
  }

  static bool isCloudPath(String path) => RegExp(
    r'(?:^|/)marea_cloud/[a-f0-9]{64}/files/[a-f0-9]{64}\.nzb$',
  ).hasMatch(path.replaceAll('\\', '/'));

  Future<String> pathFor(CloudLibraryConfig config, CloudEntry entry) async =>
      '${(await _root(config)).path}/files/${entry.id}.nzb';

  Future<CloudCatalog?> _cached(CloudLibraryConfig config) async {
    try {
      final value = jsonDecode(await File('${(await _root(config)).path}/catalog.json').readAsString()) as Map;
      return CloudCatalog.parse(value, etag: value['etag'] as String?,
        now: DateTime.parse(value['updatedAt'] as String));
    } catch (_) {
      return null;
    }
  }

  Future<CloudCatalog?> cachedCatalog() async {
    final c = await config();
    return c == null ? null : _cached(c);
  }

  Future<void> _atomicWrite(File file, List<int> bytes) async {
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
    try {
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(file.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<({int status, Uint8List bytes, String? etag})> _get(
      CloudLibraryConfig config, String path, int maxBytes, {String? etag}) async {
    final client = await _httpClient();
    client.connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(config.endpoint.resolve(path)).timeout(const Duration(seconds: 20));
      req.followRedirects = false;
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${config.token}');
      if (etag != null) req.headers.set(HttpHeaders.ifNoneMatchHeader, etag);
      final response = await req.close().timeout(const Duration(seconds: 30));
      if (response.statusCode == 304) {
        return (status: 304, bytes: Uint8List(0), etag: etag);
      }
      if (response.statusCode != 200) {
        throw CloudConnectionException(switch (response.statusCode) {
          401 || 403 => CloudFailure.auth,
          404 => CloudFailure.missing,
          429 => CloudFailure.rateLimit,
          _ => CloudFailure.http,
        });
      }
      if (response.contentLength > maxBytes) {
        throw const FormatException('Cloud object exceeds size limit');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        if (bytes.length + chunk.length > maxBytes) {
          throw const FormatException('Cloud object exceeds size limit');
        }
        bytes.add(chunk);
      }
      return (status: 200, bytes: bytes.takeBytes(),
        etag: response.headers.value(HttpHeaders.etagHeader));
    } finally {
      client.close(force: true);
    }
  }

  Future<CloudCatalog> _fetchCatalog(CloudLibraryConfig c, {bool force = false}) async {
    final previous = force ? null : await _cached(c);
    final result = await _get(c, '/catalog.json', _maxCatalog, etag: previous?.etag);
    final next = result.status == 304 && previous != null
        ? CloudCatalog(previous.entries, DateTime.now().toUtc(), previous.etag)
        : CloudCatalog.parse(jsonDecode(utf8.decode(result.bytes)), etag: result.etag);
    await _atomicWrite(File('${(await _root(c)).path}/catalog.json'), utf8.encode(jsonEncode({
      'version': 1, 'entries': next.entries.map((e) => e.toJson()).toList(),
      'updatedAt': next.updatedAt.toIso8601String(), 'etag': next.etag,
    })));
    return next;
  }

  Future<int> verifyConnection(CloudLibraryConfig c) async {
    try {
      return (await _fetchCatalog(c, force: true)).entries.length;
    } on CloudConnectionException {
      rethrow;
    } on HandshakeException {
      throw const CloudConnectionException(CloudFailure.tls);
    } on TlsException {
      throw const CloudConnectionException(CloudFailure.tls);
    } on SocketException {
      throw const CloudConnectionException(CloudFailure.network);
    } on HttpException {
      throw const CloudConnectionException(CloudFailure.network);
    } on TimeoutException {
      throw const CloudConnectionException(CloudFailure.timeout);
    } on FormatException {
      throw const CloudConnectionException(CloudFailure.catalog);
    } catch (_) {
      throw const CloudConnectionException(CloudFailure.storage);
    }
  }

  Future<void> saveVerifiedConnection(CloudLibraryConfig c) => _writeConfig(_key, c);

  Future<int> connect(CloudLibraryConfig c) async {
    final count = await verifyConnection(c);
    await saveVerifiedConnection(c);
    // The verified config is already active. Stale pending cleanup is best effort.
    try { await clearPending(); } catch (_) {}
    return count;
  }

  Future<void> disconnect() async {
    await _storage.delete(key: _key);
    await clearPending();
  }

  Future<int?> refresh() => _refreshing ??= (() async {
    final c = await config();
    if (c == null) return null;
    return (await _fetchCatalog(c)).entries.length;
  })().whenComplete(() => _refreshing = null);

  Future<CloudEntry?> entryAtPath(String path) async {
    if (!isCloudPath(path)) return null;
    final c = await config();
    if (c == null) return null;
    final rebased = (ContainerPaths.current.rebase(path) ?? path).replaceAll('\\', '/');
    final root = (await _root(c)).path.replaceAll('\\', '/');
    if (!rebased.startsWith('$root/files/')) return null;
    final id = rebased.split('/').last.replaceFirst('.nzb', '');
    final catalog = await _cached(c);
    if (catalog == null) return null;
    for (final item in catalog.entries) {
      if (item.id == id) return item;
    }
    return null;
  }

  Future<void> _ensureObject(CloudLibraryConfig c, File file, String hash, String suffix) async {
    if (await file.exists() && await file.length() <= _maxFile &&
        sha256.convert(await file.readAsBytes()).toString() == hash) return;
    final response = await _get(c, '/objects/$hash.$suffix', _maxFile);
    if (sha256.convert(response.bytes).toString() != hash) {
      throw const FormatException('Cloud object failed integrity check');
    }
    await _atomicWrite(file, response.bytes);
  }

  Future<String> preparePlayback(String path) async {
    if (!isCloudPath(path)) return path;
    final c = await config();
    if (c == null) throw StateError('Cloud library is not connected');
    final entry = await entryAtPath(path);
    if (entry == null) throw StateError('Title is no longer in the cloud catalog');
    final local = await pathFor(c, entry);
    return _downloads.putIfAbsent(local, () async {
      try {
        final manifest = entry.manifest;
        if (manifest != null) {
          await _ensureObject(c, File('${local.substring(0, local.length - 4)}.manifest.json'),
              manifest, 'manifest.json');
        }
        await _ensureObject(c, File(local), entry.nzb, 'nzb');
        return local;
      } finally {
        _downloads.remove(local);
      }
    });
  }
}

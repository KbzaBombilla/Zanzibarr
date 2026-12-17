import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';

import 'package:dart_cast/dart_cast.dart';

/// UI katmanının ihtiyaç duyduğu dart_cast tipleri buradan dışa açılır;
/// ekranlar paketi doğrudan içe aktarmaz.
export 'package:dart_cast/dart_cast.dart'
    show CastDevice, CastProtocol, CastSession, SessionState;

/// Motordan gelen `cast_url` zaten LAN'dan erişilebilen, seek destekli bir
/// Range uçudur; dart_cast'in MediaProxy'si (harici servislere başlık
/// enjeksiyonu için tasarlanmış) bizde gereksiz bir çift atlama olurdu.
/// Bu dönüştürücü URL'yi olduğu gibi alıcıya verir — veri yolu Rust'ta kalır,
/// dart_cast yalnızca keşif + kumanda için kullanılır.
class _DirectUrlTransformer implements MediaTransformer {
  const _DirectUrlTransformer();

  @override
  Future<TransformedMedia> transform(CastMedia media, MediaProxy proxy) async {
    return TransformedMedia(proxyUrl: media.url, effectiveType: media.type);
  }
}

/// Dosya adından cast medya türü. Alıcılar (özellikle Chromecast Default
/// Media Receiver) kapsayıcıyı uzantıdan ipucu alır.
CastMediaType castMediaTypeFor(String filename) {
  final ext = filename.split('.').last.toLowerCase();
  switch (ext) {
    case 'mp4':
    case 'm4v':
    case 'mov':
      return CastMediaType.mp4;
    case 'ts':
    case 'm2ts':
    case 'mts':
      return CastMediaType.mpegTs;
    default:
      return CastMediaType.mkv;
  }
}

/// StandardMessageCodec decodes nested Swift dictionaries as Map<Object?, Object?>.
/// Normalize the nested metadata as well as the outer device map.
List<CastDevice> decodeBonjourDevices(Object? raw) {
  if (raw is! List) return const [];
  final devices = <CastDevice>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final id = item['id'];
    final name = item['name'];
    final protocolName = item['protocol'];
    final address = item['address'];
    final port = item['port'];
    if (id is! String || name is! String || address is! String ||
        port is! int || port < 1 || port > 65535) continue;
    final ip = InternetAddress.tryParse(address);
    if (ip == null) continue;
    final protocol = switch (protocolName) {
      'chromecast' => CastProtocol.chromecast,
      'airplay' => CastProtocol.airplay,
      _ => null,
    };
    if (protocol == null) continue;
    final rawMetadata = item['metadata'];
    final metadata = <String, String>{};
    if (rawMetadata is Map) {
      for (final entry in rawMetadata.entries) {
        final key = entry.key;
        final value = entry.value;
        if (key is String && value is String) metadata[key] = value;
      }
    }
    devices.add(CastDevice(
      id: id,
      name: name,
      protocol: protocol,
      address: ip,
      port: port,
      metadata: metadata,
    ));
  }
  return devices;
}

/// Player ekranının cast servisinden beklediği asgari sözleşme. Testlerde
/// sahte uygulama enjekte edilebilsin diye dart_cast tiplerinden arındırılmış
/// değil, dart_cast tiplerini taşıyan dar bir arayüzdür (CastDevice seçimi
/// kullanıcıya sorulduğundan UI katmanının tipe ihtiyacı var).
abstract class CastController {
  CastSession? get activeSession;
  Stream<List<CastDevice>> discoverDevices({
    Duration timeout = const Duration(seconds: 10),
  });
  void stopDiscovery();
  Future<CastSession> startCasting(
    CastDevice device, {
    required String url,
    required String title,
    Duration? startPosition,
    Duration? duration,
  });
  Future<void> stopCasting();

  Future<void> dispose();
}

/// Uygulama seviyesi cast servisi: dart_cast'i Zanzibarr'ın ihtiyaçlarına
/// indirger. Chromecast birincil hedef; AirPlay best-effort (alıcı desteği
/// donanıma bağlı). DLNA bu turda kapsam dışı.
class AppCastService implements CastController {
  AppCastService()
    : _service = CastService(
        discoveryProviders: [
          ChromecastDiscoveryProvider(),
          AirPlayDiscoveryProvider(),
        ],
        sessionFactory: _createSession,
      );

  final CastService _service;
  static const _bonjour = MethodChannel('marea/cast_discovery');
  int _scanGeneration = 0;

  static CastSession _createSession(CastDevice device) {
    switch (device.protocol) {
      case CastProtocol.chromecast:
        return ChromecastSession(
          device: device,
          mediaTransformer: const _DirectUrlTransformer(),
        );
      case CastProtocol.airplay:
        return AirPlaySession(
          device,
          mediaTransformer: const _DirectUrlTransformer(),
        );
      case CastProtocol.dlna:
        throw UnsupportedError('DLNA is not supported yet');
    }
  }

  /// Aktif cast oturumu; bağlı cihaz yoksa null.
  @override
  CastSession? get activeSession => _service.activeSession;

  /// LAN'daki cast cihazlarını keşfeder. Yayın, timeout sonunda kapanır.
  @override
  Stream<List<CastDevice>> discoverDevices({
    Duration timeout = const Duration(seconds: 10),
  }) {
    if (Platform.isIOS) return _discoverIos(timeout);
    return _service.startDiscovery(
      protocols: {CastProtocol.chromecast, CastProtocol.airplay},
      timeout: timeout,
    );
  }

  Stream<List<CastDevice>> _discoverIos(Duration timeout) async* {
    final generation = ++_scanGeneration;
    final watch = Stopwatch()..start();
    await _bonjour.invokeMethod<void>('start');
    try {
      while (generation == _scanGeneration && watch.elapsed < timeout) {
        final snapshot = await _bonjour.invokeMapMethod<String, dynamic>('snapshot');
        if (generation != _scanGeneration) return;
        final devices = decodeBonjourDevices(snapshot?['devices']);
        final errors = snapshot?['errors'] as List? ?? const [];
        if (errors.isNotEmpty && devices.isEmpty && watch.elapsed >= timeout - const Duration(seconds: 1)) {
          throw StateError(errors.join('; '));
        }
        yield devices;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    } finally {
      if (generation == _scanGeneration) {
        await _bonjour.invokeMethod<void>('stop');
      }
    }
  }

  @override
  void stopDiscovery() {
    _scanGeneration++;
    if (Platform.isIOS) {
      unawaited(_bonjour.invokeMethod<void>('stop').catchError((Object _) {}));
    }
    _service.stopDiscovery();
  }

  /// Cihaza bağlanır ve verilen URL'yi yükleyip oynatmaya başlar.
  @override
  Future<CastSession> startCasting(
    CastDevice device, {
    required String url,
    required String title,
    Duration? startPosition,
    Duration? duration,
  }) async {
    final session = await _service.connect(device);
    await session.loadMedia(
      CastMedia(
        url: url,
        type: castMediaTypeFor(title),
        title: title,
        startPosition: startPosition,
        duration: duration,
      ),
    );
    return session;
  }

  @override
  Future<void> stopCasting() async {
    final session = _service.activeSession;
    if (session == null) {
      return;
    }
    try {
      await session.stop();
    } finally {
      await session.disconnect();
    }
  }

  @override
  Future<void> dispose() async {
    stopDiscovery();
    await _service.dispose();
  }
}

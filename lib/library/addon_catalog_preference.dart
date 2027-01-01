import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Device-local switch. Existing installations remain enabled on upgrade.
abstract final class AddonCatalogPreference {
  static const storageKey = 'marea.addons.catalog_enabled.v1';
  static final changes = ValueNotifier<bool?>(null);

  static Future<bool> read([FlutterSecureStorage storage = const FlutterSecureStorage()]) async =>
      await storage.read(key: storageKey) != 'false';

  static Future<void> save(bool enabled,
      [FlutterSecureStorage storage = const FlutterSecureStorage()]) async {
    await storage.write(key: storageKey, value: enabled ? 'true' : 'false');
    changes.value = enabled;
  }
}

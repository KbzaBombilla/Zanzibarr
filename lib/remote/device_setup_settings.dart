import '../library/cloud_library.dart';
import '../metadata/metadata_service.dart';
import '../player/media_preferences.dart';
import '../settings/provider_settings.dart';
import '../settings/ui_preferences.dart';

/// Only these fixed codes cross the LAN; never include underlying exceptions,
/// request data, credentials, or local file paths.
class DeviceSetupFailure implements Exception {
  const DeviceSetupFailure(this.code);
  final String code;
}

/// Explicit transfer of the active account and read-only library connection.
/// No indexer passwords, admin R2 keys, media, history or filesystem paths.
class DeviceSetupSettings {
  DeviceSetupSettings({
    ProviderSettingsStore? providers,
    MetadataSettingsStore? metadata,
    UiPreferencesStore? ui,
    CloudLibrary? cloud,
  }) : providers = providers ?? ProviderSettingsStore(),
       metadata = metadata ?? MetadataSettingsStore(),
       ui = ui ?? UiPreferencesStore(),
       cloud = cloud ?? CloudLibrary.shared;

  final ProviderSettingsStore providers;
  final MetadataSettingsStore metadata;
  final UiPreferencesStore ui;
  final CloudLibrary cloud;

  Future<Map<String, Object?>> capture() async {
    final profiles = await providers.loadProfiles();
    if (profiles.isEmpty) throw StateError('Provider not configured');
    final provider = await providers.activeProfileOf(profiles);
    final config = await cloud.config();
    if (!provider.isComplete || config == null) {
      throw StateError('Provider and Cloud must be configured');
    }
    final meta = await metadata.load();
    final (_, locale) = await ui.load();
    final defaults = await ui.loadPlaybackDefaults();
    return {
      'version': 1,
      'provider': provider.toJson(),
      'cloud': config.toJson(),
      'metadata': {
        'tmdbApiKey': meta.tmdbApiKey,
        'omdbApiKey': meta.omdbApiKey,
        'enabled': meta.enabled,
      },
      'locale': locale.languageCode,
      'playback': {
        // Device-specific decoder/picture tuning is intentionally not copied.
        'seekStepSeconds': defaults.seekStepSeconds,
        'subtitleFont': defaults.subtitleFont,
      },
    };
  }

  static String _string(Object? value, {int limit = 2048}) {
    if (value is! String || value.length > limit ||
        RegExp(r'[\x00-\x1f]').hasMatch(value)) {
      throw const FormatException('Invalid configuration');
    }
    return value;
  }

  Future<int> apply(Map<String, Object?> data) async {
    try {
      return await _apply(data);
    } on DeviceSetupFailure {
      rethrow;
    } on FormatException {
      throw const DeviceSetupFailure('setup-invalid-payload');
    } on TypeError {
      throw const DeviceSetupFailure('setup-invalid-payload');
    } catch (_) {
      throw const DeviceSetupFailure('setup-storage-read');
    }
  }

  Future<int> _apply(Map<String, Object?> data) async {
    if (data['version'] != 1 || data['provider'] is! Map ||
        data['cloud'] is! Map || data['metadata'] is! Map ||
        data['playback'] is! Map) {
      throw const FormatException('Invalid configuration version');
    }
    final raw = data['provider'] as Map;
    final provider = ProviderProfile(
      id: _string(raw['id'], limit: 128),
      label: _string(raw['label'], limit: 128),
      host: _string(raw['host'], limit: 253),
      port: raw['port'] as int,
      username: _string(raw['username']),
      password: _string(raw['password']),
      maxConnections: raw['maxConnections'] as int,
    );
    if (!provider.isComplete || provider.id.isEmpty ||
        provider.port < 1 || provider.port > 65535 ||
        provider.maxConnections < 1 || provider.maxConnections > 100 ||
        !RegExp(r'^[a-zA-Z0-9.-]+$').hasMatch(provider.host)) {
      throw const FormatException('Invalid provider');
    }
    final c = data['cloud'] as Map;
    final config = CloudLibraryConfig(_string(c['endpoint']), _string(c['token'], limit: 256));
    final m = data['metadata'] as Map;
    final meta = MetadataSettings(
      tmdbApiKey: _string(m['tmdbApiKey']),
      omdbApiKey: _string(m['omdbApiKey']),
      enabled: m['enabled'] as bool,
    );
    final localeCode = _string(data['locale'], limit: 10);
    final locale = supportedAppLocales.map((e) => e.$1)
        .where((e) => e.languageCode == localeCode).firstOrNull;
    if (locale == null) throw const FormatException('Unsupported language');
    final oldProfiles = await providers.loadProfiles();
    final oldActive = await providers.activeProfileId();
    final oldMeta = await metadata.load();
    final (_, oldLocale) = await ui.load();
    final oldDefaults = await ui.loadPlaybackDefaults();
    final importedDefaults = PlaybackDefaults.fromJson(data['playback']);
    final nextDefaults = oldDefaults.copyWith(
      seekStepSeconds: importedDefaults.seekStepSeconds,
      subtitleFont: importedDefaults.subtitleFont,
    );

    // Verify the cloud connection before committing any other settings.
    final previousCloud = await cloud.config();
    final int verified;
    try {
      verified = await cloud.verifyConnection(config);
    } on CloudConnectionException catch (error) {
      // The TV user approved this transfer. Keep the read-only credentials in
      // protected storage for retry, without promoting an unverified library.
      var saved = false;
      try {
        await cloud.rememberPending(config);
        saved = true;
      } catch (_) {}
      throw DeviceSetupFailure('cloud-${error.reason.name}-${saved ? "pending" : "unsaved"}');
    }
    var stage = 'provider';
    try {
      await providers.saveProfile(provider);
      final readBack = await providers.load();
      if (readBack.host != provider.host || readBack.port != provider.port ||
          readBack.username != provider.username || readBack.password != provider.password ||
          readBack.maxConnections != provider.maxConnections) {
        throw StateError('Provider not persisted');
      }
      stage = 'metadata';
      await metadata.save(meta);
      stage = 'locale';
      await ui.saveLocale(locale);
      stage = 'playback';
      await ui.savePlaybackDefaults(nextDefaults);
      stage = 'cloud';
      await cloud.saveVerifiedConnection(config);
      try { await cloud.clearPending(); } catch (_) {}
      return verified;
    } catch (_) {
      // Best-effort rollback of each independently stored setting.
      try { await providers.replaceProfiles(oldProfiles, activeProfileId: oldActive); } catch (_) {}
      try { await metadata.save(oldMeta); } catch (_) {}
      try { await ui.saveLocale(oldLocale); } catch (_) {}
      try { await ui.savePlaybackDefaults(oldDefaults); } catch (_) {}
      try {
        if (previousCloud == null) {
          await cloud.disconnect();
        } else {
          await cloud.saveVerifiedConnection(previousCloud);
        }
      } catch (_) {}
      try { await cloud.rememberPending(config); } catch (_) {}
      throw DeviceSetupFailure('setup-storage-$stage');
    }
  }
}

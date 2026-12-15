import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('TV dependency profiles remove media_kit and native-only sources', () {
    for (final platform in ['tizen', 'webos']) {
      final work = Directory.systemTemp.createTempSync('zanzibarr-profile');
      try {
        File('pubspec.yaml').copySync('${work.path}/pubspec.yaml');
        final result = Process.runSync('python3', [
          'tools/configure_tv_pubspec.py',
          work.path,
          platform,
        ]);
        expect(result.exitCode, 0, reason: '${result.stderr}');
        final configured = File('${work.path}/pubspec.yaml').readAsStringSync();
        expect(configured, isNot(contains('media_kit:')));
        expect(configured, isNot(contains('media_kit_video:')));
        expect(configured, isNot(contains('vendor/media_kit_video')));
        expect(configured, contains('video_player_$platform'));
        if (platform == 'tizen') {
          expect(
            configured,
            contains(
              'flutter_secure_storage_tizen:\n    path: vendor/flutter_secure_storage_tizen',
            ),
          );
          expect(
            File(
              'vendor/flutter_secure_storage_tizen/pubspec.yaml',
            ).existsSync(),
            isTrue,
          );
        }
        for (final native in [
          'lib/main.dart',
          'lib/player/player_screen.dart',
          'lib/player/advanced_playback_controller.dart',
          'lib/player/gyuni_player_controls.dart',
          'lib/player/local_video_player.dart',
          'lib/player/subtitle_controls_overlay.dart',
        ]) {
          expect(File('${work.path}/$native').existsSync(), isFalse);
        }
      } finally {
        work.deleteSync(recursive: true);
      }
    }
  });

  test('Tizen manifests request required privileges for both API lines', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final appVersion = RegExp(
      r'^version: ([0-9.]+)\+',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1)!;
    for (final path in [
      'tizen/tizen-manifest.xml',
      'tizen/tizen-manifest-10.0.xml',
    ]) {
      final manifest = File(path).readAsStringSync();
      expect(manifest, contains('version="$appVersion"'));
      expect(manifest, contains('com.zanzibarr.zanzibarr'));
      expect(manifest, contains('http://tizen.org/privilege/internet'));
      expect(manifest, contains('http://tizen.org/privilege/mediastorage'));
      expect(manifest, contains('http://tizen.org/privilege/externalstorage'));
      expect(manifest, contains('<label>Zanzibarr</label>'));
      expect(
        manifest,
        contains(
          '<metadata key="http://tizen.org/metadata/flutter_tizen/enable_impeller" value="false"/>',
        ),
      );
    }
    expect(
      File('tizen/tizen-manifest.xml').readAsStringSync(),
      contains('api-version="6.0"'),
    );
    expect(
      File('tizen/tizen-manifest-10.0.xml').readAsStringSync(),
      contains('api-version="10.0"'),
    );
  });

  test('Tizen launch keeps synchronous FFI off the app-framework thread', () {
    final source = File('tizen/App.cs').readAsStringSync();
    final policy = source.indexOf(
      'UIThreadPolicy = FlutterUIThreadPolicy.RunOnSeparateThread;',
    );
    final baseCreate = source.indexOf('base.OnCreate();');
    expect(policy, greaterThanOrEqualTo(0));
    expect(baseCreate, greaterThan(policy));
  });

  test('Tizen CI supports an explicit platform-thread diagnostic build', () {
    final build = File('tools/build_tizen.sh').readAsStringSync();
    expect(build, contains('ZANZIBARR_TIZEN_UI_THREAD_POLICY'));
    expect(build, contains('UI_THREAD_ENUM=Separate'));
    expect(build, contains('UI_THREAD_ENUM=Platform'));
    expect(build, contains('ZANZIBARR_BUILD_LABEL'));
    final workflow = File('.github/workflows/tv-build.yml').readAsStringSync();
    expect(workflow, contains('tizen_ui_thread:'));
    expect(workflow, contains('default: separate'));
    expect(workflow, contains('ZANZIBARR_TIZEN_UI_THREAD_POLICY'));
    expect(workflow, contains('59570348ff13a4ecf664cc63f160fb561a03fef1'));
  });

  test('Tizen secure storage creates its CKMC key lazily on first write', () {
    final source = File(
      'vendor/flutter_secure_storage_tizen/tizen/src/secure_storage.cc',
    ).readAsStringSync();
    expect(source, contains('SecureStorage::SecureStorage() {}'));
    final write = source.indexOf('bool SecureStorage::Write(');
    final create = source.indexOf('CreateAesKeyOnce();', write);
    final encrypt = source.indexOf('Encrypt(value);', write);
    expect(write, greaterThanOrEqualTo(0));
    expect(create, greaterThan(write));
    expect(encrypt, greaterThan(create));
    expect(
      source,
      contains('std::optional<std::string> SecureStorage::Decrypt'),
    );
    expect(source, contains('result != CKMC_ERROR_NONE'));
    expect(source, contains('if (value.has_value())'));
    expect(source, contains('Delete(key);'));
    expect(
      source,
      contains(
        'ckmc_save_data(key.c_str(), write_buffer, policy) == CKMC_ERROR_NONE',
      ),
    );
    final plugin = File(
      'vendor/flutter_secure_storage_tizen/tizen/src/flutter_secure_storage_tizen_plugin.cc',
    ).readAsStringSync();
    expect(plugin, contains('if (!storage_.Write(key, value))'));
    expect(plugin, contains('"write_failed"'));
  });

  test('webOS native player configuration enables the video plane', () {
    final info =
        jsonDecode(File('webos/meta/appinfo.json').readAsStringSync())
            as Map<String, Object?>;
    expect(info['id'], 'com.zanzibarr.zanzibarr');
    expect(info['title'], 'Zanzibarr');
    expect(info['type'], 'native');
    expect(info['transparent'], isTrue);
    // flutter_secure_storage_webos encrypts through the TV key manager; without
    // this ACG every read silently returns nothing (settings and TV pairing lost).
    expect(info['requiredACG'], contains('securitykey.operation'));
  });

  test('Rust webOS plugin is an FFI bundle with the correct library name', () {
    final pluginPubspec = File('rust_builder/pubspec.yaml').readAsStringSync();
    final cmake = File('rust_builder/webos/CMakeLists.txt').readAsStringSync();
    expect(pluginPubspec, contains('webos:\n        ffiPlugin: true'));
    expect(cmake, contains('rust_lib_zanzibarr_bundled_libraries'));
    expect(cmake, contains('lib/librust_lib_zanzibarr.so'));
    expect(cmake, contains('lib/libstdc++.so.6'));
  });

  test('TV build and preparation scripts have valid shell syntax', () {
    for (final script in [
      'tools/prepare_tv_workdir.sh',
      'tools/build_tizen.sh',
      'tools/build_webos.sh',
      'tools/verify_tv_package.sh',
    ]) {
      final result = Process.runSync('bash', ['-n', script]);
      expect(result.exitCode, 0, reason: '$script: ${result.stderr}');
    }
  });
}

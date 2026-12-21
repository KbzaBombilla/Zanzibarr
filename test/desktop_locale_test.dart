import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/settings/ui_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('desktop defaults to Spanish but respects saved language', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final store = UiPreferencesStore(defaultLocale: const Locale('es'));
    final controller = UiPreferencesController(store);
    addTearDown(controller.dispose);
    expect(controller.locale, const Locale('es'));
    await controller.load();
    expect(controller.locale, const Locale('es'));
    await controller.setLocale(const Locale('en'));
    await controller.load();
    expect(controller.locale, const Locale('en'));
    FlutterSecureStorage.setMockInitialValues({});
    expect((await UiPreferencesStore().load()).$2, const Locale('en'));
  });
}

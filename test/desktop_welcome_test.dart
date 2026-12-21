// Desktop welcome: «Configurar con el móvil» first, email/password optional.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/accounts/account_service.dart';
import 'package:zanzibarr/accounts/account_welcome_screen.dart';

import 'l10n_test_helper.dart';

void main() {
  testWidgets('desktop offers phone setup first and email as an alternative', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(l10nTestApp(AccountWelcomeScreen(
      service: AccountService(),
      tv: false,
      desktop: true,
      checking: false,
      connectionError: false,
      retry: () {},
    )));
    await tester.pump();
    expect(find.byKey(const ValueKey('desktop-setup-start')), findsOneWidget);
    expect(find.text('Set up with your phone'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing); // no email/password yet

    await tester.tap(find.text('Use email and password'));
    await tester.pump();
    expect(find.byType(TextFormField), findsWidgets);
    await tester.tap(find.text('Set up with your phone'));
    await tester.pump();
    expect(find.byKey(const ValueKey('desktop-setup-start')), findsOneWidget);
  });

  testWidgets('phones keep the email form', (tester) async {
    await tester.pumpWidget(l10nTestApp(AccountWelcomeScreen(
      service: AccountService(),
      tv: false,
      desktop: false,
      checking: false,
      connectionError: false,
      retry: () {},
    )));
    await tester.pump();
    expect(find.byKey(const ValueKey('desktop-setup-start')), findsNothing);
    expect(find.byType(TextFormField), findsWidgets);
  });
}

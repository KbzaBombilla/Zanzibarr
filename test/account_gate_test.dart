import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/accounts/account_gate.dart';
import 'package:zanzibarr/accounts/account_service.dart';

class FakeAccounts extends AccountService {
  AccountSession? current;
  bool unavailable = false, revoked = false, registered = false, pairApproved = false;
  String? pairDevice;
  final account = AccountSession(Uri.parse('https://accounts.example'), 'a' * 64, 'session');
  @override
  Future<AccountSession?> session() async => current;
  @override
  Future<String> configuredEndpoint() async => 'https://accounts.example';
  @override
  Future<Map<String,dynamic>> me(AccountSession session) async {
    if (revoked) throw const AccountRequestException(401);
    if (unavailable) throw const AccountRequestException(503);
    return {'profiles':[{'id':'profile','name':'Test'}]};
  }
  @override
  Future<AccountProfile?> activeProfile() async => current == null ? null : AccountProfile(current!, 'profile');
  @override
  Future<AccountSession> login(String endpoint, String email, String password, String device) async {
    current = account;
    AccountService.changes.value++;
    return account;
  }
  @override
  Future<void> register(String endpoint,String email,String password,String profile) async {
    registered = true;
  }
  @override
  Future<void> forgetLocalSession(AccountSession rejected) async {
    current = null;
    AccountService.changes.value++;
  }
  @override
  Future<Map<String,dynamic>> startPair(String endpoint,String device) async {
    pairDevice = device;
    return {'code':'123456','deviceToken':'a' * 64};
  }
  @override
  Future<AccountSession?> pollPair(String endpoint,String token) async {
    if (!pairApproved) return null;
    current = account;
    AccountService.changes.value++;
    return account;
  }
}

Widget gate(FakeAccounts service,{bool tv=false,bool desktop=false}) => MaterialApp(
  home: AccountGate(service: service, tv: tv, desktop: desktop,
    child: const Scaffold(body: Text('PRIVATE CATALOG'))),
);

void main() {
  testWidgets('catalog is not mounted without an account; login unlocks; logout locks', (tester) async {
    final service = FakeAccounts();
    await tester.pumpWidget(gate(service));
    await tester.pumpAndSettle();
    expect(find.text('PRIVATE CATALOG'), findsNothing);
    final fields = find.byType(TextFormField);
    await tester.ensureVisible(fields.at(0));
    await tester.enterText(fields.at(0),'test@example.com');
    await tester.ensureVisible(fields.at(1));
    await tester.enterText(fields.at(1),'synthetic password 123');
    final button = find.widgetWithText(FilledButton,'Sign in');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('PRIVATE CATALOG'), findsOneWidget);
    expect(AccountGate.accessGranted, isTrue);
    service.current = null;
    AccountService.changes.value++;
    await tester.pumpAndSettle();
    expect(find.text('PRIVATE CATALOG'), findsNothing);
    expect(AccountGate.accessGranted,isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('saved session must be verified; retry then revocation', (tester) async {
    final service = FakeAccounts()..unavailable = true;
    service.current = service.account;
    await tester.pumpWidget(gate(service));
    await tester.pumpAndSettle();
    expect(find.text('PRIVATE CATALOG'), findsNothing);
    expect(find.text('Retry'),findsOneWidget);
    service.unavailable = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('PRIVATE CATALOG'), findsOneWidget);
    service.revoked=true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('PRIVATE CATALOG'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('registration pending does not grant catalog access', (tester) async {
    final service=FakeAccounts();
    await tester.pumpWidget(gate(service));
    await tester.pumpAndSettle();
    final register=find.text('Don’t have an account? Register');
    await tester.ensureVisible(register);
    await tester.tap(register);
    await tester.pumpAndSettle();
    final fields=find.byType(TextFormField);
    await tester.ensureVisible(fields.at(0));
    await tester.enterText(fields.at(0),'Test');
    await tester.ensureVisible(fields.at(1));
    await tester.enterText(fields.at(1),'test@example.com');
    await tester.ensureVisible(fields.at(2));
    await tester.enterText(fields.at(2),'synthetic password 123');
    final button=find.text('Request account');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(service.registered,isTrue);
    expect(find.text('Request sent'),findsOneWidget);
    expect(find.text('PRIVATE CATALOG'),findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('desktop exposes both login modes and waits for phone approval', (tester) async {
    final service = FakeAccounts();
    await tester.pumpWidget(gate(service, desktop: true));
    await tester.pumpAndSettle();
    expect(find.text('Sign in with your phone'), findsOneWidget);
    expect(find.text('PRIVATE CATALOG'), findsNothing);
    final email = find.text('Sign in with email');
    await tester.ensureVisible(email);
    await tester.tap(email);
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNWidgets(2));
    final link = find.text('Link from phone');
    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pumpAndSettle();
    final generate = find.text('Generate code');
    await tester.ensureVisible(generate);
    await tester.tap(generate);
    await tester.pumpAndSettle();
    expect(find.text('123 456'), findsOneWidget);
    expect(service.pairDevice, 'Marea Desktop');
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('PRIVATE CATALOG'), findsNothing);
    service.pairApproved = true;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('PRIVATE CATALOG'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('TV shows pairing code without password fields', (tester) async {
    final service=FakeAccounts();
    await tester.pumpWidget(gate(service,tv:true));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField),findsNothing);
    final button=find.text('Generate code');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('123 456'),findsOneWidget);
    expect(find.text('PRIVATE CATALOG'),findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}

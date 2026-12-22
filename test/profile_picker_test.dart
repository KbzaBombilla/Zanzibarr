import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zanzibarr/accounts/account_gate.dart';
import 'package:zanzibarr/accounts/account_service.dart';
import 'package:zanzibarr/accounts/profile_picker_screen.dart';
import 'package:zanzibarr/theme/holiday_effects.dart';
import 'account_gate_test.dart' show FakeAccounts;

class FamilyAccounts extends FakeAccounts {
  String active = 'one';
  bool rejectChoice = false;
  final profiles = <Map<String,String>>[
    {'id':'one','name':'Juan'},
    {'id':'two','name':'Pareja'},
  ];
  @override
  Future<Map<String,dynamic>> me(AccountSession session) async {
    if (revoked) throw const AccountRequestException(401);
    if (unavailable) throw const AccountRequestException(503);
    return {'profiles': profiles};
  }
  @override
  Future<AccountProfile?> activeProfile() async =>
      current == null ? null : AccountProfile(current!,active);
  @override
  Future<void> selectProfile(AccountSession session,String id) async {
    if (rejectChoice) throw const AccountRequestException(503);
    if (!profiles.any((p)=>p['id']==id)) throw const AccountRequestException(404);
    active=id;
    AccountService.changes.value++;
  }
  @override
  Future<void> createProfile(AccountSession session,String name) async {
    profiles.add({'id':'new','name':name});
  }
}

Widget familyGate(FamilyAccounts service) => MaterialApp(home: AccountGate(
  service: service, showProfilePicker:true,
  child: Builder(builder:(context)=>Scaffold(body:Column(children:[
    Text('CATALOG ${service.active}'),
    TextButton(onPressed:ProfilePickerAccess.maybeOf(context),child:const Text('Switch')),
  ]))),
));

void main() {
  setUp(()=>HolidayEffects.mode.value=HolidayMode.off);
  tearDown(()=>HolidayEffects.mode.value=null);
  testWidgets('cold launch requires explicit selection, even with saved active profile', (tester) async {
    final s=FamilyAccounts(); s.current=s.account;
    await tester.pumpWidget(familyGate(s)); await tester.pumpAndSettle();
    expect(find.text('Who is watching?'),findsOneWidget);
    expect(find.text('CATALOG one'),findsNothing);
    expect(AccountGate.accessGranted,isFalse);
    await tester.tap(find.byKey(const ValueKey('profile-one'))); await tester.pumpAndSettle();
    expect(find.text('CATALOG one'),findsOneWidget);
    expect(AccountGate.accessGranted,isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(familyGate(s)); await tester.pumpAndSettle();
    expect(find.text('Who is watching?'),findsOneWidget);
    expect(find.text('CATALOG one'),findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('switching remounts catalog and explicit profile, not a guest', (tester) async {
    final s=FamilyAccounts(); s.current=s.account;
    await tester.pumpWidget(familyGate(s)); await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-one'))); await tester.pumpAndSettle();
    await tester.tap(find.text('Switch')); await tester.pumpAndSettle();
    expect(find.text('CATALOG one'),findsNothing);
    await tester.tap(find.byKey(const ValueKey('profile-two'))); await tester.pumpAndSettle();
    expect(find.text('CATALOG two'),findsOneWidget);
    expect(find.text('CATALOG one'),findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('CATALOG two'),findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('new profile requires choosing after creation; failure never opens library', (tester) async {
    final s=FamilyAccounts(); s.current=s.account;
    await tester.pumpWidget(familyGate(s)); await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-profile'))); await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField),'Invitado');
    await tester.tap(find.text('Create profile')); await tester.pumpAndSettle();
    expect(find.text('Invitado'),findsOneWidget);
    expect(AccountGate.accessGranted,isFalse);
    s.rejectChoice=true;
    await tester.tap(find.byKey(const ValueKey('profile-new'))); await tester.pumpAndSettle();
    expect(find.text('CATALOG new'),findsNothing);
    expect(AccountGate.accessGranted,isFalse);
    s.rejectChoice=false;
    await tester.tap(find.byKey(const ValueKey('profile-new'))); await tester.pumpAndSettle();
    expect(find.text('CATALOG new'),findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('only one profile still needs explicit choice, revocation locks picker', (tester) async {
    final s=FamilyAccounts(); s.current=s.account; s.profiles.removeLast();
    await tester.pumpWidget(familyGate(s)); await tester.pumpAndSettle();
    expect(find.text('Who is watching?'),findsOneWidget);
    s.revoked=true;
    await tester.tap(find.text('Use another account')); await tester.pumpAndSettle();
    expect(find.text('CATALOG one'),findsNothing);
    expect(AccountGate.accessGranted,isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}

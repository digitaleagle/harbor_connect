import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lbc_harbor_connect/config/app_router.dart';
import 'package:lbc_harbor_connect/models/services_setup.dart';
import 'package:lbc_harbor_connect/models/user_profile.dart';
import 'package:lbc_harbor_connect/screens/people_screens.dart';
import 'package:lbc_harbor_connect/services/database_service.dart';

UserProfile _user(String uid, String name) => UserProfile(
      uid: uid,
      email: '$uid@example.com',
      displayName: name,
      photoUrl: '',
      createdAt: DateTime(2026),
    );

class _FakeDatabase implements DatabaseService {
  final List<UserProfile> users;
  final List<Member> members;
  final bool denyUsers;
  final _changes = StreamController<void>.broadcast();

  _FakeDatabase({required this.users, required this.members, this.denyUsers = false});

  @override
  Stream<List<UserProfile>> getUsers() =>
      denyUsers ? Stream.error(Exception('permission-denied')) : Stream.value(users);

  @override
  Stream<List<Member>> getMembers() async* {
    yield [...members];
    yield* _changes.stream.map((_) => [...members]);
  }

  @override
  Future<void> saveMember(Member member) async {
    members.removeWhere((m) => m.guid == member.guid);
    members.add(member);
    _changes.add(null);
  }

  @override
  Stream<List<Role>> getRoles() => Stream.value([]);
  @override
  Stream<List<Position>> getPositions() => Stream.value([]);
  @override
  Stream<List<ServiceType>> getServiceTypes() => Stream.value([]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuth extends AuthNotifier {
  @override
  HarborUser? build() => null;
}

/// Runs the app's own routes, minus the login check.
Future<GoRouter> _pumpApp(WidgetTester tester, _FakeDatabase database) async {
  final container = ProviderContainer(overrides: [
    databaseServiceProvider.overrideWithValue(database),
    authProvider.overrideWith(_FakeAuth.new),
  ]);
  addTearDown(container.dispose);
  final routes = container.read(routerProvider).configuration.routes;
  final router = GoRouter(routes: routes);
  addTearDown(router.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return router;
}

void main() {
  final ann = Member(guid: 'm1', firstName: 'Ann', lastName: 'Lee', userUid: 'u1');
  final bob = Member(
    guid: 'm2',
    firstName: 'Bob',
    lastName: 'Ray',
    cellPhone: '555',
    roleGuids: ['r1'],
    active: false,
  );

  test('guesses the first and last name', () {
    expect(_user('u', 'Mary Ann Lee').nameParts, ('Mary Ann', 'Lee'));
    expect(_user('u', 'Cher').nameParts, ('Cher', ''));
    expect(_user('u', 'New User').nameParts, ('', ''));
    expect(_user('u', '').nameParts, ('', ''));
  });

  testWidgets('no message when everyone is linked', (tester) async {
    await _pumpApp(tester, _FakeDatabase(users: [_user('u1', 'Ann Lee')], members: [ann]));
    expect(find.textContaining('not linked'), findsNothing);
  });

  testWidgets('no message when the users can not be read', (tester) async {
    await _pumpApp(tester, _FakeDatabase(users: [], members: [ann], denyUsers: true));
    expect(find.textContaining('not linked'), findsNothing);
    expect(find.text('Schedule Service'), findsOneWidget);
  });

  testWidgets('links a new user to an existing member', (tester) async {
    final database = _FakeDatabase(
      users: [_user('u1', 'Ann Lee'), _user('u2', 'Bobby R')],
      members: [ann, bob],
    );
    await _pumpApp(tester, database);

    await tester.tap(find.text('Bobby R is not linked to a member'));
    await tester.pumpAndSettle();
    expect(find.text('Ann Lee'), findsNothing); // Already has a login
    await tester.tap(find.text('Bob Ray'));
    await tester.pumpAndSettle();
    expect(bob.userUid, isNull);
    await tester.tap(find.text('Link'));
    await tester.pumpAndSettle();

    final saved = database.members.singleWhere((m) => m.guid == 'm2');
    expect(saved.toJson(), {...bob.toJson(), 'userUid': 'u2'});
    // Back on the main screen, with the message gone
    expect(find.text('Schedule Service'), findsOneWidget);
    expect(find.textContaining('not linked'), findsNothing);
  });

  testWidgets('creates a member for one of several new users', (tester) async {
    final database = _FakeDatabase(
      users: [_user('u2', 'Bobby R'), _user('u3', 'Cy Young')],
      members: [ann],
    );
    await _pumpApp(tester, database);

    await tester.tap(find.text('2 users are not linked to a member'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cy Young'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create New Member'));
    await tester.pumpAndSettle();
    expect(find.text('u3'), findsOneWidget);
    await tester.ensureVisible(find.text('Save Member'));
    await tester.tap(find.text('Save Member'));
    await tester.pumpAndSettle();

    final saved = database.members.singleWhere((m) => m.userUid == 'u3');
    expect((saved.firstName, saved.lastName), ('Cy', 'Young'));
    // Back on the list, with only the other user left
    expect(find.text('Users Without a Member'), findsOneWidget);
    expect(find.text('Cy Young'), findsNothing);
    expect(find.text('Bobby R'), findsOneWidget);
  });

  testWidgets('the member screen lets you choose a user', (tester) async {
    final database = _FakeDatabase(
      users: [_user('u1', 'Annie'), _user('u2', 'Bobby R')],
      members: [ann, bob],
    );
    final router = await _pumpApp(tester, database);
    router.push('/people/details', extra: bob);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Choose a user'));
    await tester.pumpAndSettle();
    expect(find.textContaining('u2@example.com'), findsOneWidget);
    expect(find.textContaining('Already linked to Ann Lee'), findsOneWidget);

    await tester.tap(find.text('Annie')); // Taken, so nothing happens
    await tester.pumpAndSettle();
    expect(find.text('Choose a User'), findsOneWidget);

    await tester.tap(find.text('Bobby R'));
    await tester.pumpAndSettle();
    expect(find.byType(MemberDetailsScreen), findsOneWidget);
    expect(find.text('u2'), findsOneWidget);
  });
}

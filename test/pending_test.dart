import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lbc_harbor_connect/config/app_router.dart';
import 'package:lbc_harbor_connect/main.dart';
import 'package:lbc_harbor_connect/models/user_profile.dart';
import 'package:lbc_harbor_connect/services/database_service.dart';

class _FakeUser implements User {
  @override
  String get uid => 'u1';
  @override
  String? get email => 'new@example.com';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuth extends AuthNotifier {
  @override
  HarborUser? build() => HarborUser(firebaseUser: _FakeUser());
}

class _FakeDatabase implements DatabaseService {
  final linked = StreamController<bool>.broadcast();
  @override
  Stream<bool> isLinkedToMember(String uid) => linked.stream;
  @override
  Stream<List<UserProfile>> getUsers() => Stream.value([]);
  @override
  Stream<List<Member>> getMembers() => Stream.value([]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('hides the app until the user is linked to a member', (tester) async {
    final database = _FakeDatabase();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseServiceProvider.overrideWithValue(database),
        authProvider.overrideWith(_FakeAuth.new),
      ],
      child: const MyApp(),
    ));
    await tester.pump();
    // Neither the menu nor the message flashes by while checking
    expect(find.text('Schedule Service'), findsNothing);
    expect(find.textContaining('confirmed by'), findsNothing);

    database.linked.add(false);
    await tester.pumpAndSettle();
    expect(find.textContaining('confirmed by Stephen Phillips'), findsOneWidget);
    expect(find.text('Signed in as new@example.com'), findsOneWidget);
    expect(find.text('Logout'), findsOneWidget);
    expect(find.text('Schedule Service'), findsNothing);
    expect(find.text('Settings'), findsNothing);

    database.linked.add(true);
    await tester.pumpAndSettle();
    expect(find.text('Schedule Service'), findsOneWidget);
    expect(find.textContaining('confirmed by'), findsNothing);

    // A passing error leaves the app open
    database.linked.addError(Exception('offline'));
    await tester.pump();
    expect(find.text('Schedule Service'), findsOneWidget);
  });
}

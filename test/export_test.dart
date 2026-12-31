import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lbc_harbor_connect/screens/export_screen.dart';
import 'package:lbc_harbor_connect/services/database_service.dart';
import 'package:lbc_harbor_connect/services/export_service.dart';

const _data = <String, CollectionData>{
  'members': {
    'm1': {
      'guid': 'm1',
      'firstName': 'Walter',
      'lastName': 'Smithson',
      'cellPhone': '(217) 867-5309',
      'userUid': 'u1',
      'familyGuid': 'The Smithsons',
      'active': true,
    },
    'm2': {
      'guid': 'm2',
      'firstName': 'Bernice',
      'lastName': 'Smithson',
      'cellPhone': '217-867-5309',
      'userUid': null,
      'familyGuid': 'The Smithsons',
    },
    'm3': {'guid': 'm3', 'firstName': 'Gus', 'lastName': 'Okafor', 'cellPhone': null},
  },
  'users': {
    'u1': {'uid': 'u1', 'displayName': 'Walter S', 'email': 'walter@smithson.com', 'photoUrl': 'https://x/w.jpg'},
    'u2': {'uid': 'u2', 'displayName': 'Someone Else', 'email': 'else@smithson.com'},
  },
  'memberSecurity': {
    'u1': {'guid': 'm1', 'name': 'Walter Smithson', 'permissions': ['superuser']},
  },
  'teams': {
    't1': {'guid': 't1', 'name': 'Sound Team', 'notes': 'Call Walter at 217-867-5309'},
  },
  'services': {
    's1': {'guid': 's1', 'assignments': {'p1': 'm1'}},
  },
};

class _FakeDatabase implements DatabaseService {
  @override
  String get projectId => 'test';

  @override
  Future<CollectionData> getRawCollection(String name) async {
    if (name == 'users') throw Exception('permission denied');
    return _data[name] ?? {};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('obfuscating removes personal details and keeps the data linked', () {
    final export = DataExport(exportedAt: DateTime(2026), projectId: 'test', collections: _data);
    final text = export.toJsonText(obfuscate: true);
    for (final secret in [
      'Walter', 'Bernice', 'Smithson', 'Gus', 'Okafor', 'Someone', '5309', 'x/w.jpg', 'smithson',
    ]) {
      expect(text, isNot(contains(secret)));
    }

    final collections = jsonDecode(text)['collections'];
    final members = collections['members'];
    expect(members.keys, ['m1', 'm2', 'm3']);
    expect(members['m1']['lastName'], members['m2']['lastName']);
    expect(members['m1']['lastName'], isNot(members['m3']['lastName']));
    expect(members['m1']['cellPhone'], '555-555-0001');
    expect(members['m2']['cellPhone'], '555-555-0001');
    expect(members['m3']['cellPhone'], isNull);

    final fullName = '${members['m1']['firstName']} ${members['m1']['lastName']}';
    expect(collections['users']['u1']['displayName'], fullName);
    expect(collections['memberSecurity']['u1']['name'], fullName);
    expect(collections['users']['u2']['displayName'], isNot(fullName));
    expect(collections['teams']['t1']['name'], 'Sound Team');
    expect(collections['services'], _data['services']);
  });

  test('made-up names stay unique for a large membership', () {
    final members = {
      for (var i = 0; i < 300; i++) 'm$i': {'firstName': 'First$i', 'lastName': 'Last${i % 80}'},
    };
    final result = Obfuscator({'members': members}).run()['members']!;
    expect(result.values.map((m) => '${m['firstName']} ${m['lastName']}').toSet(), hasLength(300));
  });

  test('exports the original values, tagging Firestore types', () {
    final export = DataExport(exportedAt: DateTime(2026), projectId: 'test', collections: {
      ..._data,
      'other': {'o1': {'at': Timestamp(5, 6)}},
    });
    final collections = jsonDecode(export.toJsonText())['collections'];
    expect(collections['members'], _data['members']);
    expect(collections['other']['o1']['at'], {'__type__': 'timestamp', 'seconds': 5, 'nanoseconds': 6});
  });

  testWidgets('loads, reports skipped collections, obfuscates and copies', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'] as String;
      return null;
    });

    await tester.pumpWidget(ProviderScope(
      overrides: [databaseServiceProvider.overrideWithValue(_FakeDatabase())],
      child: const MaterialApp(home: ExportScreen()),
    ));
    await tester.pumpAndSettle();

    String shown() => tester.widget<TextField>(find.byType(TextField)).controller!.text;
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 1);
    expect(find.textContaining('users: Exception: permission denied'), findsOneWidget);
    expect(jsonDecode(shown())['skippedCollections'], ['users']);
    expect(shown(), contains('Walter'));

    await tester.tap(find.text('Obfuscate'));
    await tester.pump();
    expect(shown(), isNot(contains('Walter')));

    await tester.tap(find.text('Copy'));
    await tester.pump();
    expect(copied, shown());

    await tester.tap(find.text('Show Original'));
    await tester.pump();
    expect(shown(), contains('Walter'));
  });
}

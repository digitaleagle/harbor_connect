import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lbc_harbor_connect/screens/import_screen.dart';
import 'package:lbc_harbor_connect/screens/settings_screens.dart';
import 'package:lbc_harbor_connect/services/database_service.dart';
import 'package:lbc_harbor_connect/services/export_service.dart';
import 'package:lbc_harbor_connect/services/import_service.dart';

class _FakeDatabase implements DatabaseService {
  _FakeDatabase(this.projectId);

  @override
  final String projectId;
  final written = <String, CollectionData>{};

  @override
  bool get canImport => projectId == DatabaseService.importProjectId;

  @override
  DocumentReference<Map<String, dynamic>> documentAt(String path) => throw UnimplementedError();

  @override
  Future<void> writeRawDocuments(String collection, CollectionData docs) async {
    if (collection == 'roles') throw Exception('permission denied');
    written.putIfAbsent(collection, () => {}).addAll(docs);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DataImport _parse(String text) => DataImport.parse(
      text,
      allowedCollections: DatabaseService.exportCollections,
      toReference: (path) => 'ref:$path',
    );

String _exportText(Map<String, CollectionData> collections) =>
    DataExport(exportedAt: DateTime(2026), projectId: 'source', collections: collections).toJsonText();

Future<void> _pump(WidgetTester tester, DatabaseService database, Widget screen) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [databaseServiceProvider.overrideWithValue(database)],
    child: MaterialApp(home: screen),
  ));
}

void main() {
  test('an export reads back as the same data', () {
    final data = <String, CollectionData>{
      'members': {
        'm1': {
          'firstName': 'Walter',
          'cellPhone': null,
          'active': true,
          'roleGuids': ['r1'],
          'at': Timestamp(5, 6),
          'nested': {'place': const GeoPoint(1, 2.5)},
        },
      },
      'teams': {},
    };
    final result = _parse(_exportText(data));
    expect(result.collections, data);
    expect(result.sourceProjectId, 'source');
    expect(result.isObfuscated, isFalse);
  });

  test('rejects text that is not a complete, valid export', () {
    final good = _exportText({'members': {'m1': {'guid': 'm1'}}});
    for (final bad in [
      good.substring(0, good.length - 5),
      '[]',
      '{"collections": []}',
      '{"collections": {"unknown": {}}}',
      '{"collections": {"members": {"m1": "text"}}}',
      '{"collections": {"members": {"a/b": {}}}}',
      '{"collections": {"members": {"m1": {"at": {"__type__": "timestamp"}}}}}',
    ]) {
      expect(() => _parse(bad), throwsFormatException, reason: bad);
    }
  });

  test('writes in groups and carries on after a failure', () async {
    final data = _parse(_exportText({
      'members': {for (var i = 0; i < 5; i++) 'm$i': {'guid': 'm$i'}},
      'teams': {'t1': {'guid': 't1'}},
    }));
    final calls = <String>[];
    var lastProgress = 0;
    final result = await runImport(
      data: data,
      batchSize: 2,
      writeDocuments: (name, docs) async {
        calls.add('$name:${docs.length}');
        if (docs.containsKey('m2')) throw Exception('nope');
      },
      onProgress: (processed, _) {
        expect(processed, greaterThanOrEqualTo(lastProgress));
        lastProgress = processed;
      },
    );
    expect(calls, ['members:2', 'members:2', 'teams:1']);
    expect(result.written, 3);
    expect(result.failures['members'], contains('2 of 5 saved'));
    expect(lastProgress, 6);
  });

  testWidgets('imports only after confirming, and reports failures', (tester) async {
    final database = _FakeDatabase(DatabaseService.importProjectId);
    await _pump(tester, database, const ImportScreen());
    await tester.enterText(
      find.byType(TextField),
      _exportText({'members': {'m1': {'guid': 'm1'}}, 'roles': {'r1': {'guid': 'r1'}}}),
    );
    await tester.pump();

    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    expect(find.text('Import 2 records?'), findsOneWidget);
    expect(find.textContaining('not obfuscated'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(database.written, isEmpty);

    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Import').last);
    await tester.pumpAndSettle();
    expect(database.written, {'members': {'m1': {'guid': 'm1'}}});
    expect(find.text('1 of 2 records imported.'), findsOneWidget);
    expect(find.textContaining('roles: 0 of 1 saved. Exception: permission denied'), findsOneWidget);
  });

  testWidgets('production has no menu entry and no form', (tester) async {
    final production = _FakeDatabase('harbor-connect-prod');
    await _pump(tester, production, const SettingsHomePage());
    expect(find.text('Export Data'), findsOneWidget);
    expect(find.text('Import Data'), findsNothing);

    await _pump(tester, production, const ImportScreen());
    expect(find.textContaining('Importing is turned off here'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });
}

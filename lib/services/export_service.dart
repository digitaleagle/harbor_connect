import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Documents of one collection, keyed by document ID.
typedef CollectionData = Map<String, Map<String, dynamic>>;

class DataExport {
  final DateTime exportedAt;
  final String projectId;
  final Map<String, CollectionData> collections;
  final Map<String, String> failures; // Collections that could not be read, with the reason

  DataExport({
    required this.exportedAt,
    required this.projectId,
    required this.collections,
    this.failures = const {},
  });

  int get documentCount => collections.values.fold(0, (total, docs) => total + docs.length);

  String toJsonText({bool obfuscate = false}) {
    return const JsonEncoder.withIndent('  ').convert({
      'exportedAt': exportedAt.toUtc().toIso8601String(),
      'projectId': projectId,
      'obfuscated': obfuscate,
      if (failures.isNotEmpty) 'skippedCollections': failures.keys.toList(),
      'collections': _toJsonValue(obfuscate ? Obfuscator(collections).run() : collections),
    });
  }
}

/// Reads each collection in turn. [onProgress] is called before each one, and once more at the end.
/// A collection that can't be read (blocked by the security rules, for example) is recorded in
/// [DataExport.failures] and the rest are still exported.
Future<DataExport> loadExport({
  required List<String> collectionNames,
  required Future<CollectionData> Function(String name) readCollection,
  required String projectId,
  void Function(int completed, String? loading)? onProgress,
}) async {
  final collections = <String, CollectionData>{};
  final failures = <String, String>{};
  for (final (index, name) in collectionNames.indexed) {
    onProgress?.call(index, name);
    try {
      collections[name] = await readCollection(name);
    } catch (e) {
      failures[name] = e is FirebaseException ? (e.message ?? e.code) : '$e';
    }
  }
  onProgress?.call(collectionNames.length, null);
  return DataExport(
    exportedAt: DateTime.now(),
    projectId: projectId,
    collections: collections,
    failures: failures,
  );
}

/// Converts Firestore's own types, which JSON can't hold, into maps tagged with "__type__"
/// so that an import can turn them back.
dynamic _toJsonValue(dynamic value) {
  return switch (value) {
    Map() => value.map((key, v) => MapEntry('$key', _toJsonValue(v))),
    Iterable() => value.map(_toJsonValue).toList(),
    Timestamp() => {
        '__type__': 'timestamp',
        'seconds': value.seconds,
        'nanoseconds': value.nanoseconds,
      },
    GeoPoint() => {
        '__type__': 'geopoint',
        'latitude': value.latitude,
        'longitude': value.longitude,
      },
    DocumentReference() => {'__type__': 'reference', 'path': value.path},
    Blob() => {'__type__': 'bytes', 'base64': base64Encode(value.bytes)},
    null || bool() || num() || String() => value,
    _ => '$value',
  };
}

/// Replaces personal details with made-up ones, leaving IDs alone so the data still links up.
/// The same person gets the same made-up name everywhere, and relatives keep a shared last name.
class Obfuscator {
  static const _firstNames = [
    'Alder', 'Birch', 'Cedar', 'Clover', 'Coral', 'Daisy', 'Fern', 'Flint', 'Hazel', 'Heath',
    'Iris', 'Ivy', 'Jasper', 'Juniper', 'Laurel', 'Lily', 'Maple', 'Olive', 'Pearl', 'Reed',
    'Robin', 'Rowan', 'Sage', 'Violet', 'Willow',
  ];
  static const _lastNames = [
    'Anchor', 'Bay', 'Beacon', 'Bridge', 'Brook', 'Canyon', 'Cliff', 'Cove', 'Creek', 'Dune',
    'Field', 'Glen', 'Grove', 'Harbor', 'Hill', 'Island', 'Lagoon', 'Lake', 'Meadow', 'Reef',
    'Ridge', 'River', 'Shore', 'Summit', 'Valley',
  ];
  static final _uuid = RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$', caseSensitive: false);

  final Map<String, CollectionData> _collections;
  final _firstNameByPerson = <String, String>{};
  final _lastNameByPerson = <String, String>{};
  final _lastNameByOriginal = <String, String>{};
  final _personByUserUid = <String, String>{};
  final _phones = <String, String>{};
  final _emails = <String, String>{};
  final _families = <String, String>{};

  Obfuscator(this._collections);

  Map<String, CollectionData> run() {
    // Name the members first, so that login accounts can pick up the name of their member
    _collections['members']?.forEach((id, member) {
      _addPerson(id, '${member['lastName'] ?? ''}');
      final userUid = member['userUid'];
      if (userUid is String && userUid.isNotEmpty) _personByUserUid[userUid] = id;
    });
    return _collections.map(
      (name, docs) => MapEntry(
        name,
        docs.map((id, doc) => MapEntry(id, _scrubMap(name, _personFor(name, id), doc))),
      ),
    );
  }

  String _personFor(String collection, String id) {
    // These two are stored under the login's UID rather than the member's guid
    if (collection == 'users' || collection == 'memberSecurity') return _personByUserUid[id] ?? id;
    return id;
  }

  void _addPerson(String person, String originalLastName) {
    if (_firstNameByPerson.containsKey(person)) return;
    _firstNameByPerson[person] = _pick(_firstNames, _firstNameByPerson.length);
    // Someone without a known last name gets one of their own
    final key = originalLastName.trim().isEmpty ? 'id:$person' : originalLastName.trim().toLowerCase();
    _lastNameByPerson[person] =
        _lastNameByOriginal[key] ??= _pick(_lastNames, _lastNameByOriginal.length);
  }

  /// Adds a number once the list has been used up, so that names stay unique
  String _pick(List<String> names, int index) {
    final round = index ~/ names.length;
    final name = names[index % names.length];
    return round == 0 ? name : '$name${round + 1}';
  }

  Map<String, dynamic> _scrubMap(String collection, String person, Map<dynamic, dynamic> map) {
    return map.map((key, value) => MapEntry('$key', _scrub(collection, person, '$key', value)));
  }

  dynamic _scrub(String collection, String person, String key, dynamic value) {
    if (value is Map) return _scrubMap(collection, person, value);
    if (value is List) return value.map((v) => _scrub(collection, person, key, v)).toList();
    if (value == null || value is bool || (value is String && value.trim().isEmpty)) return value;

    final lowerKey = key.toLowerCase();
    if (lowerKey.contains('phone') || lowerKey.contains('mobile')) return _phone('$value');
    if (value is! String) return value;
    if (lowerKey.contains('email')) return _email(value);
    if (lowerKey == 'photourl') return '';
    // Free text that could mention anyone
    if (lowerKey == 'notes') return 'Notes removed';
    // This one is typed in by hand, so it may hold a family's name instead of an ID
    if (key == 'familyGuid' && !_uuid.hasMatch(value)) {
      return _families[value] ??= 'family-${_families.length + 1}';
    }

    final isFullName = key == 'displayName' || (collection == 'memberSecurity' && key == 'name');
    if (key != 'firstName' && key != 'lastName' && !isFullName) return value;
    _addPerson(person, '');
    if (key == 'firstName') return _firstNameByPerson[person];
    if (key == 'lastName') return _lastNameByPerson[person];
    return '${_firstNameByPerson[person]} ${_lastNameByPerson[person]}';
  }

  /// Area code 555 is not in use, so these can't reach a real person
  String _phone(String original) {
    final digits = original.replaceAll(RegExp(r'\D'), '');
    return _phones[digits.isEmpty ? original : digits] ??=
        '555-555-${(_phones.length + 1).toString().padLeft(4, '0')}';
  }

  String _email(String original) =>
      _emails[original.trim().toLowerCase()] ??= 'user${_emails.length + 1}@example.com';
}

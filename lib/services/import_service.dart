import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'export_service.dart';

/// The contents of an export file, checked and ready to write.
class DataImport {
  final String? sourceProjectId;
  final bool isObfuscated;
  final Map<String, CollectionData> collections;

  DataImport({
    required this.sourceProjectId,
    required this.isObfuscated,
    required this.collections,
  });

  int get documentCount => collections.values.fold(0, (total, docs) => total + docs.length);

  /// Reads the text made by the export screen. The whole file is checked before anything is
  /// written. Throws a [FormatException] with a readable message if there is a problem.
  factory DataImport.parse(
    String text, {
    required List<String> allowedCollections,
    required Object Function(String path) toReference,
  }) {
    final dynamic json;
    try {
      json = jsonDecode(text);
    } on FormatException catch (e) {
      throw FormatException('This is not valid JSON. It may have been cut off. (${e.message})');
    }
    if (json is! Map<String, dynamic> || json['collections'] is! Map<String, dynamic>) {
      throw const FormatException('This does not look like a Harbor Connect export.');
    }

    final collections = <String, CollectionData>{};
    for (final MapEntry(key: name, value: docs) in (json['collections'] as Map<String, dynamic>).entries) {
      if (!allowedCollections.contains(name)) {
        throw FormatException('"$name" is not a collection this app uses.');
      }
      if (docs is! Map<String, dynamic>) {
        throw FormatException('"$name" does not hold a set of records.');
      }
      collections[name] = {
        for (final MapEntry(key: id, value: doc) in docs.entries)
          id: _readDocument(name, id, doc, toReference),
      };
    }

    final projectId = json['projectId'];
    return DataImport(
      sourceProjectId: projectId is String ? projectId : null,
      isObfuscated: json['obfuscated'] == true,
      collections: collections,
    );
  }
}

Map<String, dynamic> _readDocument(
  String collection,
  String id,
  dynamic doc,
  Object Function(String path) toReference,
) {
  if (id.isEmpty || id.contains('/') || doc is! Map<String, dynamic>) {
    throw FormatException('Record "$id" in "$collection" is not valid.');
  }
  try {
    return doc.map((key, value) => MapEntry(key, _fromJsonValue(value, toReference)));
  } catch (e) {
    throw FormatException('Record "$id" in "$collection" could not be read: $e');
  }
}

/// Reverses the "__type__" tags that the export uses for Firestore's own types
dynamic _fromJsonValue(dynamic value, Object Function(String path) toReference) {
  if (value is List) return value.map((v) => _fromJsonValue(v, toReference)).toList();
  if (value is! Map<String, dynamic>) return value;
  return switch (value['__type__']) {
    'timestamp' => Timestamp(value['seconds'] as int, value['nanoseconds'] as int),
    'geopoint' => GeoPoint(
        (value['latitude'] as num).toDouble(),
        (value['longitude'] as num).toDouble(),
      ),
    'bytes' => Blob(base64Decode(value['base64'] as String)),
    'reference' => toReference(value['path'] as String),
    _ => value.map((key, v) => MapEntry(key, _fromJsonValue(v, toReference))),
  };
}

class ImportResult {
  final int written;
  final Map<String, String> failures; // Collections that did not fully import, with the reason

  ImportResult({required this.written, required this.failures});
}

/// Writes everything in [data], in groups small enough for Firestore. If a group fails, the rest of
/// that collection is skipped and the import moves on to the next one.
Future<ImportResult> runImport({
  required DataImport data,
  required Future<void> Function(String collection, CollectionData docs) writeDocuments,
  void Function(int processed, String collection)? onProgress,
  int batchSize = 200,
}) async {
  var written = 0;
  var processed = 0;
  final failures = <String, String>{};
  for (final MapEntry(key: name, value: docs) in data.collections.entries) {
    final entries = docs.entries.toList();
    onProgress?.call(processed, name);
    for (var start = 0; start < entries.length; start += batchSize) {
      final group = entries.sublist(start, min(start + batchSize, entries.length));
      try {
        await writeDocuments(name, Map.fromEntries(group));
      } catch (e) {
        final reason = e is FirebaseException ? (e.message ?? e.code) : '$e';
        failures[name] = '$start of ${entries.length} saved. $reason';
        break;
      }
      written += group.length;
      onProgress?.call(processed + start + group.length, name);
    }
    processed += entries.length;
    onProgress?.call(processed, name);
  }
  return ImportResult(written: written, failures: failures);
}

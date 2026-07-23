import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

/// Plain-HTTPS fallback for reading Firestore data on networks where the
/// native gRPC SDK gets stuck believing it is permanently offline.
///
/// On some Android devices/networks the Firestore SDK's persistent gRPC
/// channel repeatedly fails ("Channel shutdownNow invoked" / "Could not
/// reach Cloud Firestore backend"), and once that happens `.get()` /
/// `.snapshots()` calls stop hitting the network at all — they silently
/// resolve from the (empty) local cache instead of throwing, so callers
/// have no error to react to. A plain HTTPS request to the same Firestore
/// database uses an ordinary short-lived connection instead of that
/// persistent channel, so it keeps working on networks the gRPC transport
/// can't use. Every service that reads Firestore should treat "native path
/// returned nothing" as a signal to retry once via this REST fallback
/// before trusting an empty/missing result.
class FirestoreRest {
  FirestoreRest(FirebaseFirestore db) : _projectId = db.app.options.projectId;

  final String _projectId;

  Uri _documentsUri(String path, [Map<String, String>? query]) {
    final cleanPath = path.isEmpty ? '' : '/$path';
    return Uri.https(
      'firestore.googleapis.com',
      '/v1/projects/$_projectId/databases/(default)/documents$cleanPath',
      query,
    );
  }

  Uri _runQueryUri() {
    return Uri.https(
      'firestore.googleapis.com',
      '/v1/projects/$_projectId/databases/(default)/documents:runQuery',
    );
  }

  /// Fetches every document in [collection] using small cursor-paginated
  /// pages (so each round trip stays fast even on a flaky connection).
  /// Returns plain decoded maps keyed by document id. Does not support
  /// server-side filtering — callers needing a `where` should filter the
  /// decoded results locally, or use [queryEquals] for small collections.
  Future<List<MapEntry<String, Map<String, dynamic>>>> fetchCollection(
    String collection, {
    int pageSize = 150,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final entries = <MapEntry<String, Map<String, dynamic>>>[];
    String? pageToken;
    do {
      final uri = _documentsUri(collection, {
        'pageSize': '$pageSize',
        if (pageToken != null && pageToken.isNotEmpty) 'pageToken': pageToken,
      });
      final response = await http.get(uri).timeout(timeout);
      if (response.statusCode != 200) {
        throw Exception('Firestore REST fetch failed (${response.statusCode})');
      }
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final docs = (body['documents'] as List?) ?? const [];
      for (final raw in docs) {
        final doc = raw as Map<String, dynamic>;
        final name = (doc['name'] as String?) ?? '';
        if (name.isEmpty) continue;
        final id = name.split('/').last;
        final fields = (doc['fields'] as Map<String, dynamic>?) ?? const {};
        entries.add(MapEntry(id, decodeFields(fields)));
      }
      pageToken = body['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);
    return entries;
  }

  /// Fetches a single document by path (e.g. `rates/current`,
  /// `meta/shop_settings`, `users/$id`). Returns null if it doesn't exist.
  Future<Map<String, dynamic>?> fetchDoc(
    String path, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final response = await http.get(_documentsUri(path)).timeout(timeout);
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw Exception('Firestore REST fetch failed (${response.statusCode})');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final fields = (body['fields'] as Map<String, dynamic>?) ?? const {};
    return decodeFields(fields);
  }

  /// Runs a simple equality-filter query (mirrors
  /// `collection.where(field, isEqualTo: value).limit(limit)`) via
  /// Firestore's structured-query REST endpoint. Intended for small
  /// lookups (e.g. finding a user by username) where paginating the whole
  /// collection would be wasteful.
  Future<List<MapEntry<String, Map<String, dynamic>>>> queryEquals({
    required String collection,
    required String field,
    required Object value,
    int limit = 1,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final payload = {
      'structuredQuery': {
        'from': [
          {'collectionId': collection},
        ],
        'where': {
          'fieldFilter': {
            'field': {'fieldPath': field},
            'op': 'EQUAL',
            'value': _encodeValue(value),
          },
        },
        'limit': limit,
      },
    };
    final response = await http
        .post(
          _runQueryUri(),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(timeout);
    if (response.statusCode != 200) {
      throw Exception('Firestore REST query failed (${response.statusCode})');
    }
    final results = jsonDecode(response.body) as List;
    final entries = <MapEntry<String, Map<String, dynamic>>>[];
    for (final raw in results) {
      final item = raw as Map<String, dynamic>;
      final doc = item['document'] as Map<String, dynamic>?;
      if (doc == null) continue;
      final name = (doc['name'] as String?) ?? '';
      if (name.isEmpty) continue;
      final id = name.split('/').last;
      final fields = (doc['fields'] as Map<String, dynamic>?) ?? const {};
      entries.add(MapEntry(id, decodeFields(fields)));
    }
    return entries;
  }

  Map<String, Object?> _encodeValue(Object value) {
    if (value is String) return {'stringValue': value};
    if (value is bool) return {'booleanValue': value};
    if (value is int) return {'integerValue': '$value'};
    if (value is double) return {'doubleValue': value};
    throw ArgumentError(
      'Unsupported REST query value type: ${value.runtimeType}',
    );
  }

  /// Decodes a Firestore REST "fields" map (each value wrapped as
  /// `{"stringValue": ...}` / `{"doubleValue": ...}` / etc.) into plain
  /// Dart values matching what the native SDK hands to `fromMap` factories.
  Map<String, dynamic> decodeFields(Map<String, dynamic> fields) {
    final result = <String, dynamic>{};
    fields.forEach((key, value) {
      result[key] = decodeValue(value as Map<String, dynamic>);
    });
    return result;
  }

  dynamic decodeValue(Map<String, dynamic> value) {
    if (value.containsKey('stringValue')) return value['stringValue'];
    if (value.containsKey('integerValue')) {
      return int.tryParse('${value['integerValue']}') ?? 0;
    }
    if (value.containsKey('doubleValue')) {
      return (value['doubleValue'] as num).toDouble();
    }
    if (value.containsKey('booleanValue')) {
      return value['booleanValue'] as bool;
    }
    if (value.containsKey('timestampValue')) return value['timestampValue'];
    if (value.containsKey('nullValue')) return null;
    if (value.containsKey('mapValue')) {
      final nested =
          (value['mapValue']['fields'] as Map<String, dynamic>?) ?? const {};
      return decodeFields(nested);
    }
    if (value.containsKey('arrayValue')) {
      final values = (value['arrayValue']['values'] as List?) ?? const [];
      return values
          .map((v) => decodeValue(v as Map<String, dynamic>))
          .toList();
    }
    return null;
  }
}

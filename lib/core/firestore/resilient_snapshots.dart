import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

/// Whether [error] is a transient Firestore failure worth retrying
/// (local cache pressure, brief quota/rate limits, network blips).
bool isRetryableFirestoreError(Object error) {
  if (error is! FirebaseException) return false;
  final code = error.code.toLowerCase();
  return code == 'resource-exhausted' ||
      code == 'unavailable' ||
      code == 'deadline-exceeded' ||
      code == 'cancelled' ||
      code == 'aborted';
}

Duration firestoreRetryDelay(int attempt) {
  final ms = math.min(30000, 400 * (1 << attempt.clamp(0, 6)));
  return Duration(milliseconds: ms);
}

/// Keeps a document snapshot stream alive across transient Firestore errors.
Stream<DocumentSnapshot<Map<String, dynamic>>> resilientDocSnapshots(
  DocumentReference<Map<String, dynamic>> ref,
) {
  return _resilientSnapshots(ref.snapshots);
}

/// Keeps a query snapshot stream alive across transient Firestore errors.
Stream<QuerySnapshot<Map<String, dynamic>>> resilientQuerySnapshots(
  Query<Map<String, dynamic>> query,
) {
  return _resilientSnapshots(query.snapshots);
}

Stream<T> _resilientSnapshots<T>(Stream<T> Function() open) async* {
  var attempt = 0;
  while (true) {
    try {
      await for (final event in open()) {
        attempt = 0;
        yield event;
      }
      return;
    } catch (error, stack) {
      if (!isRetryableFirestoreError(error) || attempt >= 10) {
        Error.throwWithStackTrace(error, stack);
      }
      await Future<void>.delayed(firestoreRetryDelay(attempt));
      attempt++;
    }
  }
}

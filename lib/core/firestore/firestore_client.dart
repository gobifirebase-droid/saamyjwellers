import 'package:cloud_firestore/cloud_firestore.dart';

/// Shared Firestore access for all repositories.
///
/// Repositories should take [FirebaseFirestore] via constructor for tests,
/// defaulting to [FirestoreClient.instance.db] in production.
class FirestoreClient {
  FirestoreClient._();

  static final FirestoreClient instance = FirestoreClient._();

  FirebaseFirestore get db => FirebaseFirestore.instance;
}

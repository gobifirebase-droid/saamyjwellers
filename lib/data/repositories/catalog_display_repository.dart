import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sj_app/core/firestore/firestore_client.dart';
import 'package:sj_app/core/firestore/firestore_paths.dart';
import 'package:sj_app/core/firestore/resilient_snapshots.dart';
import 'package:sj_app/data/models/catalog_display_settings.dart';

/// Firestore access for which product fields show on catalog cards
/// (`meta/catalog_display`).
class CatalogDisplayRepository {
  CatalogDisplayRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirestoreClient.instance.db;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> get _doc =>
      _db.collection(FirestorePaths.meta).doc(FirestorePaths.catalogDisplayDoc);

  Stream<CatalogDisplaySettings> watch() {
    return resilientDocSnapshots(_doc)
        .map((doc) => CatalogDisplaySettings.fromMap(doc.data()));
  }

  Future<CatalogDisplaySettings> get() async {
    final doc = await _doc.get();
    return CatalogDisplaySettings.fromMap(doc.data());
  }

  Future<void> save(CatalogDisplaySettings settings) async {
    await _doc.set(settings.toMap(), SetOptions(merge: true));
  }
}

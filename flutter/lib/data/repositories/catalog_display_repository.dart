import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sammy_jewellers/core/firestore/firestore_paths.dart';
import 'package:sammy_jewellers/data/models/catalog_display_settings.dart';

/// Firestore access for which product fields show on catalog cards
/// (`meta/catalog_display`).
class CatalogDisplayRepository {
  CatalogDisplayRepository({FirebaseFirestore? firestore}) : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> get _doc =>
      _db.collection(FirestorePaths.meta).doc(FirestorePaths.catalogDisplayDoc);

  Stream<CatalogDisplaySettings> watch() {
    return _doc.snapshots().map((doc) => CatalogDisplaySettings.fromMap(doc.data()));
  }

  Future<CatalogDisplaySettings> get() async {
    final doc = await _doc.get();
    return CatalogDisplaySettings.fromMap(doc.data());
  }

  Future<void> save(CatalogDisplaySettings settings) async {
    await _doc.set(settings.toMap(), SetOptions(merge: true));
  }
}

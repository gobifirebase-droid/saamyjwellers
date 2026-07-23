import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sammy_jewellers/core/firestore/firestore_paths.dart';
import 'package:sammy_jewellers/data/models/product_model.dart';
import 'package:sammy_jewellers/data/repositories/product_repository.dart';

/// Firestore access for live metal rates (`rates/current`) and their history.
class RateRepository {
  RateRepository({FirebaseFirestore? firestore, ProductRepository? productRepository})
      : _db = firestore ?? FirebaseFirestore.instance,
        _products = productRepository ?? ProductRepository(firestore: firestore);

  final FirebaseFirestore _db;
  final ProductRepository _products;

  DocumentReference<Map<String, dynamic>> get _currentRef =>
      _db.collection(FirestorePaths.rates).doc(FirestorePaths.currentRateDoc);

  CollectionReference<Map<String, dynamic>> get _historyRef =>
      _db.collection(FirestorePaths.rateHistory);

  Stream<MetalRates> watchRates() {
    return _currentRef.snapshots().map((doc) {
      final data = doc.data();
      return data == null ? MetalRates.defaults() : MetalRates.fromMap(data);
    });
  }

  Future<MetalRates> getRates() async {
    final doc = await _currentRef.get();
    final data = doc.data();
    return data == null ? MetalRates.defaults() : MetalRates.fromMap(data);
  }

  Future<void> ensureDefaultsExist() async {
    final doc = await _currentRef.get();
    if (doc.exists) return;
    final defaults = MetalRates.defaults();
    await _currentRef.set(defaults.toMap());
    await _historyRef.add({
      ...defaults.toMap(),
      'updatedBy': 'system',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Updates the live rate, appends a history entry, and recalculates every
  /// product's stored price from the new rate.
  Future<void> updateRates(MetalRates rates, {String? updatedBy}) async {
    final now = DateTime.now();
    final payload = {
      ...rates.toMap(),
      'updatedAt': now.toIso8601String(),
      if (updatedBy != null && updatedBy.trim().isNotEmpty) 'updatedBy': updatedBy.trim(),
    };

    await _currentRef.set(payload);
    await _historyRef.add({...payload, 'createdAt': FieldValue.serverTimestamp()});
    await _products.recalculateAllProductPrices(MetalRates.fromMap(payload));
  }

  Stream<List<MetalRatesHistoryEntry>> watchRateHistory({int limit = 50}) {
    return _historyRef.orderBy('updatedAt', descending: true).limit(limit).snapshots().map(
          (snap) => snap.docs.map((d) => MetalRatesHistoryEntry.fromMap(d.id, d.data())).toList(),
        );
  }
}

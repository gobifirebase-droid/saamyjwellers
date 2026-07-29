import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sj_app/core/firestore/firestore_client.dart';
import 'package:sj_app/core/firestore/firestore_paths.dart';
import 'package:sj_app/core/firestore/resilient_snapshots.dart';
import 'package:sj_app/data/models/product_model.dart';
import 'package:sj_app/data/models/soft_delete.dart';
import 'package:sj_app/data/repositories/product_repository.dart';

/// Firestore access for live metal rates (`rates/current`) and their history.
class RateRepository {
  RateRepository({
    FirebaseFirestore? firestore,
    ProductRepository? productRepository,
  })  : _db = firestore ?? FirestoreClient.instance.db,
        _products = productRepository ?? ProductRepository(firestore: firestore);

  final FirebaseFirestore _db;
  final ProductRepository _products;

  DocumentReference<Map<String, dynamic>> get _currentRef =>
      _db.collection(FirestorePaths.rates).doc(FirestorePaths.currentRateDoc);

  CollectionReference<Map<String, dynamic>> get _historyRef =>
      _db.collection(FirestorePaths.rateHistory);

  Stream<MetalRates> watchRates() {
    return resilientDocSnapshots(_currentRef).map((doc) {
      final data = doc.data();
      if (data == null) {
        throw StateError('Live metal rates are unavailable');
      }
      return MetalRates.fromMap(data);
    });
  }

  /// Loads live rates. Throws if `rates/current` is missing — never invents values.
  Future<MetalRates> getRates() async {
    final doc = await _currentRef.get();
    final data = doc.data();
    if (data == null) {
      throw StateError('Live metal rates are unavailable');
    }
    return MetalRates.fromMap(data);
  }

  /// Saves the live rate + history immediately, then recalculates stored
  /// product prices in the background (catalog already prices from live rates).
  Future<void> updateRates(MetalRates rates, {String? updatedBy}) async {
    final now = DateTime.now();
    final payload = {
      ...rates.toMap(),
      'updatedAt': now.toIso8601String(),
      if (updatedBy != null && updatedBy.trim().isNotEmpty) 'updatedBy': updatedBy.trim(),
    };

    await Future.wait([
      _currentRef.set(payload),
      _historyRef.add({...payload, 'createdAt': FieldValue.serverTimestamp()}),
    ]);

    final priced = MetalRates.fromMap(payload);
    unawaited(
      _products.recalculateAllProductPrices(priced).catchError((Object e, StackTrace st) {
        assert(() {
          // ignore: avoid_print
          print('Background product price recalculation failed: $e\n$st');
          return true;
        }());
        return 0;
      }),
    );
  }

  Stream<List<MetalRatesHistoryEntry>> watchRateHistory({
    int limit = 50,
    bool includeDeleted = false,
  }) {
    return resilientQuerySnapshots(
      _historyRef.orderBy('updatedAt', descending: true).limit(limit),
    ).map(
      (snap) {
        final list = snap.docs
            .map((d) => MetalRatesHistoryEntry.fromMap(d.id, d.data()))
            .where((e) => includeDeleted ? e.isDeleted : !e.isDeleted)
            .toList();
        return list;
      },
    );
  }

  Future<void> softDeleteHistoryEntry(String id) async {
    await _historyRef.doc(id).update(SoftDelete.markFields());
  }

  /// Soft-deletes every live history snapshot. Returns count moved to deleted.
  Future<int> softDeleteAllHistory() async {
    var n = 0;
    QueryDocumentSnapshot<Map<String, dynamic>>? cursor;
    while (true) {
      Query<Map<String, dynamic>> q = _historyRef.limit(400);
      if (cursor != null) {
        q = q.startAfterDocument(cursor);
      }
      final snap = await q.get();
      if (snap.docs.isEmpty) break;
      cursor = snap.docs.last;
      final batch = _db.batch();
      var batchCount = 0;
      for (final doc in snap.docs) {
        if (SoftDelete.parseDeletedAt(doc.data()['deletedAt']) != null) continue;
        batch.update(doc.reference, SoftDelete.markFields());
        batchCount++;
        n++;
      }
      if (batchCount > 0) await batch.commit();
      if (snap.docs.length < 400) break;
    }
    return n;
  }

  /// Permanently removes soft-deleted rate history docs.
  Future<int> permanentlyClearDeletedHistory() async {
    var n = 0;
    QueryDocumentSnapshot<Map<String, dynamic>>? cursor;
    while (true) {
      Query<Map<String, dynamic>> q = _historyRef.limit(400);
      if (cursor != null) {
        q = q.startAfterDocument(cursor);
      }
      final snap = await q.get();
      if (snap.docs.isEmpty) break;
      cursor = snap.docs.last;
      final batch = _db.batch();
      var batchCount = 0;
      for (final doc in snap.docs) {
        if (SoftDelete.parseDeletedAt(doc.data()['deletedAt']) == null) continue;
        batch.delete(doc.reference);
        batchCount++;
        n++;
      }
      if (batchCount > 0) await batch.commit();
      if (snap.docs.length < 400) break;
    }
    return n;
  }
}

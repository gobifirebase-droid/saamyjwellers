import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sj_app/core/firestore/firestore_client.dart';
import 'package:sj_app/core/firestore/firestore_paths.dart';
import 'package:sj_app/core/firestore/resilient_snapshots.dart';
import 'package:sj_app/data/models/shop_settings.dart';

/// Firestore access for the single shop-wide settings document
/// (`meta/shop_settings`): online/offline ordering mode and contact info.
class ShopSettingsRepository {
  ShopSettingsRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirestoreClient.instance.db;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> get _doc =>
      _db.collection(FirestorePaths.meta).doc(FirestorePaths.shopSettingsDoc);

  Stream<ShopSettings> watch() {
    return resilientDocSnapshots(_doc).map((doc) => ShopSettings.fromMap(doc.data()));
  }

  Future<ShopSettings> get() async {
    final doc = await _doc.get();
    return ShopSettings.fromMap(doc.data());
  }

  /// Persists settings. Returns as soon as the write is acknowledged or after a
  /// short timeout — Firestore often already applied locally before the server
  /// round-trip finishes (admin UI was waiting on that lag).
  Future<void> save(ShopSettings settings) async {
    final write = _doc.set(settings.toMap(), SetOptions(merge: true));
    unawaited(write.then((_) {}, onError: (_) {}));
    try {
      await write.timeout(const Duration(seconds: 3));
    } on TimeoutException {
      // Local/cache write usually already applied; stream watchers update UI.
    }
  }

  Future<void> setOnlineMode(bool online) async {
    final current = await get();
    await save(current.copyWith(onlineMode: online));
  }
}

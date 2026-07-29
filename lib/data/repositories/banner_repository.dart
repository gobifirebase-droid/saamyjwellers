import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sj_app/core/firestore/firestore_client.dart';
import 'package:sj_app/core/firestore/firestore_paths.dart';
import 'package:sj_app/core/firestore/resilient_snapshots.dart';
import 'package:sj_app/data/models/banner_model.dart';
import 'package:sj_app/data/models/product_model.dart';

/// Firestore access for the `banners` collection (home-screen carousel).
class BannerRepository {
  BannerRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirestoreClient.instance.db;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _banners =>
      _db.collection(FirestorePaths.banners);

  List<BannerModel> _sorted(Iterable<BannerModel> banners) =>
      banners.toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  Stream<List<BannerModel>> watchActiveBanners() {
    return resilientQuerySnapshots(_banners.where('active', isEqualTo: true)).map(
      (snap) => _sorted(snap.docs.map((d) => BannerModel.fromMap(d.id, d.data()))),
    );
  }

  Stream<List<BannerModel>> watchAllBanners() {
    return resilientQuerySnapshots(_banners).map(
      (snap) => _sorted(snap.docs.map((d) => BannerModel.fromMap(d.id, d.data()))),
    );
  }

  Future<String> createBanner(BannerModel banner) async {
    final ref = _banners.doc();
    await ref.set(banner.toMap());
    return ref.id;
  }

  Future<void> updateBanner(BannerModel banner) async {
    await _banners.doc(banner.id).set(banner.toMap());
  }

  Future<void> deleteBanner(String id) async {
    await _banners.doc(id).delete();
  }

  /// Distinct non-Normal banner types currently stored (for product dropdowns).
  Future<List<String>> fetchDistinctTypes() async {
    final snap = await _banners.get();
    final byKey = <String, String>{};
    for (final doc in snap.docs) {
      final type = ProductBannerType.normalize(
        doc.data()['type'] as String?,
        fallback: '',
      );
      if (type.isEmpty || ProductBannerType.isNormal(type)) continue;
      byKey.putIfAbsent(ProductBannerType.typeKey(type), () => type);
    }
    final list = byKey.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  /// True if another banner already uses this type (case-insensitive).
  Future<bool> isTypeTaken(String type, {String? excludingBannerId}) async {
    final want = ProductBannerType.typeKey(type);
    if (want.isEmpty) return false;
    final snap = await _banners.get();
    for (final doc in snap.docs) {
      if (excludingBannerId != null && doc.id == excludingBannerId) continue;
      final existing = ProductBannerType.typeKey(doc.data()['type'] as String?);
      if (existing == want) return true;
    }
    return false;
  }
}

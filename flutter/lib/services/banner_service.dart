import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/banner_model.dart';
import '../models/product_model.dart';

class BannerService {
  BannerService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  static const _banners = 'banners';

  Stream<List<BannerModel>> watchActiveBanners() {
    return _db
        .collection(_banners)
        .where('active', isEqualTo: true)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => BannerModel.fromMap(d.id, d.data()))
          .toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      return list;
    });
  }

  Stream<List<BannerModel>> watchAllBanners() {
    return _db.collection(_banners).snapshots().map((snap) {
      final list = snap.docs
          .map((d) => BannerModel.fromMap(d.id, d.data()))
          .toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      return list;
    });
  }

  Future<String> createBanner(BannerModel banner) async {
    final ref = _db.collection(_banners).doc();
    await ref.set(banner.toMap());
    return ref.id;
  }

  Future<void> updateBanner(BannerModel banner) async {
    await _db.collection(_banners).doc(banner.id).set(banner.toMap());
  }

  Future<void> deleteBanner(String id) async {
    await _db.collection(_banners).doc(id).delete();
  }

  Future<void> seedIfEmpty() async {
    final existing = await _db.collection(_banners).limit(1).get();
    if (existing.docs.isEmpty) {
      final batch = _db.batch();
      for (final banner in _seedBanners) {
        batch.set(_db.collection(_banners).doc(), banner.toMap());
      }
      await batch.commit();
      return;
    }
    await _ensureBestSellersBanner();
  }

  /// Existing shops may not have a Best Sellers banner yet.
  Future<void> _ensureBestSellersBanner() async {
    final snap = await _db.collection(_banners).get();
    for (final doc in snap.docs) {
      final type = ProductBannerType.normalize(
        doc.data()['type'] as String?,
        fallback: '',
      );
      if (type == ProductBannerType.bestSellers) return;
    }
    await createBanner(
      const BannerModel(
        id: '',
        title: 'Best Sellers',
        subtitle: 'Customer favourites from Saamy Jewellers',
        type: 'Best Sellers',
        emoji: '⭐',
        colorHex: '#6B1E2A',
        sortOrder: 0,
      ),
    );
  }

  static const _seedBanners = [
    BannerModel(
      id: '',
      title: 'Best Sellers',
      subtitle: 'Customer favourites from Saamy Jewellers',
      type: 'Best Sellers',
      emoji: '⭐',
      colorHex: '#6B1E2A',
      sortOrder: 1,
    ),
    BannerModel(
      id: '',
      title: 'Trending Products',
      subtitle: 'Most loved designs this week',
      type: 'Trending Products',
      emoji: '🔥',
      colorHex: '#6B1E2A',
      sortOrder: 2,
    ),
    BannerModel(
      id: '',
      title: 'Lightweight Models',
      subtitle: 'Everyday wear from 2g onwards',
      type: 'Lightweight Models',
      emoji: '🪶',
      colorHex: '#8B4513',
      sortOrder: 3,
    ),
    BannerModel(
      id: '',
      title: 'Festival Offers',
      subtitle: 'Special festive collections & offers',
      type: 'Festival Offers',
      emoji: '🎉',
      colorHex: '#4A1219',
      sortOrder: 4,
    ),
  ];
}

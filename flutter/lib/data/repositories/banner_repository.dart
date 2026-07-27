import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sammy_jewellers/core/firestore/firestore_paths.dart';
import 'package:sammy_jewellers/data/models/banner_model.dart';
import 'package:sammy_jewellers/data/models/product_model.dart';

/// Firestore access for the `banners` collection (home-screen carousel).
class BannerRepository {
  BannerRepository({FirebaseFirestore? firestore}) : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _banners => _db.collection(FirestorePaths.banners);

  List<BannerModel> _sorted(Iterable<BannerModel> banners) =>
      banners.toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  Stream<List<BannerModel>> watchActiveBanners() {
    return _banners.where('active', isEqualTo: true).snapshots().map(
          (snap) => _sorted(snap.docs.map((d) => BannerModel.fromMap(d.id, d.data()))),
        );
  }

  Stream<List<BannerModel>> watchAllBanners() {
    return _banners.snapshots().map(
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

  /// Ensures the default banner set (and a Best Sellers banner) exists.
  Future<void> ensureDefaultsExist() async {
    final existing = await _banners.limit(1).get();
    if (existing.docs.isEmpty) {
      final batch = _db.batch();
      for (final banner in _seedBanners) {
        batch.set(_banners.doc(), banner.toMap());
      }
      await batch.commit();
      return;
    }
    await _ensureBestSellersBanner();
    await _ensureKidsBanner();
  }

  Future<void> _ensureBestSellersBanner() async {
    final snap = await _banners.get();
    for (final doc in snap.docs) {
      final type = ProductBannerType.normalize(doc.data()['type'] as String?, fallback: '');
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

  Future<void> _ensureKidsBanner() async {
    final snap = await _banners.get();
    for (final doc in snap.docs) {
      final type = ProductBannerType.normalize(doc.data()['type'] as String?, fallback: '');
      if (type == ProductBannerType.kids) return;
    }
    await createBanner(
      const BannerModel(
        id: '',
        title: 'Kids',
        subtitle: 'Cute lightweight jewellery for little ones',
        type: 'Kids',
        emoji: '🧒',
        colorHex: '#6B1E2A',
        sortOrder: 5,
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
    BannerModel(
      id: '',
      title: 'Kids',
      subtitle: 'Cute lightweight jewellery for little ones',
      type: 'Kids',
      emoji: '🧒',
      colorHex: '#6B1E2A',
      sortOrder: 5,
    ),
    BannerModel(
      id: '',
      title: 'Bridal',
      subtitle: 'Complete sets for your special day',
      type: 'Bridal',
      emoji: '💍',
      colorHex: '#6B1E2A',
      sortOrder: 6,
    ),
    BannerModel(
      id: '',
      title: 'Antique',
      subtitle: 'Heritage temple and antique designs',
      type: 'Antique',
      emoji: '🏛️',
      colorHex: '#8B4513',
      sortOrder: 7,
    ),
  ];
}

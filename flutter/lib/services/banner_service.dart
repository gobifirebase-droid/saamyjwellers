import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/banner_model.dart';
import '../models/product_model.dart';
import 'firestore_rest.dart';

class BannerService {
  BannerService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  late final FirestoreRest _rest = FirestoreRest(_db);

  /// See `ProductService._nativeTimeout` — bounds native reads that have a
  /// REST fallback so a stuck gRPC channel can't hang forever without ever
  /// giving the fallback a chance to run.
  static const _nativeTimeout = Duration(seconds: 8);
  static const _banners = 'banners';

  List<BannerModel> _sorted(Iterable<BannerModel> banners) {
    return banners.toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  /// Polls instead of using a live [snapshots] listener, with a plain HTTPS
  /// REST fallback when the native path comes back empty — see
  /// `ProductService.watchProducts` for the full explanation: on some
  /// networks the native gRPC SDK gets stuck believing it is offline and
  /// silently serves an empty cache instead of throwing, which would leave
  /// the home screen with no banners at all.
  Stream<List<BannerModel>> watchActiveBanners({
    Duration pollInterval = const Duration(seconds: 15),
  }) async* {
    List<BannerModel>? last;
    while (true) {
      List<BannerModel>? fetched;
      try {
        final snap = await _db
            .collection(_banners)
            .where('active', isEqualTo: true)
            .get()
            .timeout(_nativeTimeout);
        if (snap.docs.isNotEmpty) {
          fetched = _sorted(
            snap.docs.map((d) => BannerModel.fromMap(d.id, d.data())),
          );
        }
      } catch (_) {
        // Fall through to the REST fallback below.
      }
      if (fetched == null) {
        try {
          final entries = await _rest.fetchCollection(_banners);
          final active = entries
              .map((e) => BannerModel.fromMap(e.key, e.value))
              .where((b) => b.active);
          if (active.isNotEmpty) fetched = _sorted(active);
        } catch (_) {
          // Both paths came up empty this cycle; keep showing the last
          // good list instead of blanking the home screen.
        }
      }
      if (fetched != null) {
        last = fetched;
        yield last;
      } else if (last == null) {
        yield const [];
      }
      await Future<void>.delayed(pollInterval);
    }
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

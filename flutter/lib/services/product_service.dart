import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/product_model.dart';

class ProductService {
  ProductService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  static const _products = 'products';
  static const _rates = 'rates';
  static const _rateHistory = 'rate_history';

  static const categories = [
    'All',
    'Bangles',
    'Chains',
    'Earrings',
    'Rings',
    'Necklaces',
    'Bracelets',
    'Pendants',
    'Anklets',
  ];

  static const adminCategories = [
    'Bangles',
    'Chains',
    'Earrings',
    'Rings',
    'Necklaces',
    'Bracelets',
    'Pendants',
    'Anklets',
  ];

  Stream<List<ProductModel>> watchProducts() {
    return _db.collection(_products).snapshots().map((snap) {
      final list = snap.docs
          .map((d) => ProductModel.fromMap(d.id, d.data()))
          .toList()
        ..sort((a, b) => a.displayProductId.compareTo(b.displayProductId));
      return list;
    });
  }

  Stream<MetalRates> watchRates() {
    return _db.collection(_rates).doc('current').snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return MetalRates.defaults();
      return MetalRates.fromMap(doc.data()!);
    });
  }

  Future<MetalRates> getRates() async {
    final doc = await _db.collection(_rates).doc('current').get();
    if (!doc.exists || doc.data() == null) return MetalRates.defaults();
    return MetalRates.fromMap(doc.data()!);
  }

  Future<void> updateRates(MetalRates rates, {String? updatedBy}) async {
    final now = DateTime.now();
    final payload = {
      ...rates.toMap(),
      'updatedAt': now.toIso8601String(),
      if (updatedBy != null && updatedBy.trim().isNotEmpty)
        'updatedBy': updatedBy.trim(),
    };

    await _db.collection(_rates).doc('current').set(payload);
    await _db.collection(_rateHistory).add({
      ...payload,
      'createdAt': FieldValue.serverTimestamp(),
    });
    await recalculateAllProductPrices(
      MetalRates.fromMap({
        ...rates.toMap(),
        'updatedAt': now.toIso8601String(),
      }),
    );
  }

  Stream<List<MetalRatesHistoryEntry>> watchRateHistory({int limit = 50}) {
    return _db
        .collection(_rateHistory)
        .orderBy('updatedAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) {
      return snap.docs
          .map((d) => MetalRatesHistoryEntry.fromMap(d.id, d.data()))
          .toList();
    });
  }

  /// Recalculates every product:
  /// price = (rate × weight) + wastage% of (rate × weight) + making charges
  /// Catalog then applies discount on that price for the payable amount.
  Future<int> recalculateAllProductPrices([MetalRates? rates]) async {
    final live = rates ?? await getRates();
    final snap = await _db.collection(_products).get();
    if (snap.docs.isEmpty) return 0;

    var updated = 0;
    WriteBatch? batch;
    var ops = 0;

    Future<void> commitIfNeeded({bool force = false}) async {
      if (batch == null) return;
      if (!force && ops < 400) return;
      await batch!.commit();
      batch = null;
      ops = 0;
    }

    for (final doc in snap.docs) {
      final product = ProductModel.fromMap(doc.id, doc.data());
      final next = product.withRecalculatedPrice(live);
      batch ??= _db.batch();
      batch!.update(doc.reference, {'price': next.price});
      ops++;
      updated++;
      await commitIfNeeded();
    }
    await commitIfNeeded(force: true);
    return updated;
  }

  Future<String> createProduct(ProductModel product) async {
    final rates = await getRates();
    final priced = product.withRecalculatedPrice(rates);
    final ref = _db.collection(_products).doc();
    await ref.set(priced.toMap());
    return ref.id;
  }

  Future<void> updateProduct(ProductModel product) async {
    final rates = await getRates();
    final priced = product.withRecalculatedPrice(rates);
    await _db.collection(_products).doc(product.id).set(priced.toMap());
  }

  Future<void> deleteProduct(String id) async {
    await _db.collection(_products).doc(id).delete();
  }

  Future<void> seedIfEmpty() async {
    await _seedRatesIfEmpty();
    await _seedProductsIfEmpty();
    await _backfillMissingFields();
    await recalculateAllProductPrices();
  }

  Future<void> _seedProductsIfEmpty() async {
    final existing = await _db.collection(_products).limit(1).get();
    if (existing.docs.isNotEmpty) return;

    final batch = _db.batch();
    for (final product in _seedProducts) {
      batch.set(_db.collection(_products).doc(), product.toMap());
    }
    await batch.commit();
  }

  Future<void> _seedRatesIfEmpty() async {
    final doc = await _db.collection(_rates).doc('current').get();
    if (doc.exists) return;
    final defaults = MetalRates.defaults();
    await _db.collection(_rates).doc('current').set(defaults.toMap());
    await _db.collection(_rateHistory).add({
      ...defaults.toMap(),
      'updatedBy': 'system',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _backfillMissingFields() async {
    final snap = await _db.collection(_products).get();
    final batch = _db.batch();
    var updates = 0;
    var codeSeq = 1001;
    for (final doc in snap.docs) {
      final data = doc.data();
      final patch = <String, dynamic>{};
      if (data['weightGrams'] == null) {
        patch['weightGrams'] = _guessWeight(
          data['name'] as String? ?? '',
          data['category'] as String? ?? '',
        );
      }
      if (data['wastagePercent'] == null) {
        patch['wastagePercent'] = 8.0;
      }
      if (data['imageUrl'] == null) {
        patch['imageUrl'] = '';
      }
      if ((data['productCode'] as String?)?.trim().isEmpty ?? true) {
        patch['productCode'] = 'SJ-$codeSeq';
        codeSeq++;
      }
      if (data['forAudience'] == null) {
        patch['forAudience'] = _guessAudience(
          data['name'] as String? ?? '',
          data['category'] as String? ?? '',
        );
      }
      if (data['discountPercent'] == null) {
        patch['discountPercent'] = 0.0;
      }
      if (data['makingCharges'] == null) {
        patch['makingCharges'] = 500.0;
      }
      if (data.containsKey('name')) {
        patch['name'] = FieldValue.delete();
      }
      if (patch.isEmpty) continue;
      batch.update(doc.reference, patch);
      updates++;
    }
    if (updates > 0) await batch.commit();
  }

  String _guessAudience(String name, String category) {
    final lower = name.toLowerCase();
    if (lower.contains('men') || lower.contains('mens')) return 'M';
    if (lower.contains('bridal') ||
        lower.contains('anklet') ||
        category == 'Anklets') {
      return 'W';
    }
    return 'B';
  }

  double _guessWeight(String name, String category) {
    final lower = name.toLowerCase();
    if (lower.contains('ring')) return 4.5;
    if (lower.contains('earring') || category == 'Earrings') return 6.2;
    if (lower.contains('necklace') || category == 'Necklaces') return 28.0;
    if (lower.contains('bracelet') || category == 'Bracelets') return 12.0;
    if (lower.contains('anklet') || category == 'Anklets') return 18.0;
    if (lower.contains('bangle') || category == 'Bangles') return 32.0;
    if (lower.contains('pendant') || category == 'Pendants') return 8.5;
    if (lower.contains('chain') || category == 'Chains') return 22.0;
    return 10.0;
  }

  static const List<ProductModel> _seedProducts = [
    ProductModel(
      id: '',
      productCode: 'SJ-1001',
      description: 'Timeless 22K gold ring with smooth finish.',
      category: 'Rings',
      forAudience: 'B',
      price: 18500,
      weightGrams: 4.5,
      wastagePercent: 8,
      discountPercent: 5,
      makingCharges: 800,
      metal: 'Gold',
      purity: '22K',
      imageEmoji: '💍',
    ),
    ProductModel(
      id: '',
      productCode: 'SJ-1002',
      description: 'Elegant diamond studs for everyday sparkle.',
      category: 'Earrings',
      forAudience: 'W',
      price: 42000,
      weightGrams: 6.2,
      wastagePercent: 10,
      discountPercent: 8,
      makingCharges: 1200,
      metal: 'Gold',
      purity: '18K',
      imageEmoji: '✨',
    ),
    ProductModel(
      id: '',
      productCode: 'SJ-1003',
      description: 'Traditional temple design necklace in gold.',
      category: 'Necklaces',
      forAudience: 'W',
      price: 125000,
      weightGrams: 28.0,
      wastagePercent: 12,
      discountPercent: 10,
      makingCharges: 3500,
      metal: 'Gold',
      purity: '22K',
      imageEmoji: '📿',
    ),
    ProductModel(
      id: '',
      productCode: 'SJ-1004',
      description: 'Freshwater pearls with gold clasp.',
      category: 'Bracelets',
      forAudience: 'W',
      price: 9800,
      weightGrams: 12.0,
      wastagePercent: 8,
      discountPercent: 0,
      makingCharges: 600,
      metal: 'Gold',
      purity: '18K',
      imageEmoji: '🤍',
    ),
    ProductModel(
      id: '',
      productCode: 'SJ-1005',
      description: 'Handcrafted silver anklets with bells.',
      category: 'Anklets',
      forAudience: 'W',
      price: 3200,
      weightGrams: 18.0,
      wastagePercent: 5,
      discountPercent: 3,
      makingCharges: 250,
      metal: 'Silver',
      purity: '925',
      imageEmoji: '🔔',
    ),
    ProductModel(
      id: '',
      productCode: 'SJ-1006',
      description: 'Set of 4 ornate bridal bangles.',
      category: 'Bangles',
      forAudience: 'W',
      price: 78000,
      weightGrams: 32.0,
      wastagePercent: 14,
      discountPercent: 12,
      makingCharges: 2800,
      metal: 'Gold',
      purity: '22K',
      imageEmoji: '🟡',
    ),
    ProductModel(
      id: '',
      productCode: 'SJ-1007',
      description: 'Green emerald pendant on gold chain.',
      category: 'Pendants',
      forAudience: 'B',
      price: 56000,
      weightGrams: 8.5,
      wastagePercent: 10,
      discountPercent: 7,
      makingCharges: 1500,
      metal: 'Gold',
      purity: '18K',
      imageEmoji: '💚',
    ),
    ProductModel(
      id: '',
      productCode: 'SJ-1008',
      description: 'Solid gold chain for men, 20 inch.',
      category: 'Chains',
      forAudience: 'M',
      price: 95000,
      weightGrams: 22.0,
      wastagePercent: 6,
      discountPercent: 5,
      makingCharges: 1800,
      metal: 'Gold',
      purity: '22K',
      imageEmoji: '⛓️',
    ),
  ];
}

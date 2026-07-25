import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sammy_jewellers/core/firestore/firestore_paths.dart';
import 'package:sammy_jewellers/data/models/product_model.dart';
import 'package:sammy_jewellers/data/models/soft_delete.dart';

/// Catalog taxonomy shared by the customer catalog and the admin product
/// forms/filters.
class ProductCatalog {
  const ProductCatalog._();

  static const categories = [
    'All',
    'Bangles',
    'Chains',
    'Earrings',
    'Rings',
    'Necklaces',
    'Antique Haram',
    'Bracelets',
    'Coins',
    'Pendants',
    'Anklets',
  ];

  static const adminCategories = [
    'Bangles',
    'Chains',
    'Earrings',
    'Rings',
    'Necklaces',
    'Antique Haram',
    'Bracelets',
    'Coins',
    'Pendants',
    'Anklets',
  ];

  static const caratOptions = ['24', '22', '18'];
  static const purityOptions = ProductPurity.options;

  /// Matches catalog chips to stored categories (handles Necklace / Necklaces).
  static bool categoriesMatch(String productCategory, String filterCategory) {
    final a = _normalizeKey(productCategory);
    final b = _normalizeKey(filterCategory);
    if (a.isEmpty || b.isEmpty) return false;
    if (a == b) return true;
    if (a.endsWith('s') && a.substring(0, a.length - 1) == b) return true;
    if (b.endsWith('s') && b.substring(0, b.length - 1) == a) return true;
    return false;
  }

  static String _normalizeKey(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  /// Categories that need a taller image box (full length visible).
  static bool isFullLengthCategory(String? category) {
    final c = category ?? '';
    return categoriesMatch(c, 'Necklaces') ||
        categoriesMatch(c, 'Chains') ||
        categoriesMatch(c, 'Antique Haram');
  }

  /// Preview / crop frame: portrait for necklaces & chains, wide for others.
  static double imageBoxAspectRatio(String? category) =>
      isFullLengthCategory(category) ? 3 / 4 : 16 / 10;
}

/// Firestore access for the `products` collection: live catalog reads,
/// admin CRUD, product-code allocation and bulk maintenance.
class ProductRepository {
  ProductRepository({FirebaseFirestore? firestore}) : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  static const int _maxProductCodeNum = 999999;

  CollectionReference<Map<String, dynamic>> get _products => _db.collection(FirestorePaths.products);

  DocumentReference<Map<String, dynamic>> get _codeCounterRef =>
      _db.collection(FirestorePaths.meta).doc(FirestorePaths.productCodeCounterDoc);

  static String formatProductCode(int n) => 'SJ-${n.toString().padLeft(6, '0')}';

  /// Live catalog stream. Soft-deleted products are always excluded so the
  /// shop home never shows trash.
  Stream<List<ProductModel>> watchProducts({bool includeDeleted = false}) {
    return _products.snapshots().map((snap) {
      final list = _parseDocs(snap);
      if (includeDeleted) {
        return list.where((p) => p.isDeleted).toList(growable: false);
      }
      return list.where((p) => !p.isDeleted).toList(growable: false);
    });
  }

  List<ProductModel> _parseDocs(QuerySnapshot<Map<String, dynamic>> snap) {
    final list = <ProductModel>[];
    for (final doc in snap.docs) {
      try {
        list.add(ProductModel.fromMap(doc.id, doc.data()));
      } catch (_) {
        // Skip a single corrupt document instead of failing the whole catalog.
      }
    }
    return list;
  }

  Future<List<ProductModel>> fetchAllProducts({bool includeDeleted = false}) async {
    final snap = await _products.get();
    final list = _parseDocs(snap);
    if (includeDeleted) {
      return list.where((p) => p.isDeleted).toList(growable: false);
    }
    return list.where((p) => !p.isDeleted).toList(growable: false);
  }

  /// Preview of the next product code (does not consume a number).
  Future<String> peekNextProductCode() async {
    final last = await _readCounterLast();
    final next = last + 1;
    if (next > _maxProductCodeNum) {
      throw StateError('Product ID limit reached (SJ-999999)');
    }
    return formatProductCode(next);
  }

  Future<int> _readCounterLast() async {
    final snap = await _codeCounterRef.get();
    return (snap.data()?['last'] as num?)?.toInt() ?? 0;
  }

  Future<String> createProduct(ProductModel product, MetalRates rates) async {
    final priced = product.withRecalculatedPrice(rates);

    final code = await _db.runTransaction((tx) async {
      final snap = await tx.get(_codeCounterRef);
      final last = (snap.data()?['last'] as num?)?.toInt() ?? 0;
      final next = last + 1;
      if (next > _maxProductCodeNum) {
        throw StateError('Product ID limit reached (SJ-999999)');
      }
      tx.set(_codeCounterRef, {'last': next});
      return formatProductCode(next);
    });

    final productRef = _products.doc();
    final payload = {
      ...priced.toMap(),
      'productCode': code,
      'createdAt': FieldValue.serverTimestamp(),
    };

    try {
      await productRef.set(payload);
    } on FirebaseException catch (e) {
      if (e.code == 'invalid-argument' || (e.message ?? '').toLowerCase().contains('size')) {
        throw Exception('Product image is too large to save. Use a smaller photo and try again.');
      }
      rethrow;
    }
    return productRef.id;
  }

  /// The product code is immutable after creation.
  Future<void> updateProduct(ProductModel product) async {
    final existing = await _products.doc(product.id).get();
    final existingCode = (existing.data()?['productCode'] as String?)?.trim() ?? '';
    final lockedCode = existingCode.isNotEmpty ? existingCode : product.productCode;
    await _products.doc(product.id).set({
      ...product.toMap(),
      'productCode': lockedCode,
    });
  }

  /// Soft-delete — removes from catalog; keep record for admin trash view.
  Future<void> deleteProduct(String id, {String deletedBy = ''}) async {
    await _products.doc(id).update({
      ...SoftDelete.markFields(deletedBy: deletedBy),
      // Drop heavy full preview from trash to save storage.
      'fullImageUrl': '',
    });
  }

  Future<void> permanentlyDeleteProduct(String id) async {
    await _products.doc(id).delete();
  }

  Future<void> restoreProduct(String id) async {
    await _products.doc(id).update(SoftDelete.restoreFields());
  }

  Future<int> clearDeletedProducts() async {
    var deleted = 0;
    while (true) {
      final snap = await _products.limit(400).get();
      final doomed = snap.docs.where((d) {
        return SoftDelete.parseDeletedAt(d.data()['deletedAt']) != null;
      }).toList();
      if (doomed.isEmpty) break;
      final batch = _db.batch();
      for (final doc in doomed) {
        batch.delete(doc.reference);
        deleted++;
      }
      await batch.commit();
      if (snap.docs.length < 400) break;
    }
    return deleted;
  }

  /// Recalculates every product's stored price from a live rate set.
  /// Catalog display then applies each product's own discount on top.
  Future<int> recalculateAllProductPrices(MetalRates rates) async {
    final snap = await _products.get();
    if (snap.docs.isEmpty) return 0;

    var updated = 0;
    WriteBatch? batch;
    var ops = 0;

    Future<void> commit({bool force = false}) async {
      if (batch == null) return;
      if (!force && ops < 400) return;
      await batch!.commit();
      batch = null;
      ops = 0;
    }

    for (final doc in snap.docs) {
      final product = ProductModel.fromMap(doc.id, doc.data());
      if (product.isDeleted) continue;
      final next = product.withRecalculatedPrice(rates);
      batch ??= _db.batch();
      batch!.update(doc.reference, {'price': next.price});
      ops++;
      updated++;
      await commit();
    }
    await commit(force: true);
    return updated;
  }

  bool matchesBulkFilter(Map<String, dynamic> data, {String? category, String? bannerType}) {
    if (SoftDelete.parseDeletedAt(data['deletedAt']) != null) return false;
    if (category != null && category.isNotEmpty && category != 'All') {
      if (!ProductCatalog.categoriesMatch(data['category'] as String? ?? '', category)) {
        return false;
      }
    }
    if (bannerType != null && bannerType.isNotEmpty && bannerType != 'All') {
      final stored = ProductBannerType.normalize(data['bannerType'] as String?);
      final want = ProductBannerType.normalize(bannerType);
      if (stored.toLowerCase() != want.toLowerCase()) return false;
    }
    return true;
  }

  Future<int> countProductsMatching({String? category, String? bannerType}) async {
    final snap = await _products.get();
    return snap.docs
        .where((doc) => matchesBulkFilter(doc.data(), category: category, bannerType: bannerType))
        .length;
  }

  Future<int> deleteProductsMatching({String? category, String? bannerType}) async {
    final snap = await _products.get();
    final refs = snap.docs
        .where((doc) => matchesBulkFilter(doc.data(), category: category, bannerType: bannerType))
        .map((doc) => doc.reference)
        .toList();
    final mark = {
      ...SoftDelete.markFields(),
      'fullImageUrl': '',
    };
    await _commitInBatches(refs, (batch, ref) => batch.update(ref, mark));
    return refs.length;
  }

  /// Hard-deletes every product (including trash) and resets the ID counter.
  Future<void> clearAllProducts() async {
    while (true) {
      final snap = await _products.limit(400).get();
      if (snap.docs.isEmpty) break;
      final batch = _db.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
    await _codeCounterRef.set({'last': 0});
  }

  /// Patches every matching product; recalculates price when pricing fields change.
  Future<int> bulkUpdateProductsMatching({
    String? category,
    String? bannerType,
    required Map<String, dynamic> patch,
    required MetalRates rates,
  }) async {
    if (patch.isEmpty) return 0;

    final snap = await _products.get();
    final updates = <DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>{};

    for (final doc in snap.docs) {
      if (!matchesBulkFilter(doc.data(), category: category, bannerType: bannerType)) continue;
      try {
        final data = Map<String, dynamic>.from(doc.data());
        final merged = <String, dynamic>{...data, ...patch};
        if (patch.containsKey('category')) {
          merged['category'] = ProductModel.normalizeCategory(patch['category'] as String?);
        }
        if (patch.containsKey('bannerType')) {
          merged['bannerType'] = ProductBannerType.normalize(patch['bannerType'] as String?);
        }
        if (patch.containsKey('purity')) {
          final purity = ProductPurity.normalize(patch['purity'] as String?);
          merged['purity'] = purity;
          merged['carat'] = ProductPurity.caratFor(purity);
        }
        final product = ProductModel.fromMap(doc.id, merged);
        final priced = product.withRecalculatedPrice(rates);
        final lockedCode = (data['productCode'] as String?)?.trim() ?? '';
        updates[doc.reference] = {
          ...priced.toMap(),
          'productCode': lockedCode.isNotEmpty ? lockedCode : priced.productCode,
        };
      } catch (_) {
        // Skip a single corrupt document.
      }
    }

    final entries = updates.entries.toList();
    await _commitEntriesInBatches(entries);
    return entries.length;
  }

  Future<void> _commitInBatches(
    List<DocumentReference<Map<String, dynamic>>> refs,
    void Function(WriteBatch batch, DocumentReference<Map<String, dynamic>> ref) apply,
  ) async {
    for (var i = 0; i < refs.length; i += 400) {
      final batch = _db.batch();
      final end = (i + 400 < refs.length) ? i + 400 : refs.length;
      for (var j = i; j < end; j++) {
        apply(batch, refs[j]);
      }
      await batch.commit();
    }
  }

  Future<void> _commitEntriesInBatches(
    List<MapEntry<DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>> entries,
  ) async {
    for (var i = 0; i < entries.length; i += 400) {
      final batch = _db.batch();
      final end = (i + 400 < entries.length) ? i + 400 : entries.length;
      for (var j = i; j < end; j++) {
        batch.update(entries[j].key, entries[j].value);
      }
      await batch.commit();
    }
  }
}

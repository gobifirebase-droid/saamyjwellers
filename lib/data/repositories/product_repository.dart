import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sj_app/core/firestore/firestore_client.dart';
import 'package:sj_app/core/firestore/firestore_paths.dart';
import 'package:sj_app/core/firestore/resilient_snapshots.dart';
import 'package:sj_app/data/models/product_model.dart';
import 'package:sj_app/data/models/soft_delete.dart';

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
    'Bridal Sets',
    'Bracelets',
    'Coins',
  ];

  static const adminCategories = [
    'Bangles',
    'Chains',
    'Earrings',
    'Rings',
    'Necklaces',
    'Antique Haram',
    'Bridal Sets',
    'Bracelets',
    'Coins',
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
        categoriesMatch(c, 'Antique Haram') ||
        categoriesMatch(c, 'Bridal Sets');
  }

  /// Preview / crop frame: portrait for necklaces, chains, haram & bridal sets.
  static double imageBoxAspectRatio(String? category) =>
      isFullLengthCategory(category) ? 3 / 4 : 16 / 10;

  /// Category chips for a banner: `All` plus only categories that have at least
  /// one product tagged with [bannerType] (optionally narrowed by audience).
  static List<String> categoriesForBanner({
    required Iterable<ProductModel> products,
    required String bannerType,
    bool Function(ProductModel product)? includeProduct,
  }) {
    final available = <String>['All'];
    for (final cat in adminCategories) {
      final has = products.any((p) {
        if (!ProductBannerType.matches(p.bannerType, bannerType)) return false;
        if (includeProduct != null && !includeProduct(p)) return false;
        return categoriesMatch(p.category, cat);
      });
      if (has) available.add(cat);
    }
    return available;
  }
}

/// Firestore access for the `products` collection: live catalog reads,
/// admin CRUD, product-code allocation and bulk maintenance.
class ProductRepository {
  ProductRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirestoreClient.instance.db;

  final FirebaseFirestore _db;
  static const int _maxProductCodeNum = 999999;

  CollectionReference<Map<String, dynamic>> get _products => _db.collection(FirestorePaths.products);

  DocumentReference<Map<String, dynamic>> get _codeCounterRef =>
      _db.collection(FirestorePaths.meta).doc(FirestorePaths.productCodeCounterDoc);

  static String formatProductCode(int n) => 'SJ-${n.toString().padLeft(6, '0')}';

  /// Live catalog stream. Soft-deleted products are always excluded so the
  /// shop home never shows trash.
  ///
  /// [onPrimeProgress] reports 0–1 while the first snapshot is being parsed
  /// (so splash UI can keep moving instead of freezing on the main isolate).
  Stream<List<ProductModel>> watchProducts({
    bool includeDeleted = false,
    void Function(double fraction)? onPrimeProgress,
  }) async* {
    final cache = <String, ProductModel>{};
    var primed = false;

    await for (final snap in resilientQuerySnapshots(_products)) {
      if (!primed) {
        cache.clear();
        final total = snap.docs.length;
        var i = 0;
        for (final doc in snap.docs) {
          try {
            cache[doc.id] = ProductModel.fromMap(doc.id, doc.data());
          } catch (_) {
            // Skip a single corrupt document instead of failing the whole catalog.
          }
          i++;
          // Yield to the event loop so splash timers / frames can run.
          if (i % 20 == 0 || i == total) {
            onPrimeProgress?.call(total == 0 ? 1.0 : i / total);
            await Future<void>.delayed(Duration.zero);
          }
        }
        onPrimeProgress?.call(1.0);
        primed = true;
      } else {
        // Incremental: only re-parse docs that actually changed (avoids re-decoding
        // every base64 image on each product edit).
        if (snap.docChanges.isEmpty) continue;
        for (final change in snap.docChanges) {
          switch (change.type) {
            case DocumentChangeType.removed:
              cache.remove(change.doc.id);
              break;
            case DocumentChangeType.added:
            case DocumentChangeType.modified:
              final data = change.doc.data();
              if (data == null) {
                cache.remove(change.doc.id);
                break;
              }
              try {
                cache[change.doc.id] = _productFromSnapshot(
                  change.doc.id,
                  data,
                  previous: cache[change.doc.id],
                );
              } catch (_) {
                cache.remove(change.doc.id);
              }
              break;
          }
        }
      }

      final values = cache.values;
      if (includeDeleted) {
        yield values.where((p) => p.isDeleted).toList(growable: false);
      } else {
        yield values.where((p) => !p.isDeleted).toList(growable: false);
      }
    }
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

  /// Reuse prior image string refs when the photo bytes did not change, so list
  /// rebuilds after a text-only edit stay cheap.
  static ProductModel _productFromSnapshot(
    String id,
    Map<String, dynamic> data, {
    ProductModel? previous,
  }) {
    final parsed = ProductModel.fromMap(id, data);
    if (previous == null) return parsed;

    final sameCatalog = _sameStoredImage(previous.imageUrl, parsed.imageUrl);
    final sameFull = _sameStoredImage(previous.fullImageUrl, parsed.fullImageUrl);
    if (!sameCatalog && !sameFull) return parsed;

    return parsed.copyWith(
      imageUrl: sameCatalog ? previous.imageUrl : parsed.imageUrl,
      fullImageUrl: sameFull ? previous.fullImageUrl : parsed.fullImageUrl,
    );
  }

  static bool _sameStoredImage(String a, String b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    if (a.length <= 96) return a == b;
    return a.substring(0, 48) == b.substring(0, 48) &&
        a.substring(a.length - 24) == b.substring(b.length - 24);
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
    await ensureProductCodeCounterSynced();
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

  /// One sync per isolate: raise counter to max existing SJ-###### if behind.
  static Future<void>? _counterSyncFuture;

  /// Call before bulk creates (also invoked automatically from [createProduct]).
  Future<void> ensureProductCodeCounterSynced() {
    return _counterSyncFuture ??= _syncProductCodeCounterOnce();
  }

  Future<void> _syncProductCodeCounterOnce() async {
    final maxExisting = await _maxExistingProductCodeNum();
    if (maxExisting <= 0) return;
    await _db.runTransaction((tx) async {
      final snap = await tx.get(_codeCounterRef);
      final last = (snap.data()?['last'] as num?)?.toInt() ?? 0;
      if (maxExisting > last) {
        tx.set(_codeCounterRef, {'last': maxExisting});
      }
    });
  }

  /// Highest numeric SJ-###### already used (live + trash).
  Future<int> _maxExistingProductCodeNum() async {
    try {
      final snap = await _products
          .orderBy('productCode', descending: true)
          .limit(1)
          .get();
      if (snap.docs.isEmpty) return 0;
      final code = (snap.docs.first.data()['productCode'] as String?)?.trim() ?? '';
      return parseProductCodeNum(code) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static int? parseProductCodeNum(String code) {
    final m = RegExp(r'^SJ-(\d{1,6})$', caseSensitive: false).firstMatch(code.trim());
    if (m == null) return null;
    return int.tryParse(m.group(1)!);
  }

  Future<String> createProduct(ProductModel product, MetalRates rates) async {
    final priced = product.withRecalculatedPrice(rates);

    // Prevent reissuing IDs when counter was reset/lowered while products remain.
    try {
      await ensureProductCodeCounterSynced().timeout(const Duration(seconds: 4));
    } on TimeoutException {
      // Counter sync is best-effort; transaction below still allocates a code.
    }

    final code = await _db
        .runTransaction((tx) async {
          final snap = await tx.get(_codeCounterRef);
          final last = (snap.data()?['last'] as num?)?.toInt() ?? 0;
          final next = last + 1;
          if (next > _maxProductCodeNum) {
            throw StateError('Product ID limit reached (SJ-999999)');
          }
          tx.set(_codeCounterRef, {'last': next});
          return formatProductCode(next);
        })
        .timeout(const Duration(seconds: 8));

    final productRef = _products.doc();
    final payload = {
      ...priced.toMap(),
      'productCode': code,
      'createdAt': FieldValue.serverTimestamp(),
    };

    final write = productRef.set(payload);
    unawaited(write.then((_) {}, onError: (_) {}));
    try {
      await write.timeout(const Duration(seconds: 4));
    } on TimeoutException {
      // Doc often already synced; do not keep the save UI spinning.
    } on FirebaseException catch (e) {
      if (e.code == 'invalid-argument' || (e.message ?? '').toLowerCase().contains('size')) {
        throw Exception('Product image is too large to save. Use a smaller photo and try again.');
      }
      rethrow;
    }
    return productRef.id;
  }

  /// Patches product fields. [productCode] is never written (immutable after create).
  ///
  /// Pass [includeCatalogImage] / [includeFullImage] only when those fields
  /// actually changed — omitting them avoids re-uploading large base64 payloads
  /// on text-only edits.
  ///
  /// When [onlyChangedFrom] is set, only fields that differ from that snapshot
  /// are written (plus any included image fields).
  Future<void> updateProduct(
    ProductModel product, {
    bool includeCatalogImage = true,
    bool includeFullImage = true,
    ProductModel? onlyChangedFrom,
  }) async {
    final Map<String, dynamic> map;
    if (onlyChangedFrom != null) {
      map = _diffProductFields(onlyChangedFrom, product);
    } else {
      map = Map<String, dynamic>.from(product.toMap());
      map.remove('productCode');
    }

    if (includeCatalogImage) {
      map['imageUrl'] = product.imageUrl;
    } else {
      map.remove('imageUrl');
    }
    if (includeFullImage) {
      map['fullImageUrl'] = product.fullImageUrl;
    } else {
      map.remove('fullImageUrl');
    }

    if (map.isEmpty) return;

    final write = _products.doc(product.id).update(map);
    unawaited(write.then((_) {}, onError: (_) {}));
    try {
      await write.timeout(const Duration(seconds: 4));
    } on TimeoutException {
      // Update often already synced while client ack hangs.
    } on FirebaseException catch (e) {
      if (e.code == 'invalid-argument' ||
          (e.message ?? '').toLowerCase().contains('size')) {
        throw Exception(
          'Product image is too large to save. Use a smaller photo and try again.',
        );
      }
      rethrow;
    }
  }

  /// Non-image fields that differ between [before] and [after].
  static Map<String, dynamic> _diffProductFields(
    ProductModel before,
    ProductModel after,
  ) {
    final map = <String, dynamic>{};
    void put(String key, Object? next, Object? prev) {
      if (next != prev) map[key] = next;
    }

    put('description', after.description, before.description);
    put('category', after.category, before.category);
    put('forAudience', after.forAudience, before.forAudience);
    put('price', after.price, before.price);
    put('weightGrams', after.weightGrams, before.weightGrams);
    put('wastagePercent', after.wastagePercent, before.wastagePercent);
    put('discountPercent', after.discountPercent, before.discountPercent);
    put('makingCharges', after.makingCharges, before.makingCharges);
    put('metal', after.metal, before.metal);
    final purity = ProductPurity.normalize(after.purity);
    put('purity', purity, ProductPurity.normalize(before.purity));
    final carat = after.carat.isEmpty ? ProductPurity.caratFor(after.purity) : after.carat;
    final beforeCarat =
        before.carat.isEmpty ? ProductPurity.caratFor(before.purity) : before.carat;
    put('carat', carat, beforeCarat);
    put('imageEmoji', after.imageEmoji, before.imageEmoji);
    put(
      'bannerType',
      ProductBannerType.normalize(after.bannerType),
      ProductBannerType.normalize(before.bannerType),
    );
    put('hoverLikePreview', after.hoverLikePreview, before.hoverLikePreview);
    put('inStock', after.inStock, before.inStock);
    put('allowBuyWhenOffline', after.allowBuyWhenOffline, before.allowBuyWhenOffline);
    return map;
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

  /// Permanently removes soft-deleted products.
  ///
  /// Queries docs with `deletedAt` set (not the first N of the whole catalog).
  /// [onProgress] reports how many have been deleted so far.
  Future<int> clearDeletedProducts({
    void Function(int deletedSoFar)? onProgress,
  }) async {
    var deleted = 0;
    const pageSize = 80;

    Future<int> deleteBatch(List<QueryDocumentSnapshot<Map<String, dynamic>>> doomed) async {
      if (doomed.isEmpty) return 0;
      final batch = _db.batch();
      for (final doc in doomed) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      return doomed.length;
    }

    // Preferred path: only soft-deleted docs (ISO deletedAt string > '').
    try {
      while (true) {
        final snap = await _products
            .where('deletedAt', isGreaterThan: '')
            .limit(pageSize)
            .get();
        final doomed = snap.docs
            .where((d) => SoftDelete.parseDeletedAt(d.data()['deletedAt']) != null)
            .toList();
        if (doomed.isEmpty) break;
        deleted += await deleteBatch(doomed);
        onProgress?.call(deleted);
        if (snap.docs.length < pageSize) break;
      }
      return deleted;
    } on FirebaseException {
      // Missing index / query unsupported — paginate whole collection.
    }

    DocumentSnapshot<Map<String, dynamic>>? cursor;
    while (true) {
      Query<Map<String, dynamic>> q =
          _products.orderBy(FieldPath.documentId).limit(pageSize);
      if (cursor != null) {
        q = q.startAfterDocument(cursor);
      }
      final snap = await q.get();
      if (snap.docs.isEmpty) break;
      cursor = snap.docs.last;
      final doomed = snap.docs
          .where((d) => SoftDelete.parseDeletedAt(d.data()['deletedAt']) != null)
          .toList();
      if (doomed.isNotEmpty) {
        deleted += await deleteBatch(doomed);
        onProgress?.call(deleted);
      }
      if (snap.docs.length < pageSize) break;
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
      // Skip no-op writes when stored price already matches.
      if ((next.price - product.price).abs() < 0.005) continue;
      batch ??= _db.batch();
      batch!.update(doc.reference, {'price': next.price});
      ops++;
      updated++;
      await commit();
    }
    await commit(force: true);
    return updated;
  }

  bool matchesBulkFilter(
    Map<String, dynamic> data, {
    String? category,
    String? bannerType,
    String? forAudience,
  }) {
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
    if (forAudience != null && forAudience.isNotEmpty && forAudience != 'All') {
      final code = ProductAudience.fromCode(data['forAudience'] as String?).code;
      final want = ProductAudience.fromCode(forAudience).code;
      if (want == ProductAudience.men.code) {
        if (code != ProductAudience.men.code && code != ProductAudience.both.code) {
          return false;
        }
      } else if (want == ProductAudience.women.code) {
        if (code != ProductAudience.women.code && code != ProductAudience.both.code) {
          return false;
        }
      } else if (code != want) {
        return false;
      }
    }
    return true;
  }

  Future<int> countProductsMatching({
    String? category,
    String? bannerType,
    String? forAudience,
  }) async {
    final snap = await _products.get();
    return snap.docs
        .where(
          (doc) => matchesBulkFilter(
            doc.data(),
            category: category,
            bannerType: bannerType,
            forAudience: forAudience,
          ),
        )
        .length;
  }

  Future<int> deleteProductsMatching({
    String? category,
    String? bannerType,
    String? forAudience,
  }) async {
    final snap = await _products.get();
    final refs = snap.docs
        .where(
          (doc) => matchesBulkFilter(
            doc.data(),
            category: category,
            bannerType: bannerType,
            forAudience: forAudience,
          ),
        )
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
    _counterSyncFuture = null; // allow re-sync after wipe
  }

  /// Patches every matching product; recalculates price when pricing fields change.
  Future<int> bulkUpdateProductsMatching({
    String? category,
    String? bannerType,
    String? forAudience,
    required Map<String, dynamic> patch,
    required MetalRates rates,
  }) async {
    if (patch.isEmpty) return 0;

    final snap = await _products.get();
    final updates = <DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>{};

    for (final doc in snap.docs) {
      if (!matchesBulkFilter(
        doc.data(),
        category: category,
        bannerType: bannerType,
        forAudience: forAudience,
      )) {
        continue;
      }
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

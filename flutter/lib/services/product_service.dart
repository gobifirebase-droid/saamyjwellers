import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/catalog_display_settings.dart';
import '../models/product_model.dart';
import '../models/shop_settings.dart';
import '../utils/product_image_processor.dart';
import 'storage_service.dart';

class ProductService {
  ProductService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  static const _products = 'products';
  static const _rates = 'rates';
  static const _rateHistory = 'rate_history';
  static const _meta = 'meta';
  static const _productCodeCounter = 'product_code_counter';
  static const _maintenancePrefsKey = 'sammy_product_maintenance_v3';
  static const _normalRingsSeedKey = 'seed_normal_rings_v1';
  /// One-shot: add any missing coins without clearing existing products.
  static const _coinsMissingFillKey = 'coins_missing_fill_v1';
  static const _babyRingsMissingFillKey = 'baby_rings_missing_fill_v1';
  /// One-shot: set For = Kids and purity = 916 22ct Hallmark on baby rings.
  static const _babyRingsKidsAudienceKey = 'baby_rings_kids_purity_v2';
  /// One-shot: add missing Antique Harams without clearing.
  static const _antiqueHaramsMissingFillKey = 'antique_harams_missing_fill_v1';
  static const int _maxProductCodeNum = 999999;

  static Future<void>? _seedInFlight;
  static Future<void>? _missingCoinsInFlight;
  static Future<void>? _missingBabyRingsInFlight;
  static Future<void>? _babyRingsKidsAudienceInFlight;
  static Future<void>? _missingAntiqueHaramsInFlight;

  DocumentReference<Map<String, dynamic>> get _productCodeCounterRef =>
      _db.collection(_meta).doc(_productCodeCounter);

  /// Formats as SJ-000001 … SJ-999999.
  static String formatProductCode(int n) =>
      'SJ-${n.toString().padLeft(6, '0')}';

  int _parseProductCodeNum(String? code) {
    final match =
        RegExp(r'^SJ-(\d+)$', caseSensitive: false).firstMatch(code?.trim() ?? '');
    if (match == null) return 0;
    return int.tryParse(match.group(1)!) ?? 0;
  }

  /// Highest SJ-###### already used in products (0 if none).
  /// Expensive — avoid on hot paths; prefer [_readCounterLast].
  Future<int> _maxExistingProductCodeNum() async {
    final snap = await _db.collection(_products).get();
    var maxNum = 0;
    for (final doc in snap.docs) {
      final n = _parseProductCodeNum(doc.data()['productCode'] as String?);
      if (n > maxNum) maxNum = n;
    }
    return maxNum;
  }

  Future<bool> _counterDocExists() async {
    final snap = await _productCodeCounterRef.get();
    return snap.exists;
  }

  /// Sync counter from products only when counter doc is missing.
  Future<int> _syncProductCodeCounterIfNeeded() async {
    if (await _counterDocExists()) {
      return _readCounterLast();
    }
    final maxExisting = await _maxExistingProductCodeNum();
    await _productCodeCounterRef.set({'last': maxExisting});
    return maxExisting;
  }

  Future<int> _readCounterLast() async {
    try {
      final snap = await _productCodeCounterRef.get();
      return (snap.data()?['last'] as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Preview of the next ID (does not consume a number).
  Future<String> peekNextProductCode() async {
    await _syncProductCodeCounterIfNeeded();
    final last = await _readCounterLast();
    final next = last + 1;
    if (next > _maxProductCodeNum) {
      throw StateError('Product ID limit reached (SJ-999999)');
    }
    return formatProductCode(next);
  }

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

  static const caratOptions = ['24', '22', '18'];

  static const purityOptions = ProductPurity.options;

  /// Normalize stored values like "22ct" → "22".
  static String normalizeCarat(String? value) =>
      ProductModel.normalizeCarat(value);

  static String normalizePurity(String? value, {String fallbackCarat = ''}) =>
      ProductPurity.normalize(value, fallbackCarat: fallbackCarat);

  /// Match catalog chips to stored categories (handles Necklace / Necklaces).
  static bool categoriesMatch(String productCategory, String filterCategory) {
    final a = _normalizeCategoryKey(productCategory);
    final b = _normalizeCategoryKey(filterCategory);
    if (a.isEmpty || b.isEmpty) return false;
    if (a == b) return true;
    // Singular / plural
    if (a.endsWith('s') && a.substring(0, a.length - 1) == b) return true;
    if (b.endsWith('s') && b.substring(0, b.length - 1) == a) return true;
    return false;
  }

  static String _normalizeCategoryKey(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  /// Canonical category label used in admin / catalog.
  static String normalizeCategory(String? value) =>
      ProductModel.normalizeCategory(value);

  /// Categories that need a taller image box (full length visible).
  static bool isFullLengthCategory(String? category) {
    final c = category ?? '';
    return categoriesMatch(c, 'Necklaces') ||
        categoriesMatch(c, 'Chains') ||
        categoriesMatch(c, 'Antique Haram');
  }

  /// Preview / crop frame: portrait for necklaces & chains, wide for others.
  static double imageBoxAspectRatio(String? category) {
    return isFullLengthCategory(category) ? 3 / 4 : 16 / 10;
  }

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

  List<ProductModel> _parseProductDocs(
    Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final list = <ProductModel>[];
    for (final d in docs) {
      try {
        list.add(ProductModel.fromMap(d.id, d.data()));
      } catch (e) {
        // Skip corrupt docs so one bad product cannot blank the whole list.
        assert(() {
          // ignore: avoid_print
          print('Skipping product ${d.id}: $e');
          return true;
        }());
      }
    }
    return list;
  }

  /// Polls the products collection instead of using a live [snapshots]
  /// listener. On some Android devices/networks the underlying Firestore
  /// gRPC channel gets reset every ~15s (OS-level network callback churn,
  /// e.g. from a Work Profile / Play Services quirk, or a router/ISP
  /// middlebox that kills long-lived connections); a persistent Listen
  /// target for a collection this size never wins that race and the
  /// catalog is stuck showing zero products even though data exists.
  ///
  /// Some of those same networks leave the native SDK's connectivity check
  /// permanently convinced it is "offline" (it never manages to complete a
  /// gRPC handshake within its 10s window), so even one-shot [get] calls
  /// return instantly from the empty local cache instead of ever reaching
  /// the server — no exception is thrown, it just silently yields zero
  /// docs. Whenever that happens we fall back to a plain HTTPS REST call to
  /// the same Firestore database: a normal short-lived HTTPS request isn't
  /// subject to that persistent-channel connectivity state, so it keeps
  /// working on networks where the gRPC transport does not.
  Stream<List<ProductModel>> watchProducts({
    Duration pollInterval = const Duration(seconds: 15),
    int pageSize = 40,
  }) async* {
    List<ProductModel>? last;
    while (true) {
      List<ProductModel>? fetched;
      try {
        final docs = await _fetchAllProductDocsPaginated(pageSize: pageSize);
        final parsed = _parseProductDocs(docs);
        if (parsed.isNotEmpty) fetched = parsed;
      } catch (_) {
        // Fall through to the REST fallback below.
      }
      if (fetched == null) {
        try {
          final restProducts = await _fetchProductsRest();
          if (restProducts.isNotEmpty) fetched = restProducts;
        } catch (_) {
          // Both paths came up empty this cycle; keep showing the last
          // good list instead of blanking the catalog.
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

  /// Fetches every product doc using small cursor-paginated [get] calls
  /// instead of one large request, so each round trip stays fast enough to
  /// survive a network that periodically kills long-lived/large transfers.
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
      _fetchAllProductDocsPaginated({required int pageSize}) async {
    final all = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    Query<Map<String, dynamic>> query = _db
        .collection(_products)
        .orderBy(FieldPath.documentId)
        .limit(pageSize);
    while (true) {
      final snap = await query.get();
      all.addAll(snap.docs);
      if (snap.docs.length < pageSize) break;
      query = _db
          .collection(_products)
          .orderBy(FieldPath.documentId)
          .startAfterDocument(snap.docs.last)
          .limit(pageSize);
    }
    return all;
  }

  /// Reads the products collection via the Firestore REST API (plain
  /// HTTPS request/response) instead of the native gRPC SDK. Used as a
  /// fallback when the native path returns nothing — see [watchProducts].
  Future<List<ProductModel>> _fetchProductsRest() async {
    final projectId = _db.app.options.projectId;
    final entries = <MapEntry<String, Map<String, dynamic>>>[];
    String? pageToken;
    do {
      final uri = Uri.https(
        'firestore.googleapis.com',
        '/v1/projects/$projectId/databases/(default)/documents/$_products',
        {
          'pageSize': '150',
          if (pageToken != null && pageToken.isNotEmpty)
            'pageToken': pageToken,
        },
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw Exception(
          'Firestore REST fetch failed (${response.statusCode})',
        );
      }
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final docs = (body['documents'] as List?) ?? const [];
      for (final raw in docs) {
        final doc = raw as Map<String, dynamic>;
        final name = (doc['name'] as String?) ?? '';
        if (name.isEmpty) continue;
        final id = name.split('/').last;
        final fields = (doc['fields'] as Map<String, dynamic>?) ?? const {};
        entries.add(MapEntry(id, _decodeFirestoreFields(fields)));
      }
      pageToken = body['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);
    return _parseProductMaps(entries);
  }

  List<ProductModel> _parseProductMaps(
    Iterable<MapEntry<String, Map<String, dynamic>>> entries,
  ) {
    final list = <ProductModel>[];
    for (final entry in entries) {
      try {
        list.add(ProductModel.fromMap(entry.key, entry.value));
      } catch (e) {
        assert(() {
          // ignore: avoid_print
          print('Skipping product ${entry.key}: $e');
          return true;
        }());
      }
    }
    return list;
  }

  /// Decodes a Firestore REST API "fields" map (each value wrapped as
  /// `{"stringValue": ...}` / `{"doubleValue": ...}` / etc.) into plain
  /// Dart values matching what the native SDK hands to [ProductModel.fromMap].
  Map<String, dynamic> _decodeFirestoreFields(Map<String, dynamic> fields) {
    final result = <String, dynamic>{};
    fields.forEach((key, value) {
      result[key] = _decodeFirestoreValue(value as Map<String, dynamic>);
    });
    return result;
  }

  dynamic _decodeFirestoreValue(Map<String, dynamic> value) {
    if (value.containsKey('stringValue')) return value['stringValue'];
    if (value.containsKey('integerValue')) {
      return int.tryParse('${value['integerValue']}') ?? 0;
    }
    if (value.containsKey('doubleValue')) {
      return (value['doubleValue'] as num).toDouble();
    }
    if (value.containsKey('booleanValue')) {
      return value['booleanValue'] as bool;
    }
    if (value.containsKey('timestampValue')) return value['timestampValue'];
    if (value.containsKey('nullValue')) return null;
    if (value.containsKey('mapValue')) {
      final nested =
          (value['mapValue']['fields'] as Map<String, dynamic>?) ?? const {};
      return _decodeFirestoreFields(nested);
    }
    if (value.containsKey('arrayValue')) {
      final values = (value['arrayValue']['values'] as List?) ?? const [];
      return values
          .map((v) => _decodeFirestoreValue(v as Map<String, dynamic>))
          .toList();
    }
    return null;
  }

  Stream<MetalRates> watchRates() {
    return _db.collection(_rates).doc('current').snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return MetalRates.defaults();
      return MetalRates.fromMap(doc.data()!);
    });
  }

  static const _catalogDisplayDoc = 'catalog_display';

  Stream<CatalogDisplaySettings> watchCatalogDisplaySettings() {
    return _db
        .collection(_meta)
        .doc(_catalogDisplayDoc)
        .snapshots()
        .map((doc) => CatalogDisplaySettings.fromMap(doc.data()));
  }

  Future<CatalogDisplaySettings> getCatalogDisplaySettings() async {
    final doc =
        await _db.collection(_meta).doc(_catalogDisplayDoc).get();
    return CatalogDisplaySettings.fromMap(doc.data());
  }

  Future<void> saveCatalogDisplaySettings(
    CatalogDisplaySettings settings,
  ) async {
    await _db
        .collection(_meta)
        .doc(_catalogDisplayDoc)
        .set(settings.toMap(), SetOptions(merge: true));
  }

  static const _shopSettingsDoc = 'shop_settings';

  Stream<ShopSettings> watchShopSettings() {
    return _db
        .collection(_meta)
        .doc(_shopSettingsDoc)
        .snapshots()
        .map((doc) => ShopSettings.fromMap(doc.data()));
  }

  Future<ShopSettings> getShopSettings() async {
    final doc = await _db.collection(_meta).doc(_shopSettingsDoc).get();
    return ShopSettings.fromMap(doc.data());
  }

  Future<void> saveShopSettings(ShopSettings settings) async {
    await _db
        .collection(_meta)
        .doc(_shopSettingsDoc)
        .set(settings.toMap(), SetOptions(merge: true));
  }

  Future<void> setOnlineMode(bool online) async {
    final current = await getShopSettings();
    await saveShopSettings(current.copyWith(onlineMode: online));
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
    await _syncProductCodeCounterIfNeeded();
    final rates = await getRates();
    final priced = product.withRecalculatedPrice(rates);

    // Allocate ID in a small transaction (avoid huge image payloads in tx).
    final code = await _db.runTransaction((tx) async {
      final snap = await tx.get(_productCodeCounterRef);
      final last = (snap.data()?['last'] as num?)?.toInt() ?? 0;
      final next = last + 1;
      if (next > _maxProductCodeNum) {
        throw StateError('Product ID limit reached (SJ-999999)');
      }
      tx.set(_productCodeCounterRef, {'last': next});
      return formatProductCode(next);
    });

    final productRef = _db.collection(_products).doc();
    final payload = {
      ...priced.toMap(),
      'productCode': code,
      'createdAt': FieldValue.serverTimestamp(),
    };

    try {
      await productRef.set(payload);
    } on FirebaseException catch (e) {
      if (e.code == 'invalid-argument' ||
          (e.message ?? '').toLowerCase().contains('size')) {
        throw Exception(
          'Product image is too large to save. '
          'Use Enhance mode or a smaller photo, then try again.',
        );
      }
      rethrow;
    }
    return productRef.id;
  }

  Future<void> updateProduct(ProductModel product) async {
    // Product ID (productCode) is immutable after create.
    // Save the form values as-is (including manual price when auto-price is off).
    final existing = await _db.collection(_products).doc(product.id).get();
    final existingCode =
        (existing.data()?['productCode'] as String?)?.trim() ?? '';
    final lockedCode =
        existingCode.isNotEmpty ? existingCode : product.productCode;
    await _db.collection(_products).doc(product.id).set({
      ...product.toMap(),
      'productCode': lockedCode,
    });
  }

  Future<void> deleteProduct(String id) async {
    await _db.collection(_products).doc(id).delete();
  }

  Future<void> setProductSeedKey(String productId, String seedKey) async {
    await _db.collection(_products).doc(productId).update({
      'seedKey': seedKey.trim().toLowerCase(),
    });
  }

  /// Deletes every product document and resets the SJ-###### counter to 0.
  Future<void> clearAllProducts() async {
    while (true) {
      final snap = await _db.collection(_products).limit(400).get();
      if (snap.docs.isEmpty) break;
      final batch = _db.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
    await _productCodeCounterRef.set({'last': 0});
  }

  bool matchesBulkFilter(
    Map<String, dynamic> data, {
    String? category,
    String? bannerType,
  }) {
    if (category != null &&
        category.isNotEmpty &&
        category != 'All' &&
        !categoriesMatch(data['category'] as String? ?? '', category)) {
      return false;
    }
    if (bannerType != null &&
        bannerType.isNotEmpty &&
        bannerType != 'All') {
      final stored =
          ProductBannerType.normalize(data['bannerType'] as String?);
      final want = ProductBannerType.normalize(bannerType);
      if (stored.toLowerCase() != want.toLowerCase()) return false;
    }
    return true;
  }

  Future<int> countProductsMatching({
    String? category,
    String? bannerType,
  }) async {
    final snap = await _db.collection(_products).get();
    var count = 0;
    for (final doc in snap.docs) {
      if (matchesBulkFilter(
        doc.data(),
        category: category,
        bannerType: bannerType,
      )) {
        count++;
      }
    }
    return count;
  }

  Future<int> deleteProductsMatching({
    String? category,
    String? bannerType,
  }) async {
    final snap = await _db.collection(_products).get();
    final refs = <DocumentReference<Map<String, dynamic>>>[];
    for (final doc in snap.docs) {
      if (matchesBulkFilter(
        doc.data(),
        category: category,
        bannerType: bannerType,
      )) {
        refs.add(doc.reference);
      }
    }
    for (var i = 0; i < refs.length; i += 400) {
      final batch = _db.batch();
      final end = (i + 400 < refs.length) ? i + 400 : refs.length;
      for (var j = i; j < end; j++) {
        batch.delete(refs[j]);
      }
      await batch.commit();
    }
    return refs.length;
  }

  /// Patch matching products. Recalculates price when pricing fields change.
  Future<int> bulkUpdateProductsMatching({
    String? category,
    String? bannerType,
    required Map<String, dynamic> patch,
  }) async {
    if (patch.isEmpty) return 0;

    final snap = await _db.collection(_products).get();
    final rates = await getRates();
    final updates = <DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>{};

    for (final doc in snap.docs) {
      if (!matchesBulkFilter(
        doc.data(),
        category: category,
        bannerType: bannerType,
      )) {
        continue;
      }
      try {
        final data = Map<String, dynamic>.from(doc.data());
        final merged = <String, dynamic>{...data, ...patch};
        if (patch.containsKey('category')) {
          merged['category'] = normalizeCategory(patch['category'] as String?);
        }
        if (patch.containsKey('bannerType')) {
          merged['bannerType'] =
              ProductBannerType.normalize(patch['bannerType'] as String?);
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
          'productCode':
              lockedCode.isNotEmpty ? lockedCode : priced.productCode,
        };
      } catch (_) {
        // Skip corrupt docs.
      }
    }

    var updated = 0;
    final entries = updates.entries.toList();
    for (var i = 0; i < entries.length; i += 400) {
      final batch = _db.batch();
      final end = (i + 400 < entries.length) ? i + 400 : entries.length;
      for (var j = i; j < end; j++) {
        batch.update(entries[j].key, entries[j].value);
        updated++;
      }
      await batch.commit();
    }
    return updated;
  }

  Future<void> seedIfEmpty() {
    return _seedInFlight ??= _runSeedIfEmpty();
  }

  /// Demo ring seed — disabled (inventory is managed manually).
  Future<void> seedNormalDemoRingsOnce() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_normalRingsSeedKey, true);
  }

  /// Demo / full wipe seed — disabled. Products are read from Firestore only.
  Future<void> seedCoinsInventoryOnce() async {}

  /// Legacy one-shot patches — disabled.
  Future<void> ensureCoinCharges() async {}

  /// Legacy one-shot patches — disabled.
  Future<void> ensureCoinPurityLabel() async {}

  /// Adds only missing coins (no clear). Runs once per device, then never again.
  Future<void> addMissingCoinsOnce() {
    return _missingCoinsInFlight ??= _runAddMissingCoins();
  }

  Future<void> _runAddMissingCoins() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_coinsMissingFillKey) == true) return;

    final snap = await _db.collection(_products).get();
    final existingKeys = <String>{};
    for (final doc in snap.docs) {
      final data = doc.data();
      final category = ProductModel.normalizeCategory(
        data['category'] as String? ?? '',
      );
      if (!categoriesMatch(category, 'Coins')) continue;
      final desc = (data['description'] as String? ?? '').trim().toLowerCase();
      final seedKey = (data['seedKey'] as String? ?? '').trim().toLowerCase();
      final w = (data['weightGrams'] as num?)?.toDouble() ?? 0;
      if (desc.isNotEmpty) {
        existingKeys.add(desc);
        existingKeys.add(_coinFingerprint(desc, w));
      }
      if (seedKey.isNotEmpty) existingKeys.add(seedKey);
    }

    final storage = StorageService();
    var added = 0;
    for (final coin in _coinInventory) {
      final descKey = coin.description.trim().toLowerCase();
      final assetKey = coin.asset.split('/').last.toLowerCase();
      final fp = _coinFingerprint(coin.description, coin.weightGrams);
      if (existingKeys.contains(descKey) ||
          existingKeys.contains(assetKey) ||
          existingKeys.contains(fp)) {
        continue;
      }

      final data = await rootBundle.load(coin.asset);
      final compressed = await compressForFirestore(data.buffer.asUint8List());
      final imageUrl = await storage.uploadImage(
        bytes: compressed,
        folder: 'products',
      );
      final id = await createProduct(
        ProductModel(
          id: '',
          description: coin.description,
          category: 'Coins',
          forAudience: 'B',
          price: 0,
          weightGrams: coin.weightGrams,
          wastagePercent: 0,
          discountPercent: 0,
          makingCharges: 1000,
          metal: 'Gold',
          purity: ProductPurity.pure24And916,
          carat: ProductPurity.caratFor(ProductPurity.pure24And916),
          imageUrl: imageUrl,
          fullImageUrl: imageUrl,
          imageEmoji: '🪙',
          bannerType: ProductBannerType.normal,
        ),
      );
      await _db.collection(_products).doc(id).update({'seedKey': assetKey});
      existingKeys.add(descKey);
      existingKeys.add(assetKey);
      existingKeys.add(fp);
      added++;
    }

    await prefs.setBool(_coinsMissingFillKey, true);
    // Ignore unused in release; useful in debug.
    assert(() {
      // ignore: avoid_print
      print('addMissingCoinsOnce: added $added coin(s)');
      return true;
    }());
  }

  static const _coinInventory = <_CoinSeed>[
    _CoinSeed(asset: 'assets/images/coins/coin_1g_01_lakshmi.png', description: '1g Pure 24 ct Lakshmi gold coin', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/coins/coin_1g_02_name_saamy.png', description: '1g Pure 24 ct Saamy name gold coin', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/coins/coin_1g_03_om.png', description: '1g Pure 24 ct Om gold coin', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/coins/coin_1g_04_lotus.png', description: '1g Pure 24 ct Lotus gold coin', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/coins/coin_1g_05_peacock.png', description: '1g Pure 24 ct Peacock gold coin', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/coins/coin_1g_06_ganesh.png', description: '1g Pure 24 ct Ganesh gold coin', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/coins/coin_1g_07_heart_filigree.png', description: '1g Pure 24 ct Heart filigree gold coin', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/coins/coin_1g_08_sunburst.png', description: '1g Pure 24 ct Sunburst gold coin', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/coins/coin_1g_09_kalash.png', description: '1g Pure 24 ct Kalash gold coin', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/coins/coin_1g_10_rose.png', description: '1g Pure 24 ct Rose gold coin', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/coins/coin_2g_01_lakshmi.png', description: '2g Pure 24 ct Lakshmi gold coin', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/coins/coin_2g_02_name_puregold.png', description: '2g Pure 24 ct Pure Gold name coin', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/coins/coin_2g_03_jaali.png', description: '2g Pure 24 ct Jaali gold coin', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/coins/coin_2g_04_shankha.png', description: '2g Pure 24 ct Shankha gold coin', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/coins/coin_2g_05_mandala.png', description: '2g Pure 24 ct Mandala gold coin', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/coins/coin_2g_06_meen.png', description: '2g Pure 24 ct Meen (fish) gold coin', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/coins/coin_2g_07_infinity.png', description: '2g Pure 24 ct Infinity gold coin', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/coins/coin_2g_08_name_goodluck.png', description: '2g Pure 24 ct Good Luck name gold coin', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/coins/coin_2g_09_peacock_pair.png', description: '2g Pure 24 ct Peacock pair gold coin', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/coins/coin_2g_10_starburst.png', description: '2g Pure 24 ct Starburst gold coin', weightGrams: 2),
  ];

  /// Adds only missing baby rings (no clear). Runs once per device, then never again.
  Future<void> addMissingBabyRingsOnce() {
    return _missingBabyRingsInFlight ??= _runAddMissingBabyRings();
  }

  Future<void> _runAddMissingBabyRings() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_babyRingsMissingFillKey) == true) return;

    final snap = await _db.collection(_products).get();
    final existingKeys = <String>{};
    for (final doc in snap.docs) {
      final data = doc.data();
      final category = ProductModel.normalizeCategory(
        data['category'] as String? ?? '',
      );
      if (!categoriesMatch(category, 'Rings')) continue;
      final desc = (data['description'] as String? ?? '').trim().toLowerCase();
      final seedKey = (data['seedKey'] as String? ?? '').trim().toLowerCase();
      final w = (data['weightGrams'] as num?)?.toDouble() ?? 0;
      if (desc.isNotEmpty) {
        existingKeys.add(desc);
        existingKeys.add(_babyRingFingerprint(desc, w));
      }
      if (seedKey.isNotEmpty) existingKeys.add(seedKey);
    }

    final storage = StorageService();
    var added = 0;
    for (final ring in _babyRingInventory) {
      final descKey = ring.description.trim().toLowerCase();
      final assetKey = ring.asset.split('/').last.toLowerCase();
      final fp = _babyRingFingerprint(ring.description, ring.weightGrams);
      if (existingKeys.contains(descKey) ||
          existingKeys.contains(assetKey) ||
          existingKeys.contains(fp)) {
        continue;
      }

      final data = await rootBundle.load(ring.asset);
      final compressed = await compressForFirestore(data.buffer.asUint8List());
      final imageUrl = await storage.uploadImage(
        bytes: compressed,
        folder: 'products',
      );
      final id = await createProduct(
        ProductModel(
          id: '',
          description: ring.description,
          category: 'Rings',
          forAudience: ProductAudience.kids.code,
          price: 0,
          weightGrams: ring.weightGrams,
          wastagePercent: 12,
          discountPercent: 0,
          makingCharges: 1000,
          metal: 'Gold',
          purity: ProductPurity.hallmark916,
          carat: ProductPurity.caratFor(ProductPurity.hallmark916),
          imageUrl: imageUrl,
          fullImageUrl: imageUrl,
          imageEmoji: '💍',
          bannerType: ProductBannerType.normal,
        ),
      );
      await _db.collection(_products).doc(id).update({'seedKey': assetKey});
      existingKeys.add(descKey);
      existingKeys.add(assetKey);
      existingKeys.add(fp);
      added++;
    }

    await prefs.setBool(_babyRingsMissingFillKey, true);
    assert(() {
      // ignore: avoid_print
      print('addMissingBabyRingsOnce: added $added baby ring(s)');
      return true;
    }());
  }

  /// Sets For = Kids and purity = 916 22ct Hallmark on baby rings. Once per device.
  Future<void> ensureBabyRingsKidsAudienceOnce() {
    return _babyRingsKidsAudienceInFlight ??= _runEnsureBabyRingsKidsAudience();
  }

  Future<void> _runEnsureBabyRingsKidsAudience() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_babyRingsKidsAudienceKey) == true) return;

    final seedKeys = {
      for (final ring in _babyRingInventory)
        ring.asset.split('/').last.toLowerCase(),
    };
    final descKeys = {
      for (final ring in _babyRingInventory)
        ring.description.trim().toLowerCase(),
    };

    final snap = await _db.collection(_products).get();
    final batch = _db.batch();
    var updated = 0;
    for (final doc in snap.docs) {
      final data = doc.data();
      final category = ProductModel.normalizeCategory(
        data['category'] as String? ?? '',
      );
      if (!categoriesMatch(category, 'Rings')) continue;
      final seedKey = (data['seedKey'] as String? ?? '').trim().toLowerCase();
      final desc = (data['description'] as String? ?? '').trim().toLowerCase();
      final isBaby = seedKeys.contains(seedKey) ||
          descKeys.contains(desc) ||
          desc.contains('baby gold') ||
          desc.contains('baby ring');
      if (!isBaby) continue;
      final currentFor =
          (data['forAudience'] as String? ?? '').trim().toUpperCase();
      final currentPurity = ProductPurity.normalize(
        data['purity'] as String?,
        fallbackCarat: '${data['carat'] ?? ''}',
      );
      final needsFor = currentFor != ProductAudience.kids.code;
      final needsPurity = currentPurity != ProductPurity.hallmark916;
      if (!needsFor && !needsPurity) continue;
      batch.update(doc.reference, {
        if (needsFor) 'forAudience': ProductAudience.kids.code,
        if (needsPurity) ...{
          'purity': ProductPurity.hallmark916,
          'carat': ProductPurity.caratFor(ProductPurity.hallmark916),
        },
      });
      updated++;
    }
    if (updated > 0) await batch.commit();

    await prefs.setBool(_babyRingsKidsAudienceKey, true);
    assert(() {
      // ignore: avoid_print
      print('ensureBabyRingsKidsAudienceOnce: updated $updated');
      return true;
    }());
  }

  static const _babyRingInventory = <_CoinSeed>[
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_1g_01_plain_round.png', description: '1g baby gold plain round ring', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_1g_02_tv_ring.png', description: '1g baby gold TV ring', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_1g_03_initial_A.png', description: '1g baby gold initial A ring', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_1g_04_initial_shape_S.png', description: '1g baby gold initial shape S ring', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_1g_05_name_shape.png', description: '1g baby gold name shape ring', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_1g_06_heart_cute.png', description: '1g baby gold heart ring', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_1g_07_butterfly.png', description: '1g baby gold butterfly ring', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_1g_08_star.png', description: '1g baby gold star ring', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_1g_09_traditional_floral.png', description: '1g baby gold traditional floral ring', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_1g_10_initial_K.png', description: '1g baby gold initial K ring', weightGrams: 1),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_2g_01_plain_round.png', description: '2g baby gold plain round ring', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_2g_02_tv_ring.png', description: '2g baby gold TV ring', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_2g_03_initial_R.png', description: '2g baby gold initial R ring', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_2g_04_initial_shape_M.png', description: '2g baby gold initial shape M ring', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_2g_05_name_shape.png', description: '2g baby gold name shape ring', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_2g_06_teddy_cute.png', description: '2g baby gold teddy ring', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_2g_07_elephant.png', description: '2g baby gold elephant ring', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_2g_08_flower.png', description: '2g baby gold flower ring', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_2g_09_traditional_tv_floral.png', description: '2g baby gold traditional TV floral ring', weightGrams: 2),
    _CoinSeed(asset: 'assets/images/baby_rings/baby_ring_2g_10_initial_V.png', description: '2g baby gold initial V ring', weightGrams: 2),
  ];

  /// Adds only missing Antique Harams (no clear). Runs once per device.
  Future<void> addMissingAntiqueHaramsOnce() {
    return _missingAntiqueHaramsInFlight ??= _runAddMissingAntiqueHarams();
  }

  Future<void> _runAddMissingAntiqueHarams() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_antiqueHaramsMissingFillKey) == true) return;

    final snap = await _db.collection(_products).get();
    final existingKeys = <String>{};
    for (final doc in snap.docs) {
      final data = doc.data();
      final category = ProductModel.normalizeCategory(
        data['category'] as String? ?? '',
      );
      if (!categoriesMatch(category, 'Antique Haram')) continue;
      final desc = (data['description'] as String? ?? '').trim().toLowerCase();
      final seedKey = (data['seedKey'] as String? ?? '').trim().toLowerCase();
      final w = (data['weightGrams'] as num?)?.toDouble() ?? 0;
      if (desc.isNotEmpty) {
        existingKeys.add(desc);
        existingKeys.add(_antiqueHaramFingerprint(desc, w));
      }
      if (seedKey.isNotEmpty) existingKeys.add(seedKey);
    }

    final storage = StorageService();
    var added = 0;
    for (final haram in _antiqueHaramInventory) {
      final descKey = haram.description.trim().toLowerCase();
      final assetKey = haram.asset.split('/').last.toLowerCase();
      final fp = _antiqueHaramFingerprint(haram.description, haram.weightGrams);
      if (existingKeys.contains(descKey) ||
          existingKeys.contains(assetKey) ||
          existingKeys.contains(fp)) {
        continue;
      }

      final data = await rootBundle.load(haram.asset);
      final compressed = await compressForFirestore(data.buffer.asUint8List());
      final imageUrl = await storage.uploadImage(
        bytes: compressed,
        folder: 'products',
      );
      final id = await createProduct(
        ProductModel(
          id: '',
          description: haram.description,
          category: 'Antique Haram',
          forAudience: ProductAudience.women.code,
          price: 0,
          weightGrams: haram.weightGrams,
          wastagePercent: 9,
          discountPercent: 0,
          makingCharges: 1000,
          metal: 'Gold',
          purity: ProductPurity.hallmark916,
          carat: ProductPurity.caratFor(ProductPurity.hallmark916),
          imageUrl: imageUrl,
          fullImageUrl: imageUrl,
          imageEmoji: '📿',
          bannerType: ProductBannerType.normal,
        ),
      );
      await _db.collection(_products).doc(id).update({'seedKey': assetKey});
      existingKeys.add(descKey);
      existingKeys.add(assetKey);
      existingKeys.add(fp);
      added++;
    }

    await prefs.setBool(_antiqueHaramsMissingFillKey, true);
    assert(() {
      // ignore: avoid_print
      print('addMissingAntiqueHaramsOnce: added $added antique haram(s)');
      return true;
    }());
  }

  static const _antiqueHaramInventory = <_CoinSeed>[
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_01_rich_floral.png', description: '80g Antique Haram rich floral', weightGrams: 80),
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_02_temple_dense.png', description: '80g Antique Haram temple dense', weightGrams: 80),
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_03_multi_coin.png', description: '80g Antique Haram multi coin', weightGrams: 80),
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_04_layered.png', description: '80g Antique Haram layered', weightGrams: 80),
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_05_peacock_mango.png', description: '80g Antique Haram peacock mango', weightGrams: 80),
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_06_rose.png', description: '80g Antique Haram rose', weightGrams: 80),
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_07_twisted_multi.png', description: '80g Antique Haram twisted multi', weightGrams: 80),
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_08_lakshmi.png', description: '80g Antique Haram Lakshmi', weightGrams: 80),
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_09_leaf_vine.png', description: '80g Antique Haram leaf vine', weightGrams: 80),
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_10_ball_pipe.png', description: '80g Antique Haram ball pipe', weightGrams: 80),
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_11_heart.png', description: '80g Antique Haram heart', weightGrams: 80),
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_12_jhumka.png', description: '80g Antique Haram jhumka', weightGrams: 80),
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_13_box_chain.png', description: '80g Antique Haram box chain', weightGrams: 80),
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_14_butterfly_floral.png', description: '80g Antique Haram butterfly floral', weightGrams: 80),
    _CoinSeed(asset: 'assets/images/antique_harams/haram_80g_15_wave.png', description: '80g Antique Haram wave', weightGrams: 80),
  ];

  Future<void> _runSeedIfEmpty() async {
    await _seedRatesIfEmpty();
    // Demo product seed disabled — inventory uploads only.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_normalRingsSeedKey, true);
    if (prefs.getBool(_maintenancePrefsKey) == true) return;

    await _backfillMissingFields();
    await ensureSequentialProductCodes();
    await recalculateAllProductPrices();
    await prefs.setBool(_maintenancePrefsKey, true);
  }

  /// Ensures all products use SJ-000001 … SJ-NNNNNN with no gaps.
  /// Next new product continues after the last number.
  Future<void> ensureSequentialProductCodes() =>
      _renumberAllProductCodesSequential();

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
      final existingBanner = (data['bannerType'] as String?)?.trim() ?? '';
      if (existingBanner.isEmpty) {
        // Existing products without a type → Best Sellers.
        patch['bannerType'] = ProductBannerType.bestSellers;
      }
      final carat = (data['carat'] as String?)?.trim() ?? '';
      final normalized = ProductService.normalizeCarat(carat);
      if (carat.isEmpty || carat != normalized) {
        patch['carat'] = normalized;
      }
      final purityRaw = (data['purity'] as String?)?.trim() ?? '';
      final purityNorm = ProductPurity.normalize(
        purityRaw,
        fallbackCarat: normalized,
      );
      if (purityRaw != purityNorm) {
        patch['purity'] = purityNorm;
        patch['carat'] = ProductPurity.caratFor(purityNorm);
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

  /// Reassigns every product to SJ-000001, SJ-000002, … (no gaps).
  /// Order among existing products is shuffled once when renumbering is needed;
  /// the counter is set so the next new product continues the sequence.
  Future<void> _renumberAllProductCodesSequential() async {
    final snap = await _db.collection(_products).get();
    if (snap.docs.isEmpty) {
      await _productCodeCounterRef.set({'last': 0});
      return;
    }

    final docs = List<QueryDocumentSnapshot<Map<String, dynamic>>>.from(
      snap.docs,
    );
    final count = docs.length;
    if (count > _maxProductCodeNum) {
      throw StateError('Product ID limit reached (SJ-999999)');
    }

    final expected = {
      for (var i = 1; i <= count; i++) formatProductCode(i).toUpperCase(),
    };
    final padded = RegExp(r'^SJ-\d{6}$', caseSensitive: false);
    final actual = <String>{};
    var allPaddedUnique = true;
    for (final doc in docs) {
      final code = (doc.data()['productCode'] as String?)?.trim() ?? '';
      if (!padded.hasMatch(code)) {
        allPaddedUnique = false;
        break;
      }
      final key = code.toUpperCase();
      if (!actual.add(key)) {
        allPaddedUnique = false;
        break;
      }
    }

    final alreadySequential =
        allPaddedUnique &&
        actual.length == count &&
        expected.every(actual.contains);

    if (alreadySequential) {
      await _productCodeCounterRef.set({'last': count});
      return;
    }

    docs.shuffle(Random());

    WriteBatch? batch;
    var ops = 0;
    Future<void> flush({bool force = false}) async {
      if (batch == null) return;
      if (!force && ops < 400) return;
      await batch!.commit();
      batch = null;
      ops = 0;
    }

    for (var i = 0; i < docs.length; i++) {
      batch ??= _db.batch();
      batch!.update(docs[i].reference, {
        'productCode': formatProductCode(i + 1),
      });
      ops++;
      await flush();
    }
    batch ??= _db.batch();
    batch!.set(_productCodeCounterRef, {'last': count});
    ops++;
    await flush(force: true);
  }

  String _guessAudience(String name, String category) {
    final lower = name.toLowerCase();
    if (lower.contains('baby') || lower.contains('kid')) {
      return ProductAudience.kids.code;
    }
    if (lower.contains('men') || lower.contains('mens')) {
      return ProductAudience.men.code;
    }
    if (lower.contains('bridal') ||
        lower.contains('anklet') ||
        category == 'Anklets') {
      return ProductAudience.women.code;
    }
    return ProductAudience.both.code;
  }

  static String _babyRingFingerprint(String description, double weightGrams) {
    final cleaned = description
        .toLowerCase()
        .replaceAll('baby gold', '')
        .replaceAll('baby', '')
        .replaceAll('gold', '')
        .replaceAll('ring', '')
        .replaceAll(RegExp(r'\d+\s*g'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return 'baby|${weightGrams.toStringAsFixed(0)}|$cleaned';
  }

  static String _antiqueHaramFingerprint(
    String description,
    double weightGrams,
  ) {
    final cleaned = description
        .toLowerCase()
        .replaceAll('antique haram', '')
        .replaceAll('antique', '')
        .replaceAll('haram', '')
        .replaceAll('gold', '')
        .replaceAll(RegExp(r'\d+\s*g'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return 'haram|${weightGrams.toStringAsFixed(0)}|$cleaned';
  }

  /// Stable match key: weight + distinctive name words.
  static String _coinFingerprint(String description, double weightGrams) {
    final cleaned = description
        .toLowerCase()
        .replaceAll('pure 24 ct', '')
        .replaceAll('pure 24ct', '')
        .replaceAll('24ct/916', '')
        .replaceAll('gold coin', '')
        .replaceAll('name coin', 'name')
        .replaceAll(RegExp(r'\d+\s*g'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return '${weightGrams.toStringAsFixed(0)}|$cleaned';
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

}

class _CoinSeed {
  const _CoinSeed({
    required this.asset,
    required this.description,
    required this.weightGrams,
  });

  final String asset;
  final String description;
  final double weightGrams;
}

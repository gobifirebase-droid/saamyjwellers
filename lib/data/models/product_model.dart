import 'package:sj_app/data/models/soft_delete.dart';

/// Who a product is targeted at. M = Men, W = Women, B = Both, K = Kids.
enum ProductAudience {
  men('M', 'Men'),
  women('W', 'Women'),
  both('B', 'Both'),
  kids('K', 'Kids');

  const ProductAudience(this.code, this.label);
  final String code;
  final String label;

  static ProductAudience fromCode(String? value) {
    final v = (value ?? 'B').trim().toUpperCase();
    return ProductAudience.values.firstWhere(
      (e) => e.code == v || e.name.toLowerCase() == v.toLowerCase(),
      orElse: () => ProductAudience.both,
    );
  }
}

/// A jewellery catalog item. Prices are always derived from live metal
/// rates via [priceFromRates] / [catalogPriceFor]; [price] is the last
/// computed value cached on the document for fast reads.
class ProductModel {
  final String id;
  /// Business product id shown in UI (e.g. SJ-000123).
  final String productCode;
  final String description;
  final String category;
  final String forAudience;
  final double price;
  final double weightGrams;
  final double wastagePercent;
  final double discountPercent;
  final double makingCharges;
  final String metal;
  /// Display purity: see [ProductPurity].
  final String purity;
  /// Rate lookup key (24 / 22 / 18) derived from [purity].
  final String carat;
  final String imageUrl;
  /// Full / pre-crop image shown on hover or zoom (card uses [imageUrl]).
  final String fullImageUrl;
  final String imageEmoji;
  /// Normal = catalog only; any other value links the product to a home banner.
  final String bannerType;
  /// When true, hovering the catalog card keeps the cropped preview framing.
  final bool hoverLikePreview;
  final bool inStock;
  /// When Store control “product Buy / Enquire override” is ON, this flag
  /// decides Buy (true) vs Enquire (false) for this product — in both online
  /// and offline store mode. When override is OFF, store mode applies to all.
  final bool allowBuyWhenOffline;
  /// Soft-delete timestamp; null = live (shown in catalog).
  final DateTime? deletedAt;

  const ProductModel({
    required this.id,
    this.productCode = '',
    required this.description,
    required this.category,
    this.forAudience = 'B',
    required this.price,
    required this.weightGrams,
    this.wastagePercent = 0,
    this.discountPercent = 0,
    this.makingCharges = 0,
    required this.metal,
    required this.purity,
    this.carat = '22',
    this.imageUrl = '',
    this.fullImageUrl = '',
    this.imageEmoji = '💎',
    this.bannerType = ProductBannerType.normal,
    this.hoverLikePreview = false,
    this.inStock = true,
    this.allowBuyWhenOffline = false,
    this.deletedAt,
  });

  bool get isDeleted => SoftDelete.isDeleted(deletedAt);

  /// Normalizes stored values like "22ct" to "22".
  static String normalizeCarat(String? value) {
    final raw = (value ?? '').trim().toLowerCase();
    if (raw.contains('24')) return '24';
    if (raw.contains('18')) return '18';
    if (raw.contains('22') || raw.contains('916') || raw.isEmpty) return '22';
    if (raw == '24' || raw == '22' || raw == '18') return raw;
    return '22';
  }

  /// Short badge text for catalog cards.
  String get purityBadge {
    if (ProductPurity.isPure24And916(purity)) return '24/916';
    if (ProductPurity.isPure24(purity) || carat.contains('24')) return '24';
    return '916';
  }

  String get purityDisplay => ProductPurity.displayLabel(purity);

  bool get hasImage => imageUrl.trim().isNotEmpty;

  bool get isCatalogOnly => ProductBannerType.isNormal(bannerType);

  String get catalogFullImageUrl {
    final full = fullImageUrl.trim();
    return full.isNotEmpty ? full : imageUrl;
  }

  String get displayProductId {
    final code = productCode.trim();
    return code.isNotEmpty ? code : id;
  }

  ProductAudience get audience => ProductAudience.fromCode(forAudience);

  String get forLabel => audience.label;

  /// Pre-discount total from a live rate using this product's purity/carat:
  /// (rate × weight) + wastage% of (rate × weight) + making charges.
  double priceFromRates(MetalRates rates) {
    final rateCarat = carat.isNotEmpty ? carat : ProductPurity.caratFor(purity);
    return rates.estimatePrice(
      weightGrams: weightGrams,
      wastagePercent: wastagePercent,
      metal: metal,
      carat: rateCarat,
      purity: purity,
      makingCharges: makingCharges,
    );
  }

  /// Catalog display total for the 916/24ct toggle. Applies discount the
  /// same way as [finalPrice].
  double catalogPriceFor(MetalRates rates, {required bool pure24}) {
    final total = rates.estimatePrice(
      weightGrams: weightGrams,
      wastagePercent: wastagePercent,
      metal: metal,
      carat: pure24 ? '24' : '22',
      purity: pure24 ? ProductPurity.pure24 : ProductPurity.hallmark916,
      makingCharges: makingCharges,
    );
    final d = discountPercent.clamp(0, 100);
    return total * (1 - d / 100);
  }

  /// Stored [price] after discount %.
  double get finalPrice {
    final d = discountPercent.clamp(0, 100);
    return price * (1 - d / 100);
  }

  ProductModel withRecalculatedPrice(MetalRates rates) {
    return copyWith(price: priceFromRates(rates));
  }

  ProductModel copyWith({
    String? productCode,
    String? description,
    String? category,
    String? forAudience,
    double? price,
    double? weightGrams,
    double? wastagePercent,
    double? discountPercent,
    double? makingCharges,
    String? metal,
    String? purity,
    String? carat,
    String? imageUrl,
    String? fullImageUrl,
    String? imageEmoji,
    String? bannerType,
    bool? hoverLikePreview,
    bool? inStock,
    bool? allowBuyWhenOffline,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return ProductModel(
      id: id,
      productCode: productCode ?? this.productCode,
      description: description ?? this.description,
      category: category ?? this.category,
      forAudience: forAudience ?? this.forAudience,
      price: price ?? this.price,
      weightGrams: weightGrams ?? this.weightGrams,
      wastagePercent: wastagePercent ?? this.wastagePercent,
      discountPercent: discountPercent ?? this.discountPercent,
      makingCharges: makingCharges ?? this.makingCharges,
      metal: metal ?? this.metal,
      purity: purity ?? this.purity,
      carat: carat ?? this.carat,
      imageUrl: imageUrl ?? this.imageUrl,
      fullImageUrl: fullImageUrl ?? this.fullImageUrl,
      imageEmoji: imageEmoji ?? this.imageEmoji,
      bannerType: bannerType ?? this.bannerType,
      hoverLikePreview: hoverLikePreview ?? this.hoverLikePreview,
      inStock: inStock ?? this.inStock,
      allowBuyWhenOffline: allowBuyWhenOffline ?? this.allowBuyWhenOffline,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'productCode': productCode,
      'description': description,
      'category': category,
      'forAudience': forAudience,
      'price': price,
      'weightGrams': weightGrams,
      'wastagePercent': wastagePercent,
      'discountPercent': discountPercent,
      'makingCharges': makingCharges,
      'metal': metal,
      'purity': ProductPurity.normalize(purity),
      'carat': carat.isEmpty ? ProductPurity.caratFor(purity) : carat,
      'imageUrl': imageUrl,
      'fullImageUrl': fullImageUrl,
      'imageEmoji': imageEmoji,
      'bannerType': ProductBannerType.normalize(bannerType),
      'hoverLikePreview': hoverLikePreview,
      'inStock': inStock,
      'allowBuyWhenOffline': allowBuyWhenOffline,
      if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
    };
  }

  /// Canonical category label (e.g. "Necklace" -> "Necklaces").
  static String normalizeCategory(String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return 'Rings';
    const known = [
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
    final key = raw.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (key.contains('antique') && key.contains('haram')) {
      return 'Antique Haram';
    }
    if (key == 'haram' || key == 'harams') return 'Antique Haram';
    if (key.contains('bridal')) return 'Bridal Sets';
    for (final c in known) {
      final ck = c.toLowerCase();
      if (ck == key) return c;
      if (ck.endsWith('s') && ck.substring(0, ck.length - 1) == key) return c;
      if (key.endsWith('s') && key.substring(0, key.length - 1) == ck) {
        return c;
      }
    }
    return raw;
  }

  factory ProductModel.fromMap(String id, Map<String, dynamic> map) {
    String str(dynamic v, [String fallback = '']) {
      if (v == null) return fallback;
      if (v is String) return v;
      return v.toString();
    }

    final purity = ProductPurity.normalize(
      str(map['purity']),
      fallbackCarat: str(map['carat']),
    );
    return ProductModel(
      id: id,
      productCode: str(map['productCode']),
      description: str(map['description']),
      category: ProductModel.normalizeCategory(str(map['category'])),
      forAudience: str(map['forAudience'], 'B').toUpperCase(),
      price: (map['price'] as num?)?.toDouble() ?? 0,
      weightGrams: (map['weightGrams'] as num?)?.toDouble() ?? 0,
      wastagePercent: (map['wastagePercent'] as num?)?.toDouble() ?? 0,
      discountPercent: (map['discountPercent'] as num?)?.toDouble() ?? 0,
      makingCharges: (map['makingCharges'] as num?)?.toDouble() ?? 0,
      metal: str(map['metal'], 'Gold'),
      purity: purity,
      carat: ProductModel.normalizeCarat(
        str(map['carat']).isNotEmpty
            ? str(map['carat'])
            : ProductPurity.caratFor(purity),
      ),
      imageUrl: str(map['imageUrl']),
      fullImageUrl: str(map['fullImageUrl']),
      imageEmoji: str(map['imageEmoji'], '💎'),
      bannerType: ProductBannerType.normalize(
        str(map['bannerType']),
        fallback: ProductBannerType.bestSellers,
      ),
      hoverLikePreview: map['hoverLikePreview'] as bool? ?? false,
      inStock: map['inStock'] as bool? ?? true,
      allowBuyWhenOffline: map['allowBuyWhenOffline'] as bool? ?? false,
      deletedAt: SoftDelete.parseDeletedAt(map['deletedAt']),
    );
  }
}

/// Product purity, shown in the UI in place of a raw carat number.
class ProductPurity {
  static const hallmark916 = '916 22ct Hallmark';
  static const pure24 = 'Pure 24ct Hallmark';
  /// Coin / dual option — available in both purities.
  static const pure24And916 = 'Available in both 916 22ct & pure 24 ct';

  static const options = [hallmark916, pure24, pure24And916];

  /// Compact text for tight UI (rate chip, narrow columns).
  static String shortLabel(String? value) {
    final n = normalize(value);
    if (n == pure24And916) return 'Both 916 & 24ct';
    if (n == pure24) return 'Pure 24ct';
    return '916 22ct';
  }

  static String displayLabel(String? value) => normalize(value);

  static bool isPure24And916(String? value) {
    final key = (value ?? '').toLowerCase().trim();
    if (key.isEmpty) return false;
    if (key.contains('both')) return true;
    if (key.contains('available in both')) return true;
    if (key.contains('24ct/916') ||
        key.contains('24ct/hallmark') ||
        key.contains('24/916') ||
        key.contains('24 ct / 916')) {
      return true;
    }
    // Legacy dual label: "Pure 24 ct / 916 Hallmark".
    if (key.contains('/') &&
        key.contains('916') &&
        (key.contains('24') || key.contains('pure'))) {
      return true;
    }
    return false;
  }

  static bool isPure24(String? value) {
    if (isPure24And916(value)) return false;
    final key = (value ?? '').toLowerCase();
    if (key.contains('pure 24')) return true;
    if (key.contains('24') && !key.contains('916')) return true;
    return false;
  }

  static bool is916(String? value) {
    if (isPure24And916(value) || isPure24(value)) return false;
    final key = (value ?? '').toLowerCase();
    return key.contains('916') || key.contains('22') || key.contains('hallmark');
  }

  /// Rate lookup key used with [MetalRates].
  static String caratFor(String? purity) {
    if (isPure24And916(purity) || isPure24(purity)) return '24';
    return '22';
  }

  static String normalize(String? value, {String fallbackCarat = ''}) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) {
      return ProductModel.normalizeCarat(fallbackCarat) == '24'
          ? pure24
          : hallmark916;
    }
    if (isPure24And916(raw)) return pure24And916;

    final key = raw.toLowerCase();
    if (key.contains('pure 24') ||
        (key.contains('24') && !key.contains('916') && !key.contains('22'))) {
      return pure24;
    }
    if (key.contains('916') ||
        key.contains('22') ||
        key == '22k' ||
        key.contains('hallmark') ||
        key.contains('18')) {
      return hallmark916;
    }
    return ProductModel.normalizeCarat(fallbackCarat) == '24'
        ? pure24
        : hallmark916;
  }
}

/// Shared product <-> home-banner linking types.
class ProductBannerType {
  static const normal = 'Normal';
  static const bestSellers = 'Best Sellers';
  static const trending = 'Trending Products';
  static const lightweight = 'Lightweight Models';
  static const festival = 'Festival Offers';
  static const kids = 'Kids';
  static const bridal = 'Bridal';
  static const antique = 'Antique';

  /// Choices shown on the product form (includes Normal).
  static const productChoices = [
    normal,
    bestSellers,
    trending,
    lightweight,
    festival,
    kids,
    bridal,
    antique,
  ];

  /// Choices for banner documents (excludes Normal).
  static const bannerChoices = [
    bestSellers,
    trending,
    lightweight,
    festival,
    kids,
    bridal,
    antique,
  ];

  static bool isNormal(String? value) {
    final key = (value ?? '').trim().toLowerCase();
    return key.isEmpty || key == 'normal';
  }

  static String normalize(String? value, {String fallback = normal}) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return fallback;
    final key = raw.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    switch (key) {
      case 'normal':
        return normal;
      case 'best sellers':
      case 'bestsellers':
      case 'best seller':
        return bestSellers;
      case 'trending products':
      case 'trending':
        return trending;
      case 'lightweight models':
      case 'lightweight':
        return lightweight;
      case 'festival offers':
      case 'festival':
        return festival;
      case 'kids':
      case 'kids section':
      case 'kids collection':
        return kids;
      case 'bridal':
      case 'bridal collection':
      case 'bridal collections':
      case 'bridal sets':
        return bridal;
      case 'antique':
      case 'antique collection':
      case 'antique haram':
        return antique;
      default:
        for (final known in [...productChoices, ...bannerChoices]) {
          if (known.toLowerCase() == key) return known;
        }
        return raw;
    }
  }

  static bool matches(String productType, String bannerType) {
    final a = normalize(productType, fallback: '');
    final b = normalize(bannerType, fallback: '');
    if (a.isEmpty || b.isEmpty) return false;
    if (isNormal(a) || isNormal(b)) return false;
    return typeKey(a) == typeKey(b);
  }

  /// Case-insensitive key for duplicate / equality checks.
  static String typeKey(String? value) =>
      (value ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  /// Dropdown choices: optional Normal + known defaults + live Firestore types.
  static List<String> mergeChoices({
    required Iterable<String> liveTypes,
    bool includeNormal = true,
    String? ensureIncluded,
  }) {
    final byKey = <String, String>{};
    void add(String? raw) {
      final n = normalize(raw, fallback: '');
      if (n.isEmpty || isNormal(n)) return;
      byKey.putIfAbsent(typeKey(n), () => n);
    }

    for (final t in bannerChoices) {
      add(t);
    }
    for (final t in liveTypes) {
      add(t);
    }
    add(ensureIncluded);

    final list = byKey.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    if (includeNormal) return [normal, ...list];
    return list;
  }

  /// Default catalog "For" audience when opening a banner collection.
  /// Kids → Kids; Bridal / Antique → Women; others → no forced filter.
  static String? defaultAudienceFor(String? bannerType) {
    final type = normalize(bannerType, fallback: '');
    final key = typeKey(type);
    if (type == kids || key.contains('kid')) {
      return ProductAudience.kids.code;
    }
    if (type == bridal ||
        type == antique ||
        key.contains('bridal') ||
        key.contains('antique')) {
      return ProductAudience.women.code;
    }
    return null;
  }
}

/// Live gold/silver rates per gram, as configured by the admin.
class MetalRates {
  final double gold24kPerGram;
  final double gold22kPerGram;
  final double gold18kPerGram;
  final double silverPerGram;
  final DateTime updatedAt;

  const MetalRates({
    this.gold24kPerGram = 0,
    required this.gold22kPerGram,
    required this.gold18kPerGram,
    required this.silverPerGram,
    required this.updatedAt,
  });

  /// 22K = 24K x 22/24, 18K = 24K x 18/24.
  factory MetalRates.from24k({
    required double gold24kPerGram,
    required double silverPerGram,
    DateTime? updatedAt,
  }) {
    final g24 = gold24kPerGram;
    return MetalRates(
      gold24kPerGram: g24,
      gold22kPerGram: g24 * 22 / 24,
      gold18kPerGram: g24 * 18 / 24,
      silverPerGram: silverPerGram,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  /// Derive 24K / 18K from a 22K rate (24 = 22×24/22, 18 = 22×18/22).
  factory MetalRates.from22k({
    required double gold22kPerGram,
    required double silverPerGram,
    DateTime? updatedAt,
  }) {
    final g22 = gold22kPerGram;
    return MetalRates(
      gold24kPerGram: g22 * 24 / 22,
      gold22kPerGram: g22,
      gold18kPerGram: g22 * 18 / 22,
      silverPerGram: silverPerGram,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  /// Derive 24K / 22K from an 18K rate (24 = 18×24/18, 22 = 18×22/18).
  factory MetalRates.from18k({
    required double gold18kPerGram,
    required double silverPerGram,
    DateTime? updatedAt,
  }) {
    final g18 = gold18kPerGram;
    return MetalRates(
      gold24kPerGram: g18 * 24 / 18,
      gold22kPerGram: g18 * 22 / 18,
      gold18kPerGram: g18,
      silverPerGram: silverPerGram,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  factory MetalRates.defaults() =>
      MetalRates.from24k(gold24kPerGram: 7900, silverPerGram: 95);

  factory MetalRates.fromMap(Map<String, dynamic> map) {
    final g22 = (map['gold22kPerGram'] as num?)?.toDouble() ?? 7250;
    final g18 = (map['gold18kPerGram'] as num?)?.toDouble() ?? 5950;
    final g24 = (map['gold24kPerGram'] as num?)?.toDouble() ??
        (g22 > 0 ? g22 * 24 / 22 : 7900);
    return MetalRates(
      gold24kPerGram: g24,
      gold22kPerGram: g22,
      gold18kPerGram: g18,
      silverPerGram: (map['silverPerGram'] as num?)?.toDouble() ?? 95,
      updatedAt:
          DateTime.tryParse(map['updatedAt'] as String? ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'gold24kPerGram': gold24kPerGram,
        'gold22kPerGram': gold22kPerGram,
        'gold18kPerGram': gold18kPerGram,
        'silverPerGram': silverPerGram,
        'updatedAt': updatedAt.toIso8601String(),
      };

  double rateFor({required String metal, String carat = '22', String purity = ''}) {
    if (metal.toLowerCase() == 'silver') return silverPerGram;
    final fromPurity = ProductPurity.normalize(purity, fallbackCarat: carat);
    final key = carat.trim().isNotEmpty ? carat : ProductPurity.caratFor(fromPurity);
    if (key.contains('24') || ProductPurity.isPure24(purity)) {
      return gold24kPerGram;
    }
    if (key.contains('18')) return gold18kPerGram;
    return gold22kPerGram;
  }

  /// (liveRate x weight) + wastage% of (rate x weight) + making charges.
  double estimatePrice({
    required double weightGrams,
    required double wastagePercent,
    required String metal,
    String carat = '22',
    String purity = '',
    double makingCharges = 0,
  }) {
    final rate = rateFor(metal: metal, carat: carat, purity: purity);
    final metalValue = rate * weightGrams;
    final wastageValue = metalValue * (wastagePercent / 100);
    return metalValue + wastageValue + makingCharges;
  }
}

class MetalRatesHistoryEntry {
  final String id;
  final MetalRates rates;
  final String updatedBy;
  final DateTime? deletedAt;

  const MetalRatesHistoryEntry({
    required this.id,
    required this.rates,
    this.updatedBy = '',
    this.deletedAt,
  });

  bool get isDeleted => SoftDelete.isDeleted(deletedAt);

  factory MetalRatesHistoryEntry.fromMap(String id, Map<String, dynamic> map) {
    return MetalRatesHistoryEntry(
      id: id,
      rates: MetalRates.fromMap(map),
      updatedBy: map['updatedBy'] as String? ?? '',
      deletedAt: SoftDelete.parseDeletedAt(map['deletedAt']),
    );
  }
}

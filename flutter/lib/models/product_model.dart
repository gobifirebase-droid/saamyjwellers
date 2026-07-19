enum ProductAudience {
  men('M', 'Men'),
  women('W', 'Women'),
  both('B', 'Both');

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

class ProductModel {
  final String id;
  /// Business product id shown in UI (e.g. SJ-1001).
  final String productCode;
  final String description;
  final String category;
  /// M = Men, W = Women, B = Both
  final String forAudience;
  final double price;
  final double weightGrams;
  final double wastagePercent;
  final double discountPercent;
  final double makingCharges;
  final String metal;
  final String purity;
  final String imageUrl;
  final String imageEmoji;
  final bool inStock;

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
    this.imageUrl = '',
    this.imageEmoji = '💎',
    this.inStock = true,
  });

  bool get hasImage => imageUrl.trim().isNotEmpty;

  String get displayProductId {
    final code = productCode.trim();
    return code.isNotEmpty ? code : id;
  }

  ProductAudience get audience => ProductAudience.fromCode(forAudience);

  String get forLabel => audience.label;

  /// Pre-discount total from live rate:
  /// (rate × weight) + wastage% of (rate × weight) + making charges
  double priceFromRates(MetalRates rates) {
    return rates.estimatePrice(
      weightGrams: weightGrams,
      wastagePercent: wastagePercent,
      metal: metal,
      purity: purity,
      makingCharges: makingCharges,
    );
  }

  /// Stored [price] after discount %.
  double get finalPrice {
    final d = discountPercent.clamp(0, 100);
    return price * (1 - d / 100);
  }

  ProductModel withRecalculatedPrice(MetalRates rates) {
    return ProductModel(
      id: id,
      productCode: productCode,
      description: description,
      category: category,
      forAudience: forAudience,
      price: priceFromRates(rates),
      weightGrams: weightGrams,
      wastagePercent: wastagePercent,
      discountPercent: discountPercent,
      makingCharges: makingCharges,
      metal: metal,
      purity: purity,
      imageUrl: imageUrl,
      imageEmoji: imageEmoji,
      inStock: inStock,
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
      'purity': purity,
      'imageUrl': imageUrl,
      'imageEmoji': imageEmoji,
      'inStock': inStock,
    };
  }

  factory ProductModel.fromMap(String id, Map<String, dynamic> map) {
    return ProductModel(
      id: id,
      productCode: map['productCode'] as String? ?? '',
      description: map['description'] as String? ?? '',
      category: map['category'] as String? ?? '',
      forAudience: (map['forAudience'] as String? ?? 'B').toUpperCase(),
      price: (map['price'] as num?)?.toDouble() ?? 0,
      weightGrams: (map['weightGrams'] as num?)?.toDouble() ?? 0,
      wastagePercent: (map['wastagePercent'] as num?)?.toDouble() ?? 0,
      discountPercent: (map['discountPercent'] as num?)?.toDouble() ?? 0,
      makingCharges: (map['makingCharges'] as num?)?.toDouble() ?? 0,
      metal: map['metal'] as String? ?? 'Gold',
      purity: map['purity'] as String? ?? '22K',
      imageUrl: map['imageUrl'] as String? ?? '',
      imageEmoji: map['imageEmoji'] as String? ?? '💎',
      inStock: map['inStock'] as bool? ?? true,
    );
  }
}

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

  /// 22K = 24K × 22/24, 18K = 24K × 18/24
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

  factory MetalRates.defaults() => MetalRates.from24k(
        gold24kPerGram: 7900,
        silverPerGram: 95,
      );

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
      updatedAt: DateTime.tryParse(map['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'gold24kPerGram': gold24kPerGram,
        'gold22kPerGram': gold22kPerGram,
        'gold18kPerGram': gold18kPerGram,
        'silverPerGram': silverPerGram,
        'updatedAt': updatedAt.toIso8601String(),
      };

  double rateFor({required String metal, required String purity}) {
    if (metal.toLowerCase() == 'silver') return silverPerGram;
    if (purity.contains('24')) return gold24kPerGram;
    if (purity.contains('18')) return gold18kPerGram;
    return gold22kPerGram;
  }

  /// (liveRate × weight) + wastage% of (rate × weight) + making charges
  double estimatePrice({
    required double weightGrams,
    required double wastagePercent,
    required String metal,
    required String purity,
    double makingCharges = 0,
  }) {
    final rate = rateFor(metal: metal, purity: purity);
    final metalValue = rate * weightGrams;
    final wastageValue = metalValue * (wastagePercent / 100);
    return metalValue + wastageValue + makingCharges;
  }
}

class MetalRatesHistoryEntry {
  final String id;
  final MetalRates rates;
  final String updatedBy;

  const MetalRatesHistoryEntry({
    required this.id,
    required this.rates,
    this.updatedBy = '',
  });

  factory MetalRatesHistoryEntry.fromMap(String id, Map<String, dynamic> map) {
    return MetalRatesHistoryEntry(
      id: id,
      rates: MetalRates.fromMap(map),
      updatedBy: map['updatedBy'] as String? ?? '',
    );
  }
}

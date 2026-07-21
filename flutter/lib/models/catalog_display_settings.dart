/// Which product fields appear on catalog product cards (admin-controlled).
class CatalogDisplaySettings {
  const CatalogDisplaySettings(this.visible);

  final Map<String, bool> visible;

  static const productId = 'productId';
  static const description = 'description';
  static const category = 'category';
  static const forAudience = 'forAudience';
  static const weight = 'weight';
  static const wastage = 'wastage';
  static const discount = 'discount';
  static const making = 'making';
  static const metal = 'metal';
  static const purity = 'purity';
  static const bannerType = 'bannerType';
  static const total = 'total';

  /// Order used in admin UI and on catalog cards.
  static const orderedKeys = <String>[
    productId,
    description,
    category,
    forAudience,
    weight,
    purity,
    metal,
    wastage,
    discount,
    making,
    bannerType,
    total,
  ];

  static const labels = <String, String>{
    productId: 'Product id',
    description: 'Description',
    category: 'Category',
    forAudience: 'For',
    weight: 'Weight',
    purity: 'Purity',
    metal: 'Metal',
    wastage: 'Wastage',
    discount: 'Discount',
    making: 'Making charges',
    bannerType: 'Banner type',
    total: 'Total price',
  };

  /// Defaults match the previous always-on catalog lines.
  static const defaultVisibility = <String, bool>{
    productId: true,
    description: false,
    category: false,
    forAudience: true,
    weight: true,
    purity: true,
    metal: false,
    wastage: true,
    discount: true,
    making: true,
    bannerType: false,
    total: true,
  };

  factory CatalogDisplaySettings.defaults() =>
      CatalogDisplaySettings(Map<String, bool>.from(defaultVisibility));

  factory CatalogDisplaySettings.fromMap(Map<String, dynamic>? map) {
    final raw = map?['fields'];
    final fields = <String, bool>{};
    for (final key in orderedKeys) {
      if (raw is Map && raw.containsKey(key)) {
        fields[key] = raw[key] == true;
      } else {
        fields[key] = defaultVisibility[key] ?? false;
      }
    }
    return CatalogDisplaySettings(fields);
  }

  Map<String, dynamic> toMap() => {
        'fields': {
          for (final key in orderedKeys) key: isVisible(key),
        },
        'updatedAt': DateTime.now().toIso8601String(),
      };

  bool isVisible(String key) =>
      visible[key] ?? defaultVisibility[key] ?? false;

  int get visibleCount =>
      orderedKeys.where((k) => isVisible(k)).length;

  CatalogDisplaySettings copyWithField(String key, bool value) {
    final next = Map<String, bool>.from(visible);
    next[key] = value;
    return CatalogDisplaySettings(next);
  }

  /// Grid aspect ratio — fewer labels → shorter cards (higher ratio).
  double catalogAspectRatio({required bool tallCategory}) {
    final n = visibleCount;
    if (tallCategory) {
      // Tall jewellery images need more height; still scale with label count.
      return (0.58 - n * 0.022).clamp(0.28, 0.58);
    }
    // Normal cards: compact when few fields, taller when many are enabled.
    return (0.78 - n * 0.032).clamp(0.34, 0.78);
  }
}

/// A home-screen promotional banner (carousel slide).
class BannerModel {
  final String id;
  final String title;
  final String subtitle;
  /// Free-text badge / category label shown on the banner.
  final String type;
  final String imageUrl;
  final String emoji;
  final String colorHex;
  final int sortOrder;
  final bool active;

  const BannerModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.type,
    this.imageUrl = '',
    this.emoji = '✨',
    this.colorHex = '#6B1E2A',
    this.sortOrder = 0,
    this.active = true,
  });

  bool get hasImage => imageUrl.trim().isNotEmpty;

  ColorValue get color => ColorValue.parse(colorHex);

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'subtitle': subtitle,
      'type': type,
      'imageUrl': imageUrl,
      'emoji': emoji,
      'colorHex': colorHex,
      'sortOrder': sortOrder,
      'active': active,
    };
  }

  factory BannerModel.fromMap(String id, Map<String, dynamic> map) {
    return BannerModel(
      id: id,
      title: map['title'] as String? ?? '',
      subtitle: map['subtitle'] as String? ?? '',
      type: _normalizeType(map['type'] as String?),
      imageUrl: map['imageUrl'] as String? ?? '',
      emoji: map['emoji'] as String? ?? '✨',
      colorHex: map['colorHex'] as String? ?? '#6B1E2A',
      sortOrder: (map['sortOrder'] as num?)?.toInt() ?? 0,
      active: map['active'] as bool? ?? true,
    );
  }

  /// Maps legacy enum names to readable labels; otherwise keeps the stored text.
  static String _normalizeType(String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return 'Banner';
    switch (raw) {
      case 'trending':
        return 'Trending Products';
      case 'lightweight':
        return 'Lightweight Models';
      case 'festival':
        return 'Festival Offers';
      case 'bestsellers':
      case 'best_sellers':
        return 'Best Sellers';
      default:
        return raw;
    }
  }

  BannerModel copyWith({
    String? title,
    String? subtitle,
    String? type,
    String? imageUrl,
    String? emoji,
    String? colorHex,
    int? sortOrder,
    bool? active,
  }) {
    return BannerModel(
      id: id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      type: type ?? this.type,
      imageUrl: imageUrl ?? this.imageUrl,
      emoji: emoji ?? this.emoji,
      colorHex: colorHex ?? this.colorHex,
      sortOrder: sortOrder ?? this.sortOrder,
      active: active ?? this.active,
    );
  }
}

/// Tiny color helper so models don't depend on Flutter's Material import.
class ColorValue {
  const ColorValue(this.value);
  final int value;

  static ColorValue parse(String hex) {
    var cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) cleaned = 'FF$cleaned';
    return ColorValue(int.tryParse(cleaned, radix: 16) ?? 0xFF6B1E2A);
  }
}

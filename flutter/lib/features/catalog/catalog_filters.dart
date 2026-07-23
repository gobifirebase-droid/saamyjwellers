import 'package:sammy_jewellers/data/models/product_model.dart';

/// Shared catalog weight filter chips: exact grams + ranges.
class WeightPresets {
  static const exactTolerance = 0.15;

  static const choices = <({String id, String label})>[
    (id: '1', label: '1g'),
    (id: '2', label: '2g'),
    (id: '4', label: '4g'),
    (id: '8', label: '8g'),
    (id: '1-2', label: '1–2g'),
    (id: '2-4', label: '2–4g'),
    (id: '4-8', label: '4–8g'),
    (id: '8-16', label: '8–16g'),
    (id: '16-24', label: '16–24g'),
    (id: '24-40', label: '24–40g'),
    (id: '48-80', label: '48–80g'),
    (id: '80+', label: '80g+'),
  ];

  static bool matches(double grams, String? preset) {
    if (preset == null) return true;
    switch (preset) {
      case '1':
        return (grams - 1).abs() <= exactTolerance;
      case '2':
        return (grams - 2).abs() <= exactTolerance;
      case '4':
        return (grams - 4).abs() <= exactTolerance;
      case '8':
        return (grams - 8).abs() <= exactTolerance;
      case '1-2':
        return grams >= 1 && grams <= 2;
      case '2-4':
        return grams > 2 && grams <= 4;
      case '4-8':
        return grams > 4 && grams <= 8;
      case '8-16':
        return grams > 8 && grams <= 16;
      case '16-24':
        return grams > 16 && grams <= 24;
      case '24-40':
        return grams > 24 && grams <= 40;
      case '48-80':
        return grams >= 48 && grams <= 80;
      case '80+':
        return grams > 80;
      default:
        return true;
    }
  }
}

/// Men/Women also include Both so shared pieces stay visible.
bool matchesAudienceFilter(ProductModel p, String? filter) {
  if (filter == null) return true;
  final code = ProductAudience.fromCode(p.forAudience).code;
  if (filter == ProductAudience.men.code) {
    return code == ProductAudience.men.code ||
        code == ProductAudience.both.code;
  }
  if (filter == ProductAudience.women.code) {
    return code == ProductAudience.women.code ||
        code == ProductAudience.both.code;
  }
  return code == filter;
}

/// Global shop behaviour controlled from Admin.
class ShopSettings {
  const ShopSettings({this.onlineMode = true});

  /// When true, customers can place orders.
  /// When false, they submit an interest form (sales follow-up).
  final bool onlineMode;

  factory ShopSettings.defaults() => const ShopSettings(onlineMode: true);

  factory ShopSettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) return ShopSettings.defaults();
    return ShopSettings(
      onlineMode: map['onlineMode'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toMap() => {
        'onlineMode': onlineMode,
        'updatedAt': DateTime.now().toIso8601String(),
      };

  ShopSettings copyWith({bool? onlineMode}) => ShopSettings(
        onlineMode: onlineMode ?? this.onlineMode,
      );
}

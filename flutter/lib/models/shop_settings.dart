/// Global shop behaviour controlled from Admin.
class ShopSettings {
  const ShopSettings({
    this.onlineMode = true,
    this.enquiryNotifyEmail = defaultEnquiryNotifyEmail,
    this.storeContactEmail = defaultStoreContactEmail,
    this.storeContactPhone = defaultStoreContactPhone,
  });

  static const defaultEnquiryNotifyEmail = 'gobifirebase@gmail.com';
  static const defaultStoreContactEmail = 'gobifirebase@gmail.com';
  static const defaultStoreContactPhone = '0452 2415267';

  /// When true, customers can place orders.
  /// When false, they submit an enquiry form (sales follow-up).
  final bool onlineMode;

  /// Inbox for enquiry / order confirmation emails.
  final String enquiryNotifyEmail;

  /// Public store contact email shown to customers.
  final String storeContactEmail;

  /// Public store phone shown to customers.
  final String storeContactPhone;

  factory ShopSettings.defaults() => const ShopSettings();

  factory ShopSettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) return ShopSettings.defaults();
    return ShopSettings(
      onlineMode: map['onlineMode'] as bool? ?? true,
      enquiryNotifyEmail: _emailOrDefault(
        map['enquiryNotifyEmail'] as String?,
        defaultEnquiryNotifyEmail,
      ),
      storeContactEmail: _emailOrDefault(
        map['storeContactEmail'] as String?,
        defaultStoreContactEmail,
      ),
      storeContactPhone: _phoneOrDefault(
        map['storeContactPhone'] as String?,
        defaultStoreContactPhone,
      ),
    );
  }

  static String _emailOrDefault(String? value, String fallback) {
    final v = value?.trim() ?? '';
    return v.isEmpty ? fallback : v;
  }

  static String _phoneOrDefault(String? value, String fallback) {
    final v = value?.trim() ?? '';
    return v.isEmpty ? fallback : v;
  }

  Map<String, dynamic> toMap() => {
        'onlineMode': onlineMode,
        'enquiryNotifyEmail': enquiryNotifyEmail.trim(),
        'storeContactEmail': storeContactEmail.trim(),
        'storeContactPhone': storeContactPhone.trim(),
        'updatedAt': DateTime.now().toIso8601String(),
      };

  ShopSettings copyWith({
    bool? onlineMode,
    String? enquiryNotifyEmail,
    String? storeContactEmail,
    String? storeContactPhone,
  }) =>
      ShopSettings(
        onlineMode: onlineMode ?? this.onlineMode,
        enquiryNotifyEmail: enquiryNotifyEmail ?? this.enquiryNotifyEmail,
        storeContactEmail: storeContactEmail ?? this.storeContactEmail,
        storeContactPhone: storeContactPhone ?? this.storeContactPhone,
      );
}

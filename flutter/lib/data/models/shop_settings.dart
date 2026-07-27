import 'package:sammy_jewellers/data/models/product_model.dart';

/// Global shop behaviour controlled from the admin panel.
class ShopSettings {
  const ShopSettings({
    this.onlineMode = true,
    this.allowProductBuyOverride = false,
    this.homeDefaultCategory = defaultHomeCategory,
    this.enquiryNotifyEmail = defaultEnquiryNotifyEmail,
    this.orderNotifyEmail = defaultOrderNotifyEmail,
    this.storeContactEmail = defaultStoreContactEmail,
    this.storeContactPhone = defaultStoreContactPhone,
    this.emailJsServiceId = defaultEmailJsServiceId,
    this.emailJsTemplateId = defaultEmailJsTemplateId,
    this.emailJsPublicKey = defaultEmailJsPublicKey,
    this.emailJsPrivateKey = '',
  });

  static const defaultHomeCategory = 'Earrings';
  static const defaultEnquiryNotifyEmail = 'gobifirebase@gmail.com';
  static const defaultOrderNotifyEmail = 'gobifirebase@gmail.com';
  static const defaultStoreContactEmail = 'gobifirebase@gmail.com';
  static const defaultStoreContactPhone = '0452 2415267';
  static const defaultEmailJsServiceId = 'service_hcj8ps8';
  static const defaultEmailJsTemplateId = 'template_0edkta5';
  static const defaultEmailJsPublicKey = '31O44TQV9QLm_WKAl';

  /// When true, customers can place orders directly.
  /// When false, they submit an enquiry for sales follow-up instead.
  final bool onlineMode;

  /// When store is offline: if true, products marked [ProductModel.allowBuyWhenOffline]
  /// can still be bought. If false, all products stay enquiry-only.
  final bool allowProductBuyOverride;

  /// Catalog chip selected on first home load (e.g. Chains, Earrings).
  /// Empty / unset resolves to [defaultHomeCategory] (Earrings).
  final String homeDefaultCategory;

  /// Inbox(es) for product-enquiry emails (comma / semicolon / newline separated).
  final String enquiryNotifyEmail;

  /// Inbox(es) for online + store order (+ day close) emails.
  final String orderNotifyEmail;

  /// Public store contact email shown to customers.
  final String storeContactEmail;

  /// Public store phone shown to customers.
  final String storeContactPhone;

  final String emailJsServiceId;
  final String emailJsTemplateId;
  final String emailJsPublicKey;

  /// Optional; required when EmailJS “Use Private Key” is ON (`accessToken`).
  final String emailJsPrivateKey;

  factory ShopSettings.defaults() => const ShopSettings();

  bool get hasEmailJsConfig =>
      emailJsServiceId.trim().isNotEmpty &&
      emailJsTemplateId.trim().isNotEmpty &&
      emailJsPublicKey.trim().isNotEmpty;

  /// Category chip to land on when the home catalog first opens.
  String get effectiveHomeDefaultCategory {
    final raw = homeDefaultCategory.trim();
    if (raw.isEmpty) return defaultHomeCategory;
    final normalized = ProductModel.normalizeCategory(raw);
    return normalized.isEmpty ? defaultHomeCategory : normalized;
  }

  /// Effective buy vs enquire for a product under current store settings.
  ///
  /// Override OFF → store mode wins for every product:
  ///   online → Buy, offline → Enquire (product flags ignored).
  /// Override ON → each product’s [ProductModel.allowBuyWhenOffline] flag decides
  /// (works in both online and offline store mode).
  bool allowsBuyFor(ProductModel product) {
    if (allowProductBuyOverride) return product.allowBuyWhenOffline;
    return onlineMode;
  }

  /// True when the cart can place a normal order (not enquiry).
  bool allowsOrderCheckout(Iterable<ProductModel> products) {
    if (allowProductBuyOverride) {
      final list = products.toList();
      if (list.isEmpty) return false;
      return list.every((p) => p.allowBuyWhenOffline);
    }
    return onlineMode;
  }

  static List<String> parseEmailList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    final parts = raw
        .split(RegExp(r'[,;\n\r]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final seen = <String>{};
    final out = <String>[];
    for (final p in parts) {
      final key = p.toLowerCase();
      if (seen.add(key)) out.add(p);
    }
    return out;
  }

  static bool isValidEmail(String value) {
    final v = value.trim();
    if (v.isEmpty || !v.contains('@')) return false;
    final at = v.indexOf('@');
    if (at <= 0 || at >= v.length - 1) return false;
    return v.substring(at + 1).contains('.');
  }

  static String? validateEmailListField(String raw, {required String label}) {
    final list = parseEmailList(raw);
    if (list.isEmpty) return 'Enter at least one $label email';
    for (final e in list) {
      if (!isValidEmail(e)) return 'Invalid $label email: $e';
    }
    return null;
  }

  List<String> get enquiryNotifyEmails {
    final list = parseEmailList(enquiryNotifyEmail);
    return list.isEmpty ? parseEmailList(defaultEnquiryNotifyEmail) : list;
  }

  List<String> get orderNotifyEmails {
    final list = parseEmailList(orderNotifyEmail);
    if (list.isNotEmpty) return list;
    final enquiry = parseEmailList(enquiryNotifyEmail);
    if (enquiry.isNotEmpty) return enquiry;
    return parseEmailList(defaultOrderNotifyEmail);
  }

  static String normalizeEmailList(String raw) => parseEmailList(raw).join(', ');

  factory ShopSettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) return ShopSettings.defaults();
    final enquiry = _orDefault(
      map['enquiryNotifyEmail'] as String?,
      defaultEnquiryNotifyEmail,
    );
    final orderRaw = (map['orderNotifyEmail'] as String?)?.trim() ?? '';
    final order = orderRaw.isEmpty ? enquiry : orderRaw;
    final homeRaw = (map['homeDefaultCategory'] as String?)?.trim() ?? '';
    final home = homeRaw.isEmpty
        ? defaultHomeCategory
        : ProductModel.normalizeCategory(homeRaw);
    return ShopSettings(
      onlineMode: map['onlineMode'] as bool? ?? true,
      allowProductBuyOverride: map['allowProductBuyOverride'] as bool? ?? false,
      homeDefaultCategory:
          home.isEmpty ? defaultHomeCategory : home,
      enquiryNotifyEmail: enquiry,
      orderNotifyEmail: order,
      storeContactEmail: _orDefault(
        map['storeContactEmail'] as String?,
        defaultStoreContactEmail,
      ),
      storeContactPhone: _orDefault(
        map['storeContactPhone'] as String?,
        defaultStoreContactPhone,
      ),
      emailJsServiceId: _orDefault(
        map['emailJsServiceId'] as String?,
        defaultEmailJsServiceId,
      ),
      emailJsTemplateId: _orDefault(
        map['emailJsTemplateId'] as String?,
        defaultEmailJsTemplateId,
      ),
      emailJsPublicKey: _orDefault(
        map['emailJsPublicKey'] as String?,
        defaultEmailJsPublicKey,
      ),
      emailJsPrivateKey: (map['emailJsPrivateKey'] as String?)?.trim() ?? '',
    );
  }

  static String _orDefault(String? value, String fallback) {
    final v = value?.trim() ?? '';
    return v.isEmpty ? fallback : v;
  }

  Map<String, dynamic> toMap() => {
        'onlineMode': onlineMode,
        'allowProductBuyOverride': allowProductBuyOverride,
        'homeDefaultCategory': effectiveHomeDefaultCategory,
        'enquiryNotifyEmail': normalizeEmailList(enquiryNotifyEmail),
        'orderNotifyEmail': normalizeEmailList(orderNotifyEmail),
        'storeContactEmail': storeContactEmail.trim(),
        'storeContactPhone': storeContactPhone.trim(),
        'emailJsServiceId': emailJsServiceId.trim(),
        'emailJsTemplateId': emailJsTemplateId.trim(),
        'emailJsPublicKey': emailJsPublicKey.trim(),
        'emailJsPrivateKey': emailJsPrivateKey.trim(),
        'updatedAt': DateTime.now().toIso8601String(),
      };

  ShopSettings copyWith({
    bool? onlineMode,
    bool? allowProductBuyOverride,
    String? homeDefaultCategory,
    String? enquiryNotifyEmail,
    String? orderNotifyEmail,
    String? storeContactEmail,
    String? storeContactPhone,
    String? emailJsServiceId,
    String? emailJsTemplateId,
    String? emailJsPublicKey,
    String? emailJsPrivateKey,
  }) =>
      ShopSettings(
        onlineMode: onlineMode ?? this.onlineMode,
        allowProductBuyOverride:
            allowProductBuyOverride ?? this.allowProductBuyOverride,
        homeDefaultCategory:
            homeDefaultCategory ?? this.homeDefaultCategory,
        enquiryNotifyEmail: enquiryNotifyEmail ?? this.enquiryNotifyEmail,
        orderNotifyEmail: orderNotifyEmail ?? this.orderNotifyEmail,
        storeContactEmail: storeContactEmail ?? this.storeContactEmail,
        storeContactPhone: storeContactPhone ?? this.storeContactPhone,
        emailJsServiceId: emailJsServiceId ?? this.emailJsServiceId,
        emailJsTemplateId: emailJsTemplateId ?? this.emailJsTemplateId,
        emailJsPublicKey: emailJsPublicKey ?? this.emailJsPublicKey,
        emailJsPrivateKey: emailJsPrivateKey ?? this.emailJsPrivateKey,
      );
}

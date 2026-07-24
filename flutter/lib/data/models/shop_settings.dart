/// Global shop behaviour controlled from the admin panel.
class ShopSettings {
  const ShopSettings({
    this.onlineMode = true,
    this.enquiryNotifyEmail = defaultEnquiryNotifyEmail,
    this.orderNotifyEmail = defaultOrderNotifyEmail,
    this.storeContactEmail = defaultStoreContactEmail,
    this.storeContactPhone = defaultStoreContactPhone,
    this.emailJsServiceId = '',
    this.emailJsTemplateId = '',
    this.emailJsPublicKey = '',
  });

  static const defaultEnquiryNotifyEmail = 'gobifirebase@gmail.com';
  static const defaultOrderNotifyEmail = 'gobifirebase@gmail.com';
  static const defaultStoreContactEmail = 'gobifirebase@gmail.com';
  static const defaultStoreContactPhone = '0452 2415267';

  /// When true, customers can place orders directly.
  /// When false, they submit an enquiry for sales follow-up instead.
  final bool onlineMode;

  /// Inbox(es) that receive product-enquiry emails.
  /// May be a single address or several separated by comma / semicolon / newline.
  final String enquiryNotifyEmail;

  /// Inbox(es) that receive online + in-store order emails.
  /// May be a single address or several separated by comma / semicolon / newline.
  final String orderNotifyEmail;

  /// Public store contact email shown to customers.
  final String storeContactEmail;

  /// Public store phone shown to customers.
  final String storeContactPhone;

  /// EmailJS service id (e.g. service_xxxxx).
  final String emailJsServiceId;

  /// EmailJS template id (e.g. template_xxxxx).
  final String emailJsTemplateId;

  /// EmailJS public key.
  final String emailJsPublicKey;

  factory ShopSettings.defaults() => const ShopSettings();

  bool get hasEmailJsConfig =>
      emailJsServiceId.trim().isNotEmpty &&
      emailJsTemplateId.trim().isNotEmpty &&
      emailJsPublicKey.trim().isNotEmpty;

  /// Splits a stored notify string into distinct email addresses.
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

  /// True when [value] looks like a usable email (has `@` and a domain bit).
  static bool isValidEmail(String value) {
    final v = value.trim();
    if (v.isEmpty || !v.contains('@')) return false;
    final at = v.indexOf('@');
    if (at <= 0 || at >= v.length - 1) return false;
    return v.substring(at + 1).contains('.');
  }

  /// Validates a multi-email field; returns an error message or null if OK.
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

  /// Order notify list; falls back to enquiry list, then default, for older docs.
  List<String> get orderNotifyEmails {
    final list = parseEmailList(orderNotifyEmail);
    if (list.isNotEmpty) return list;
    final enquiry = parseEmailList(enquiryNotifyEmail);
    if (enquiry.isNotEmpty) return enquiry;
    return parseEmailList(defaultOrderNotifyEmail);
  }

  factory ShopSettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) return ShopSettings.defaults();
    final enquiry = _orDefault(
      map['enquiryNotifyEmail'] as String?,
      defaultEnquiryNotifyEmail,
    );
    // Older docs only had enquiryNotifyEmail for both enquiry + order.
    final orderRaw = (map['orderNotifyEmail'] as String?)?.trim() ?? '';
    final order = orderRaw.isEmpty ? enquiry : orderRaw;
    return ShopSettings(
      onlineMode: map['onlineMode'] as bool? ?? true,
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
      emailJsServiceId: (map['emailJsServiceId'] as String?)?.trim() ?? '',
      emailJsTemplateId: (map['emailJsTemplateId'] as String?)?.trim() ?? '',
      emailJsPublicKey: (map['emailJsPublicKey'] as String?)?.trim() ?? '',
    );
  }

  static String _orDefault(String? value, String fallback) {
    final v = value?.trim() ?? '';
    return v.isEmpty ? fallback : v;
  }

  /// Normalizes a multi-email field to a comma-separated string.
  static String normalizeEmailList(String raw) => parseEmailList(raw).join(', ');

  Map<String, dynamic> toMap() => {
        'onlineMode': onlineMode,
        'enquiryNotifyEmail': normalizeEmailList(enquiryNotifyEmail),
        'orderNotifyEmail': normalizeEmailList(orderNotifyEmail),
        'storeContactEmail': storeContactEmail.trim(),
        'storeContactPhone': storeContactPhone.trim(),
        'emailJsServiceId': emailJsServiceId.trim(),
        'emailJsTemplateId': emailJsTemplateId.trim(),
        'emailJsPublicKey': emailJsPublicKey.trim(),
        'updatedAt': DateTime.now().toIso8601String(),
      };

  ShopSettings copyWith({
    bool? onlineMode,
    String? enquiryNotifyEmail,
    String? orderNotifyEmail,
    String? storeContactEmail,
    String? storeContactPhone,
    String? emailJsServiceId,
    String? emailJsTemplateId,
    String? emailJsPublicKey,
  }) =>
      ShopSettings(
        onlineMode: onlineMode ?? this.onlineMode,
        enquiryNotifyEmail: enquiryNotifyEmail ?? this.enquiryNotifyEmail,
        orderNotifyEmail: orderNotifyEmail ?? this.orderNotifyEmail,
        storeContactEmail: storeContactEmail ?? this.storeContactEmail,
        storeContactPhone: storeContactPhone ?? this.storeContactPhone,
        emailJsServiceId: emailJsServiceId ?? this.emailJsServiceId,
        emailJsTemplateId: emailJsTemplateId ?? this.emailJsTemplateId,
        emailJsPublicKey: emailJsPublicKey ?? this.emailJsPublicKey,
      );
}

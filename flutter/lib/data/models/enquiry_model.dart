import 'package:sammy_jewellers/data/models/cart_item.dart';
import 'package:sammy_jewellers/data/models/pending_email_draft.dart';
import 'package:sammy_jewellers/data/models/soft_delete.dart';

/// Customer product enquiry (offline / interest mode), stored separately
/// from orders in the `enquiries` collection.
class EnquiryModel {
  const EnquiryModel({
    required this.id,
    required this.customerName,
    required this.mobileNumber,
    required this.city,
    required this.items,
    required this.approxTotal,
    required this.createdAt,
    this.email = '',
    this.notes = '',
    this.userId = '',
    this.username = '',
    this.status = 'new',
    this.emailNotified = false,
    this.emailError = '',
    this.pendingEmail = const PendingEmailDraft(subject: '', content: '', recipients: []),
    this.productIds = const [],
    this.productCodes = const [],
    this.deletedAt,
  });

  final String id;
  final String customerName;
  final String mobileNumber;
  final String email;
  final String city;
  final String notes;
  final String userId;
  final String username;
  final List<OrderItem> items;
  final double approxTotal;
  final String status;
  final bool emailNotified;
  final String emailError;
  final PendingEmailDraft pendingEmail;
  final DateTime createdAt;
  final List<String> productIds;
  final List<String> productCodes;
  /// Soft-delete timestamp; null = live.
  final DateTime? deletedAt;

  bool get isDeleted => SoftDelete.isDeleted(deletedAt);

  factory EnquiryModel.fromMap(String id, Map<String, dynamic> map) {
    final rawItems = map['items'];
    final items = <OrderItem>[];
    if (rawItems is List) {
      for (final e in rawItems) {
        if (e is Map) {
          items.add(OrderItem.fromMap(Map<String, dynamic>.from(e)));
        }
      }
    }

    List<String> stringList(dynamic v) {
      if (v is! List) return const [];
      return v.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
    }

    var productIds = stringList(map['productIds']);
    var productCodes = stringList(map['productCodes']);
    if (productIds.isEmpty) {
      productIds = items.map((e) => e.productId).where((s) => s.isNotEmpty).toList();
    }
    if (productCodes.isEmpty) {
      productCodes = items
          .map((e) => e.productCode.isEmpty ? e.productId : e.productCode)
          .where((s) => s.isNotEmpty)
          .toList();
    }

    return EnquiryModel(
      id: id,
      customerName: map['customerName'] as String? ?? '',
      mobileNumber: map['mobileNumber'] as String? ?? '',
      email: map['email'] as String? ?? '',
      city: map['city'] as String? ?? '',
      notes: map['notes'] as String? ?? '',
      userId: map['userId'] as String? ?? '',
      username: map['username'] as String? ?? '',
      items: items,
      approxTotal: (map['approxTotal'] as num?)?.toDouble() ?? 0,
      status: map['status'] as String? ?? 'new',
      emailNotified: map['emailNotified'] as bool? ?? false,
      emailError: map['emailError'] as String? ?? '',
      pendingEmail: PendingEmailDraft.fromMap(
        map['pendingEmail'] is Map
            ? Map<String, dynamic>.from(map['pendingEmail'] as Map)
            : null,
      ),
      createdAt: DateTime.tryParse(map['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      productIds: productIds,
      productCodes: productCodes,
      deletedAt: SoftDelete.parseDeletedAt(map['deletedAt']),
    );
  }

  String get productsLabel {
    if (productCodes.isNotEmpty) return productCodes.join(', ');
    if (productIds.isNotEmpty) return productIds.join(', ');
    return items
        .map((e) => e.productCode.isEmpty ? e.productId : e.productCode)
        .where((s) => s.isNotEmpty)
        .join(', ');
  }

  bool matchesProductQuery(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    for (final id in productIds) {
      if (id.toLowerCase().contains(q)) return true;
    }
    for (final code in productCodes) {
      if (code.toLowerCase().contains(q)) return true;
    }
    for (final item in items) {
      final code = item.productCode.isEmpty ? item.productId : item.productCode;
      if (item.productId.toLowerCase().contains(q)) return true;
      if (code.toLowerCase().contains(q)) return true;
      if (item.description.toLowerCase().contains(q)) return true;
    }
    return false;
  }
}

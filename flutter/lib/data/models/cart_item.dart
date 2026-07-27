import 'package:sammy_jewellers/data/models/pending_email_draft.dart';
import 'package:sammy_jewellers/data/models/product_model.dart';
import 'package:sammy_jewellers/data/models/soft_delete.dart';

/// One line in the customer's in-memory cart.
class CartItem {
  final ProductModel product;
  int quantity;

  CartItem({required this.product, this.quantity = 1});

  double get lineActualTotal => product.price * quantity;
  double get linePaidTotal => product.finalPrice * quantity;
  double get lineTotal => linePaidTotal;

  Map<String, dynamic> toMap() {
    final wastagePercent = product.wastagePercent;
    final making = product.makingCharges;
    final weight = product.weightGrams;
    final totalWeight = weight * (1 + wastagePercent / 100);
    // Back-calc rate used for this priced line so print can show clear math.
    final ratePerGram = totalWeight > 0
        ? (((product.price - making) / totalWeight).clamp(0.0, double.infinity)).toDouble()
        : 0.0;
    return {
      'productId': product.id,
      'productCode': product.displayProductId,
      'description': product.description,
      'category': product.category,
      'metal': product.metal,
      'purity': product.purity,
      'carat': product.carat.isEmpty ? '22' : product.carat,
      'weightGrams': weight,
      'wastagePercent': wastagePercent,
      'makingCharges': making,
      'ratePerGram': ratePerGram,
      'actualPrice': product.price,
      'paidPrice': product.finalPrice,
      'discountPercent': product.discountPercent,
      'quantity': quantity,
      'lineActualAmount': lineActualTotal,
      'linePaidAmount': linePaidTotal,
      'imageEmoji': product.imageEmoji,
      'imageUrl': product.imageUrl,
    };
  }
}

/// A snapshot of a cart line as stored on an order or enquiry document.
class OrderItem {
  final String productId;
  final String productCode;
  final String description;
  final String category;
  final String metal;
  final String purity;
  final String carat;
  final double weightGrams;
  final double wastagePercent;
  final double makingCharges;
  final double ratePerGram;
  final double actualPrice;
  final double paidPrice;
  final double discountPercent;
  final int quantity;
  final double lineActualAmount;
  final double linePaidAmount;
  final String imageEmoji;
  final String imageUrl;

  const OrderItem({
    required this.productId,
    required this.productCode,
    required this.description,
    required this.category,
    required this.metal,
    required this.purity,
    this.carat = '22',
    required this.weightGrams,
    this.wastagePercent = 0,
    this.makingCharges = 0,
    this.ratePerGram = 0,
    required this.actualPrice,
    required this.paidPrice,
    required this.discountPercent,
    required this.quantity,
    required this.lineActualAmount,
    required this.linePaidAmount,
    this.imageEmoji = '💎',
    this.imageUrl = '',
  });

  double get wastageWeightGrams => weightGrams * (wastagePercent / 100);
  double get totalWeightGrams => weightGrams + wastageWeightGrams;

  /// Rate used for print math (stored, or derived from price for older orders).
  double get effectiveRatePerGram {
    if (ratePerGram > 0) return ratePerGram;
    if (totalWeightGrams <= 0) return 0;
    final derived = (actualPrice - makingCharges) / totalWeightGrams;
    return derived < 0 ? 0 : derived;
  }

  double get goldPrice => totalWeightGrams * effectiveRatePerGram;

  String get rateLabel {
    final c = carat.trim().isEmpty ? '22' : carat;
    if (metal.toLowerCase() == 'silver') return 'Silver rate';
    return 'Gold ${c.contains('24') ? '24ct' : c.contains('18') ? '18ct' : '22ct'} rate';
  }

  factory OrderItem.fromMap(Map<String, dynamic> map) {
    final qty = (map['quantity'] as num?)?.toInt() ?? 1;
    final actual =
        (map['actualPrice'] as num?)?.toDouble() ?? (map['price'] as num?)?.toDouble() ?? 0;
    final paid =
        (map['paidPrice'] as num?)?.toDouble() ?? (map['price'] as num?)?.toDouble() ?? actual;
    return OrderItem(
      productId: map['productId'] as String? ?? '',
      productCode: map['productCode'] as String? ?? '',
      description: map['description'] as String? ?? '',
      category: map['category'] as String? ?? '',
      metal: map['metal'] as String? ?? '',
      purity: map['purity'] as String? ?? '',
      carat: ProductModel.normalizeCarat(map['carat'] as String?),
      weightGrams: (map['weightGrams'] as num?)?.toDouble() ?? 0,
      wastagePercent: (map['wastagePercent'] as num?)?.toDouble() ?? 0,
      makingCharges: (map['makingCharges'] as num?)?.toDouble() ?? 0,
      ratePerGram: (map['ratePerGram'] as num?)?.toDouble() ?? 0,
      actualPrice: actual,
      paidPrice: paid,
      discountPercent: (map['discountPercent'] as num?)?.toDouble() ?? 0,
      quantity: qty,
      lineActualAmount: (map['lineActualAmount'] as num?)?.toDouble() ?? actual * qty,
      linePaidAmount: (map['linePaidAmount'] as num?)?.toDouble() ?? paid * qty,
      imageEmoji: map['imageEmoji'] as String? ?? '💎',
      imageUrl: map['imageUrl'] as String? ?? '',
    );
  }
}

/// Status values for online cart checkout orders.
class OrderStatus {
  const OrderStatus._();

  static const placed = 'placed';
  static const confirmed = 'confirmed';
  static const shipped = 'shipped';
  static const delivered = 'delivered';
  static const cancelled = 'cancelled';

  static const all = [placed, confirmed, shipped, delivered, cancelled];

  /// Active pipeline — shown on the main Orders page.
  static const current = [placed, confirmed, shipped];

  /// Finished — shown in Order History.
  static const history = [delivered, cancelled];

  static bool isHistory(String? status) => history.contains(status ?? '');

  static bool isCurrent(String? status) => !isHistory(status);

  static String label(String? status) {
    switch (status) {
      case confirmed:
        return 'Confirmed';
      case shipped:
        return 'Shipped';
      case delivered:
        return 'Delivered';
      case cancelled:
        return 'Cancelled';
      case placed:
      default:
        return 'Placed';
    }
  }
}

/// A placed customer order (online mode).
class OrderModel {
  final String id;
  final String userId;
  final String username;
  final String customerName;
  final String mobileNumber;
  final String deliveryAddress;
  final String city;
  final String pincode;
  final List<OrderItem> items;
  final double actualAmount;
  /// Amount due at the store until [paymentStatus] becomes `paid`.
  final double paidAmount;
  final String paymentMethod;
  final String paymentStatus;
  final String status;
  final DateTime placedAt;
  final bool emailNotified;
  final String emailError;
  final PendingEmailDraft pendingEmail;
  /// Soft-delete timestamp; null = live.
  final DateTime? deletedAt;

  const OrderModel({
    required this.id,
    required this.userId,
    required this.username,
    required this.customerName,
    required this.mobileNumber,
    required this.deliveryAddress,
    this.city = '',
    this.pincode = '',
    required this.items,
    required this.actualAmount,
    required this.paidAmount,
    this.paymentMethod = 'pay_at_store',
    this.paymentStatus = 'pending',
    required this.status,
    required this.placedAt,
    this.emailNotified = false,
    this.emailError = '',
    this.pendingEmail = const PendingEmailDraft(subject: '', content: '', recipients: []),
    this.deletedAt,
  });

  double get totalWeightGrams =>
      items.fold(0, (sum, i) => sum + (i.weightGrams * i.quantity));

  bool get isDeleted => SoftDelete.isDeleted(deletedAt);

  String get paymentMethodLabel {
    switch (paymentMethod) {
      case 'pay_at_store':
        return 'Pay at store';
      default:
        return paymentMethod;
    }
  }

  String get paymentStatusLabel {
    switch (paymentStatus) {
      case 'paid':
        return 'Paid';
      case 'pending':
        return 'Pending (pay at store)';
      default:
        return paymentStatus;
    }
  }

  factory OrderModel.fromMap(String id, Map<String, dynamic> map) {
    final rawItems = map['items'];
    final items = <OrderItem>[];
    if (rawItems is List) {
      for (final e in rawItems) {
        if (e is Map<String, dynamic>) {
          items.add(OrderItem.fromMap(e));
        } else if (e is Map) {
          items.add(OrderItem.fromMap(Map<String, dynamic>.from(e)));
        }
      }
    }

    final paid =
        (map['paidAmount'] as num?)?.toDouble() ?? (map['total'] as num?)?.toDouble() ?? 0;
    final actual = (map['actualAmount'] as num?)?.toDouble() ?? paid;

    return OrderModel(
      id: id,
      userId: map['userId'] as String? ?? '',
      username: map['username'] as String? ?? '',
      customerName: map['customerName'] as String? ?? '',
      mobileNumber: map['mobileNumber'] as String? ?? (map['contact'] as String? ?? ''),
      deliveryAddress: map['deliveryAddress'] as String? ?? '',
      city: map['city'] as String? ?? '',
      pincode: map['pincode'] as String? ?? '',
      items: items,
      actualAmount: actual,
      paidAmount: paid,
      paymentMethod: map['paymentMethod'] as String? ?? 'pay_at_store',
      paymentStatus: map['paymentStatus'] as String? ?? 'pending',
      status: map['status'] as String? ?? 'placed',
      placedAt: DateTime.tryParse(
            map['placedAt'] as String? ?? map['createdAt'] as String? ?? '',
          ) ??
          DateTime.now(),
      emailNotified: map['emailNotified'] as bool? ?? false,
      emailError: map['emailError'] as String? ?? '',
      pendingEmail: PendingEmailDraft.fromMap(
        map['pendingEmail'] is Map
            ? Map<String, dynamic>.from(map['pendingEmail'] as Map)
            : null,
      ),
      deletedAt: SoftDelete.parseDeletedAt(map['deletedAt']),
    );
  }
}

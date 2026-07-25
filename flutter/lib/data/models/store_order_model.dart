import 'package:sammy_jewellers/data/models/pending_email_draft.dart';
import 'package:sammy_jewellers/data/models/soft_delete.dart';

/// Status values for an offline/in-store order (`store_orders` collection).
class StoreOrderStatus {
  const StoreOrderStatus._();

  static const pending = 'pending';
  static const inProgress = 'in_progress';
  static const ready = 'ready';
  static const delivered = 'delivered';
  static const cancelled = 'cancelled';

  static const all = [pending, inProgress, ready, delivered, cancelled];

  static String label(String? status) {
    switch (status) {
      case inProgress:
        return 'In progress';
      case ready:
        return 'Ready for pickup';
      case delivered:
        return 'Delivered';
      case cancelled:
        return 'Cancelled';
      case pending:
      default:
        return 'Pending';
    }
  }
}

/// One line item of an in-store order: an item the customer is having made
/// or booked at the counter (not tied to an existing catalog product).
class StoreOrderItem {
  final String itemName;
  final String metal; // 'Gold' | 'Silver'
  /// Only meaningful when [metal] is gold: '22' (916 Hallmark) or '24' (pure).
  final String purity;
  final double weightGrams;
  /// Rate/gram used for this line — auto-filled from the live rate at the
  /// time the order is created, but editable so the counter staff can match
  /// whatever was actually quoted to the customer.
  final double ratePerGram;
  final double wastagePercent;
  final double makingCharge;

  const StoreOrderItem({
    required this.itemName,
    this.metal = 'Gold',
    this.purity = '22',
    required this.weightGrams,
    required this.ratePerGram,
    this.wastagePercent = 0,
    this.makingCharge = 0,
  });

  bool get isGold => metal.toLowerCase() != 'silver';

  String get purityLabel => isGold ? (purity == '24' ? '24ct' : '22ct 916') : '';

  double get metalValue => ratePerGram * weightGrams;
  double get wastageValue => metalValue * (wastagePercent / 100);

  /// (rate × weight) + wastage% of (rate × weight) + making charge.
  double get lineTotal => metalValue + wastageValue + makingCharge;

  StoreOrderItem copyWith({
    String? itemName,
    String? metal,
    String? purity,
    double? weightGrams,
    double? ratePerGram,
    double? wastagePercent,
    double? makingCharge,
  }) {
    return StoreOrderItem(
      itemName: itemName ?? this.itemName,
      metal: metal ?? this.metal,
      purity: purity ?? this.purity,
      weightGrams: weightGrams ?? this.weightGrams,
      ratePerGram: ratePerGram ?? this.ratePerGram,
      wastagePercent: wastagePercent ?? this.wastagePercent,
      makingCharge: makingCharge ?? this.makingCharge,
    );
  }

  factory StoreOrderItem.fromMap(Map<String, dynamic> map) {
    return StoreOrderItem(
      itemName: map['itemName'] as String? ?? '',
      metal: map['metal'] as String? ?? 'Gold',
      purity: map['purity'] as String? ?? '22',
      weightGrams: (map['weightGrams'] as num?)?.toDouble() ?? 0,
      ratePerGram: (map['ratePerGram'] as num?)?.toDouble() ?? 0,
      wastagePercent: (map['wastagePercent'] as num?)?.toDouble() ?? 0,
      makingCharge: (map['makingCharge'] as num?)?.toDouble() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
        'itemName': itemName,
        'metal': metal,
        'purity': purity,
        'weightGrams': weightGrams,
        'ratePerGram': ratePerGram,
        'wastagePercent': wastagePercent,
        'makingCharge': makingCharge,
        'lineTotal': lineTotal,
      };
}

/// An offline / in-store order placed at the counter (walk-in customer),
/// as opposed to [OrderModel] which is an online cart checkout.
class StoreOrderModel {
  final String id;
  final String customerName;
  final String mobileNumber;
  final List<StoreOrderItem> items;
  final double advanceReceived;
  final String status;
  final String notes;
  final DateTime createdAt;
  final String createdBy;
  final bool emailNotified;
  final String emailError;
  final PendingEmailDraft pendingEmail;
  /// Soft-delete timestamp; null = live.
  final DateTime? deletedAt;

  const StoreOrderModel({
    required this.id,
    required this.customerName,
    required this.mobileNumber,
    required this.items,
    this.advanceReceived = 0,
    this.status = StoreOrderStatus.pending,
    this.notes = '',
    required this.createdAt,
    this.createdBy = '',
    this.emailNotified = false,
    this.emailError = '',
    this.pendingEmail = const PendingEmailDraft(subject: '', content: '', recipients: []),
    this.deletedAt,
  });

  bool get isDeleted => SoftDelete.isDeleted(deletedAt);

  double get totalWeightGrams => items.fold(0.0, (sum, i) => sum + i.weightGrams);
  double get totalAmount => items.fold(0.0, (sum, i) => sum + i.lineTotal);

  double get balanceAmount {
    final balance = totalAmount - advanceReceived;
    return balance < 0 ? 0 : balance;
  }

  StoreOrderModel copyWith({
    String? customerName,
    String? mobileNumber,
    List<StoreOrderItem>? items,
    double? advanceReceived,
    String? status,
    String? notes,
    bool? emailNotified,
    String? emailError,
    PendingEmailDraft? pendingEmail,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return StoreOrderModel(
      id: id,
      customerName: customerName ?? this.customerName,
      mobileNumber: mobileNumber ?? this.mobileNumber,
      items: items ?? this.items,
      advanceReceived: advanceReceived ?? this.advanceReceived,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      createdAt: createdAt,
      createdBy: createdBy,
      emailNotified: emailNotified ?? this.emailNotified,
      emailError: emailError ?? this.emailError,
      pendingEmail: pendingEmail ?? this.pendingEmail,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  factory StoreOrderModel.fromMap(String id, Map<String, dynamic> map) {
    final rawItems = map['items'];
    final items = <StoreOrderItem>[];
    if (rawItems is List) {
      for (final e in rawItems) {
        if (e is Map<String, dynamic>) {
          items.add(StoreOrderItem.fromMap(e));
        } else if (e is Map) {
          items.add(StoreOrderItem.fromMap(Map<String, dynamic>.from(e)));
        }
      }
    }

    return StoreOrderModel(
      id: id,
      customerName: map['customerName'] as String? ?? '',
      mobileNumber: map['mobileNumber'] as String? ?? '',
      items: items,
      advanceReceived: (map['advanceReceived'] as num?)?.toDouble() ?? 0,
      status: map['status'] as String? ?? StoreOrderStatus.pending,
      notes: map['notes'] as String? ?? '',
      createdAt: DateTime.tryParse(map['createdAt'] as String? ?? '') ?? DateTime.now(),
      createdBy: map['createdBy'] as String? ?? '',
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

  Map<String, dynamic> toMap() => {
        'customerName': customerName,
        'mobileNumber': mobileNumber,
        'items': items.map((e) => e.toMap()).toList(),
        'advanceReceived': advanceReceived,
        'balanceAmount': balanceAmount,
        'totalAmount': totalAmount,
        'totalWeightGrams': totalWeightGrams,
        'status': status,
        'notes': notes,
        'createdAt': createdAt.toIso8601String(),
        'createdBy': createdBy,
        if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
      };
}

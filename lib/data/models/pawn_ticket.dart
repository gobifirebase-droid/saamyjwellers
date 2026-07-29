import 'package:sj_app/data/models/soft_delete.dart';

/// Pawn / pledge ticket statuses.
class PawnStatus {
  static const active = 'Active';
  static const interestDue = 'Interest due';
  static const redeemed = 'Redeemed';
  static const auction = 'Auction';
  static const closed = 'Closed';

  static const values = [
    active,
    interestDue,
    redeemed,
    auction,
    closed,
  ];

  static String normalize(String? raw) {
    final key = (raw ?? '').trim().toLowerCase();
    switch (key) {
      case 'active':
        return active;
      case 'interest due':
      case 'interestdue':
      case 'interest':
        return interestDue;
      case 'redeemed':
      case 'redeem':
        return redeemed;
      case 'auction':
        return auction;
      case 'closed':
      case 'close':
        return closed;
      default:
        for (final v in values) {
          if (v.toLowerCase() == key) return v;
        }
        return active;
    }
  }

  static bool isOpen(String? status) {
    final s = normalize(status);
    return s == active || s == interestDue || s == auction;
  }
}

/// One pledged article on a [PawnTicket] (tickets may hold many items).
class PawnItem {
  const PawnItem({
    required this.itemType,
    required this.weightGrams,
    required this.purity,
    this.note = '',
  });

  final String itemType;
  final double weightGrams;
  final String purity;
  final String note;

  Map<String, dynamic> toMap() => {
        'itemType': itemType,
        'weightGrams': weightGrams,
        'purity': purity,
        if (note.trim().isNotEmpty) 'note': note.trim(),
      };

  factory PawnItem.fromMap(Map<String, dynamic> map) {
    return PawnItem(
      itemType: map['itemType'] as String? ?? '',
      weightGrams: (map['weightGrams'] as num?)?.toDouble() ?? 0,
      purity: map['purity'] as String? ?? '',
      note: map['note'] as String? ?? '',
    );
  }

  PawnItem copyWith({
    String? itemType,
    double? weightGrams,
    String? purity,
    String? note,
  }) {
    return PawnItem(
      itemType: itemType ?? this.itemType,
      weightGrams: weightGrams ?? this.weightGrams,
      purity: purity ?? this.purity,
      note: note ?? this.note,
    );
  }
}

/// A payment recorded against a pawn ticket (interest or principal).
class PawnPayment {
  const PawnPayment({
    required this.id,
    required this.amount,
    required this.paidAt,
    this.note = '',
    this.kind = 'payment',
  });

  final String id;
  final double amount;
  final DateTime paidAt;
  final String note;
  /// payment | interest | principal
  final String kind;

  Map<String, dynamic> toMap() => {
        'id': id,
        'amount': amount,
        'paidAt': paidAt.toIso8601String(),
        'note': note,
        'kind': kind,
      };

  factory PawnPayment.fromMap(Map<String, dynamic> map) {
    return PawnPayment(
      id: map['id'] as String? ?? '',
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      paidAt: DateTime.tryParse(map['paidAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      note: map['note'] as String? ?? '',
      kind: map['kind'] as String? ?? 'payment',
    );
  }
}

/// Interest and closing balance helpers (30-day month).
class PawnInterest {
  PawnInterest._();

  /// Full 30-day months charged. Same-day or partial first month → at least 1.
  static int billableMonths({
    required DateTime openDate,
    required DateTime asOf,
  }) {
    final open = DateTime(openDate.year, openDate.month, openDate.day);
    final end = DateTime(asOf.year, asOf.month, asOf.day);
    final days = end.difference(open).inDays;
    if (days <= 0) return 1;
    final months = (days / 30).ceil();
    return months < 1 ? 1 : months;
  }

  static double interestAmount({
    required double loanAmount,
    required double interestPercent,
    required int months,
  }) {
    if (loanAmount <= 0 || interestPercent <= 0 || months <= 0) return 0;
    return loanAmount * (interestPercent / 100.0) * months;
  }

  static double closingBalance({
    required double loanAmount,
    required double interestPercent,
    required DateTime openDate,
    required DateTime asOf,
    required double totalPaid,
  }) {
    final months = billableMonths(openDate: openDate, asOf: asOf);
    final interest = interestAmount(
      loanAmount: loanAmount,
      interestPercent: interestPercent,
      months: months,
    );
    final due = loanAmount + interest - totalPaid;
    return due < 0 ? 0 : due;
  }
}

/// Admin-only pawn / pledge ticket (one loan, one or more items).
class PawnTicket {
  const PawnTicket({
    required this.id,
    required this.ticketNo,
    required this.customerName,
    required this.mobileNumber,
    required this.items,
    required this.loanAmount,
    required this.interestPercent,
    required this.openDate,
    required this.status,
    required this.createdAt,
    this.photos = const [],
    this.notes = '',
    this.payments = const [],
    this.nextReviewDate,
    this.closedAt,
    this.closingBalance,
    this.closingMonths,
    this.closingInterest,
    this.deletedAt,
  });

  final String id;
  final String ticketNo;
  final String customerName;
  final String mobileNumber;
  final List<PawnItem> items;
  final double loanAmount;
  final double interestPercent;
  final DateTime openDate;
  final String status;
  final List<String> photos;
  final String notes;
  final List<PawnPayment> payments;
  final DateTime? nextReviewDate;
  final DateTime? closedAt;
  final double? closingBalance;
  final int? closingMonths;
  final double? closingInterest;
  final DateTime createdAt;
  final DateTime? deletedAt;

  bool get isDeleted => SoftDelete.isDeleted(deletedAt);

  List<PawnItem> get effectiveItems =>
      items.isNotEmpty ? items : const <PawnItem>[];

  double get totalWeightGrams =>
      effectiveItems.fold<double>(0, (sum, i) => sum + i.weightGrams);

  /// Short label for lists: "Ring, Chain" or single type.
  String get itemsLabel {
    final list = effectiveItems;
    if (list.isEmpty) return '—';
    if (list.length == 1) return list.first.itemType;
    return list.map((e) => e.itemType).where((s) => s.isNotEmpty).join(', ');
  }

  /// Legacy single-field accessors (first item / aggregates).
  String get itemType =>
      effectiveItems.isEmpty ? '' : effectiveItems.first.itemType;
  double get weightGrams => totalWeightGrams;
  String get purity =>
      effectiveItems.isEmpty ? '' : effectiveItems.first.purity;

  double get totalPaid =>
      payments.fold<double>(0, (sum, p) => sum + p.amount);

  int monthsAsOf([DateTime? asOf]) => PawnInterest.billableMonths(
        openDate: openDate,
        asOf: asOf ?? DateTime.now(),
      );

  double interestAsOf([DateTime? asOf]) => PawnInterest.interestAmount(
        loanAmount: loanAmount,
        interestPercent: interestPercent,
        months: monthsAsOf(asOf),
      );

  double balanceAsOf([DateTime? asOf]) => PawnInterest.closingBalance(
        loanAmount: loanAmount,
        interestPercent: interestPercent,
        openDate: openDate,
        asOf: asOf ?? DateTime.now(),
        totalPaid: totalPaid,
      );

  PawnTicket copyWith({
    String? ticketNo,
    String? customerName,
    String? mobileNumber,
    List<PawnItem>? items,
    double? loanAmount,
    double? interestPercent,
    DateTime? openDate,
    String? status,
    List<String>? photos,
    String? notes,
    List<PawnPayment>? payments,
    DateTime? nextReviewDate,
    bool clearNextReviewDate = false,
    DateTime? closedAt,
    bool clearClosedAt = false,
    double? closingBalance,
    int? closingMonths,
    double? closingInterest,
    DateTime? deletedAt,
  }) {
    return PawnTicket(
      id: id,
      ticketNo: ticketNo ?? this.ticketNo,
      customerName: customerName ?? this.customerName,
      mobileNumber: mobileNumber ?? this.mobileNumber,
      items: items ?? this.items,
      loanAmount: loanAmount ?? this.loanAmount,
      interestPercent: interestPercent ?? this.interestPercent,
      openDate: openDate ?? this.openDate,
      status: status ?? this.status,
      photos: photos ?? this.photos,
      notes: notes ?? this.notes,
      payments: payments ?? this.payments,
      nextReviewDate:
          clearNextReviewDate ? null : (nextReviewDate ?? this.nextReviewDate),
      closedAt: clearClosedAt ? null : (closedAt ?? this.closedAt),
      closingBalance: closingBalance ?? this.closingBalance,
      closingMonths: closingMonths ?? this.closingMonths,
      closingInterest: closingInterest ?? this.closingInterest,
      createdAt: createdAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toMap() {
    final list = effectiveItems;
    final first = list.isNotEmpty ? list.first : null;
    return {
      'ticketNo': ticketNo,
      'customerName': customerName,
      'mobileNumber': mobileNumber,
      'items': list.map((e) => e.toMap()).toList(),
      // Legacy single-item fields for older readers / filters.
      'itemType': first?.itemType ?? '',
      'weightGrams': totalWeightGrams,
      'purity': first?.purity ?? '',
      'loanAmount': loanAmount,
      'interestPercent': interestPercent,
      'openDate': openDate.toIso8601String(),
      'status': PawnStatus.normalize(status),
      'photos': photos,
      'notes': notes,
      'payments': payments.map((e) => e.toMap()).toList(),
      'nextReviewDate': nextReviewDate?.toIso8601String(),
      'closedAt': closedAt?.toIso8601String(),
      'closingBalance': closingBalance,
      'closingMonths': closingMonths,
      'closingInterest': closingInterest,
      'createdAt': createdAt.toIso8601String(),
      if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
    };
  }

  factory PawnTicket.fromMap(String id, Map<String, dynamic> map) {
    final rawPayments = map['payments'];
    final payments = <PawnPayment>[];
    if (rawPayments is List) {
      for (final e in rawPayments) {
        if (e is Map) {
          payments.add(PawnPayment.fromMap(Map<String, dynamic>.from(e)));
        }
      }
    }

    final rawPhotos = map['photos'];
    final photos = <String>[];
    if (rawPhotos is List) {
      for (final e in rawPhotos) {
        final s = e.toString();
        if (s.isNotEmpty) photos.add(s);
      }
    } else {
      final single = map['photoUrl'] as String? ?? '';
      if (single.isNotEmpty) photos.add(single);
    }

    final items = <PawnItem>[];
    final rawItems = map['items'];
    if (rawItems is List) {
      for (final e in rawItems) {
        if (e is Map) {
          items.add(PawnItem.fromMap(Map<String, dynamic>.from(e)));
        }
      }
    }
    if (items.isEmpty) {
      final type = map['itemType'] as String? ?? '';
      final weight = (map['weightGrams'] as num?)?.toDouble() ?? 0;
      final purity = map['purity'] as String? ?? '';
      if (type.isNotEmpty || weight > 0) {
        items.add(PawnItem(
          itemType: type,
          weightGrams: weight,
          purity: purity,
        ));
      }
    }

    return PawnTicket(
      id: id,
      ticketNo: map['ticketNo'] as String? ?? '',
      customerName: map['customerName'] as String? ?? '',
      mobileNumber: map['mobileNumber'] as String? ?? '',
      items: items,
      loanAmount: (map['loanAmount'] as num?)?.toDouble() ?? 0,
      interestPercent: (map['interestPercent'] as num?)?.toDouble() ?? 0,
      openDate: DateTime.tryParse(map['openDate'] as String? ?? '') ??
          DateTime.tryParse(map['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      status: PawnStatus.normalize(map['status'] as String?),
      photos: photos,
      notes: map['notes'] as String? ?? '',
      payments: payments,
      nextReviewDate: DateTime.tryParse(map['nextReviewDate'] as String? ?? ''),
      closedAt: DateTime.tryParse(map['closedAt'] as String? ?? ''),
      closingBalance: (map['closingBalance'] as num?)?.toDouble(),
      closingMonths: (map['closingMonths'] as num?)?.toInt(),
      closingInterest: (map['closingInterest'] as num?)?.toDouble(),
      createdAt: DateTime.tryParse(map['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      deletedAt: SoftDelete.parseDeletedAt(map['deletedAt']),
    );
  }
}

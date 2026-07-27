import 'package:sammy_jewellers/data/models/soft_delete.dart';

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

/// Admin-only pawn / pledge ticket.
class PawnTicket {
  const PawnTicket({
    required this.id,
    required this.ticketNo,
    required this.customerName,
    required this.mobileNumber,
    required this.itemType,
    required this.weightGrams,
    required this.purity,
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
  final String itemType;
  final double weightGrams;
  final String purity;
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
    String? itemType,
    double? weightGrams,
    String? purity,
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
      itemType: itemType ?? this.itemType,
      weightGrams: weightGrams ?? this.weightGrams,
      purity: purity ?? this.purity,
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

  Map<String, dynamic> toMap() => {
        'ticketNo': ticketNo,
        'customerName': customerName,
        'mobileNumber': mobileNumber,
        'itemType': itemType,
        'weightGrams': weightGrams,
        'purity': purity,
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

    return PawnTicket(
      id: id,
      ticketNo: map['ticketNo'] as String? ?? '',
      customerName: map['customerName'] as String? ?? '',
      mobileNumber: map['mobileNumber'] as String? ?? '',
      itemType: map['itemType'] as String? ?? '',
      weightGrams: (map['weightGrams'] as num?)?.toDouble() ?? 0,
      purity: map['purity'] as String? ?? '',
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

import 'package:sj_app/data/models/pending_email_draft.dart';
import 'package:sj_app/data/models/soft_delete.dart';

/// One manual sale entry for the currently open business day.
class AccountingSale {
  const AccountingSale({
    required this.id,
    required this.customerName,
    required this.productName,
    required this.weightGrams,
    required this.amount,
    required this.saleDate,
  });

  final String id;
  final String customerName;
  final String productName;
  final double weightGrams;
  final double amount;
  final DateTime saleDate;

  factory AccountingSale.fromMap(String id, Map<String, dynamic> map) {
    return AccountingSale(
      id: id,
      customerName: map['customerName'] as String? ?? '',
      productName: map['productName'] as String? ?? '',
      weightGrams: (map['weightGrams'] as num?)?.toDouble() ?? 0,
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      saleDate: DateTime.tryParse(map['saleDate'] as String? ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'customerName': customerName,
        'productName': productName,
        'weightGrams': weightGrams,
        'amount': amount,
        'saleDate': saleDate.toIso8601String(),
      };
}

/// One expense entry for the currently open business day.
class AccountingExpense {
  const AccountingExpense({
    required this.id,
    required this.description,
    required this.amount,
    required this.expenseDate,
  });

  final String id;
  final String description;
  final double amount;
  final DateTime expenseDate;

  factory AccountingExpense.fromMap(String id, Map<String, dynamic> map) {
    return AccountingExpense(
      id: id,
      description: map['description'] as String? ?? '',
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      expenseDate:
          DateTime.tryParse(map['expenseDate'] as String? ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'description': description,
        'amount': amount,
        'expenseDate': expenseDate.toIso8601String(),
      };
}

/// Open day state, before "Close day" archives it.
class AccountingOpenDay {
  const AccountingOpenDay({
    required this.businessDate,
    this.openingBalance = 0,
    this.sales = const [],
    this.expenses = const [],
  });

  final String businessDate;
  final double openingBalance;
  final List<AccountingSale> sales;
  final List<AccountingExpense> expenses;

  double get totalSales => sales.fold(0, (sum, s) => sum + s.amount);

  double get totalExpenses => expenses.fold(0, (sum, e) => sum + e.amount);

  double get expectedClosing => openingBalance + totalSales - totalExpenses;

  bool get hasOpeningSet => openingBalance > 0 || sales.isNotEmpty;

  factory AccountingOpenDay.empty([String? dateKey]) {
    return AccountingOpenDay(businessDate: dateKey ?? AccountingModels.todayKey());
  }
}

/// An archived day, created by "Close day".
class AccountingDayHistory {
  const AccountingDayHistory({
    required this.id,
    required this.businessDate,
    required this.closeVersion,
    required this.openingBalance,
    required this.totalSales,
    required this.totalExpenses,
    required this.expectedClosing,
    required this.actualCounterBalance,
    required this.variance,
    required this.sales,
    required this.expenses,
    required this.closedAt,
    this.deletedAt,
    this.emailNotified = true,
    this.emailError = '',
    this.pendingEmail = const PendingEmailDraft(subject: '', content: '', recipients: []),
  });

  final String id;
  final String businessDate;
  final int closeVersion;
  final double openingBalance;
  final double totalSales;
  final double totalExpenses;
  final double expectedClosing;
  final double actualCounterBalance;
  final double variance;
  final List<AccountingSale> sales;
  final List<AccountingExpense> expenses;
  final DateTime closedAt;
  final DateTime? deletedAt;
  /// Legacy days without the field are treated as already notified.
  final bool emailNotified;
  final String emailError;
  final PendingEmailDraft pendingEmail;

  bool get isDeleted => SoftDelete.isDeleted(deletedAt);

  factory AccountingDayHistory.fromMap(String id, Map<String, dynamic> map) {
    final rawSales = map['sales'];
    final sales = <AccountingSale>[];
    if (rawSales is List) {
      for (var i = 0; i < rawSales.length; i++) {
        final e = rawSales[i];
        if (e is Map<String, dynamic>) {
          sales.add(AccountingSale.fromMap('s$i', e));
        } else if (e is Map) {
          sales.add(AccountingSale.fromMap('s$i', Map<String, dynamic>.from(e)));
        }
      }
    }
    final rawExp = map['expenses'];
    final expenses = <AccountingExpense>[];
    if (rawExp is List) {
      for (var i = 0; i < rawExp.length; i++) {
        final e = rawExp[i];
        if (e is Map<String, dynamic>) {
          expenses.add(AccountingExpense.fromMap('e$i', e));
        } else if (e is Map) {
          expenses.add(AccountingExpense.fromMap('e$i', Map<String, dynamic>.from(e)));
        }
      }
    }

    return AccountingDayHistory(
      id: id,
      businessDate: map['businessDate'] as String? ?? id,
      closeVersion: (map['closeVersion'] as num?)?.toInt() ?? 1,
      openingBalance: (map['openingBalance'] as num?)?.toDouble() ?? 0,
      totalSales: (map['totalSales'] as num?)?.toDouble() ?? 0,
      totalExpenses: (map['totalExpenses'] as num?)?.toDouble() ?? 0,
      expectedClosing: (map['expectedClosing'] as num?)?.toDouble() ?? 0,
      actualCounterBalance: (map['actualCounterBalance'] as num?)?.toDouble() ?? 0,
      variance: (map['variance'] as num?)?.toDouble() ?? 0,
      sales: sales,
      expenses: expenses,
      closedAt: DateTime.tryParse(map['closedAt'] as String? ?? '') ?? DateTime.now(),
      deletedAt: SoftDelete.parseDeletedAt(map['deletedAt']),
      emailNotified: map['emailNotified'] as bool? ?? true,
      emailError: map['emailError'] as String? ?? '',
      pendingEmail: PendingEmailDraft.fromMap(
        map['pendingEmail'] is Map
            ? Map<String, dynamic>.from(map['pendingEmail'] as Map)
            : null,
      ),
    );
  }

  AccountingOpenDay toOpenDay() => AccountingOpenDay(
        businessDate: businessDate,
        openingBalance: openingBalance,
        sales: sales,
        expenses: expenses,
      );
}

class AccountingModels {
  static String todayKey([DateTime? dt]) {
    final d = dt ?? DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  static DateTime parseDayKey(String key) {
    final parts = key.split('-');
    if (parts.length != 3) return DateTime.now();
    return DateTime(
      int.tryParse(parts[0]) ?? 2000,
      int.tryParse(parts[1]) ?? 1,
      int.tryParse(parts[2]) ?? 1,
    );
  }
}

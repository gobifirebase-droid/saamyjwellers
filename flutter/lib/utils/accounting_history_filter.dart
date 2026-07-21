import '../models/accounting_models.dart';

/// Filters for accounting history list and print report.
enum TallyFilter { all, tallyOk, notTally }

class AccountingHistoryFilters {
  const AccountingHistoryFilters({
    this.fromDate,
    this.toDate,
    this.saleAmountMin,
    this.saleAmountMax,
    this.customerQuery = '',
    this.expenseAmountMin,
    this.expenseAmountMax,
    this.tallyFilter = TallyFilter.all,
  });

  final DateTime? fromDate;
  final DateTime? toDate;
  final double? saleAmountMin;
  final double? saleAmountMax;
  final String customerQuery;
  final double? expenseAmountMin;
  final double? expenseAmountMax;
  final TallyFilter tallyFilter;

  bool get hasActiveFilters =>
      fromDate != null ||
      toDate != null ||
      saleAmountMin != null ||
      saleAmountMax != null ||
      customerQuery.trim().isNotEmpty ||
      expenseAmountMin != null ||
      expenseAmountMax != null ||
      tallyFilter != TallyFilter.all;

  String describeFilters() {
    final parts = <String>[];
    if (fromDate != null || toDate != null) {
      parts.add(
        'Date: ${_fmt(fromDate)} to ${_fmt(toDate)}',
      );
    }
    if (saleAmountMin != null || saleAmountMax != null) {
      parts.add(
        'Sale Rs: ${saleAmountMin ?? '-'} - ${saleAmountMax ?? '-'}',
      );
    }
    if (customerQuery.trim().isNotEmpty) {
      parts.add('Customer contains: ${customerQuery.trim()}');
    }
    if (expenseAmountMin != null || expenseAmountMax != null) {
      parts.add(
        'Expense Rs: ${expenseAmountMin ?? '-'} - ${expenseAmountMax ?? '-'}',
      );
    }
    if (tallyFilter == TallyFilter.tallyOk) {
      parts.add('Tally: OK only');
    } else if (tallyFilter == TallyFilter.notTally) {
      parts.add('Tally: Mismatch only');
    }
    return parts.isEmpty ? 'All closed days' : parts.join(' | ');
  }

  static String _fmt(DateTime? d) {
    if (d == null) return 'Any';
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }
}

/// One closed day after line-level filters are applied.
class FilteredAccountingDay {
  const FilteredAccountingDay({
    required this.day,
    required this.sales,
    required this.expenses,
  });

  final AccountingDayHistory day;
  final List<AccountingSale> sales;
  final List<AccountingExpense> expenses;

  double get filteredSalesTotal =>
      sales.fold(0, (sum, s) => sum + s.amount);

  double get filteredExpensesTotal =>
      expenses.fold(0, (sum, e) => sum + e.amount);
}

class AccountingHistoryFilter {
  static DateTime _dateOnly(DateTime d) =>
      DateTime(d.year, d.month, d.day);

  static List<FilteredAccountingDay> apply(
    List<AccountingDayHistory> days,
    AccountingHistoryFilters filters,
  ) {
    final customerQ = filters.customerQuery.trim().toLowerCase();
    final hasSaleFilters = customerQ.isNotEmpty ||
        filters.saleAmountMin != null ||
        filters.saleAmountMax != null;
    final hasExpenseFilters = filters.expenseAmountMin != null ||
        filters.expenseAmountMax != null;

    final result = <FilteredAccountingDay>[];

    for (final day in days) {
      final business = _dateOnly(
        AccountingModels.parseDayKey(day.businessDate),
      );
      if (filters.fromDate != null) {
        if (business.isBefore(_dateOnly(filters.fromDate!))) continue;
      }
      if (filters.toDate != null) {
        if (business.isAfter(_dateOnly(filters.toDate!))) continue;
      }

      if (filters.tallyFilter == TallyFilter.tallyOk) {
        if (day.variance.abs() >= 0.01) continue;
      } else if (filters.tallyFilter == TallyFilter.notTally) {
        if (day.variance.abs() < 0.01) continue;
      }

      var sales = day.sales;
      var expenses = day.expenses;

      if (customerQ.isNotEmpty) {
        sales = sales
            .where((s) => s.customerName.toLowerCase().contains(customerQ))
            .toList();
      }
      if (filters.saleAmountMin != null) {
        sales = sales
            .where((s) => s.amount >= filters.saleAmountMin!)
            .toList();
      }
      if (filters.saleAmountMax != null) {
        sales = sales
            .where((s) => s.amount <= filters.saleAmountMax!)
            .toList();
      }
      if (filters.expenseAmountMin != null) {
        expenses = expenses
            .where((e) => e.amount >= filters.expenseAmountMin!)
            .toList();
      }
      if (filters.expenseAmountMax != null) {
        expenses = expenses
            .where((e) => e.amount <= filters.expenseAmountMax!)
            .toList();
      }

      if (hasSaleFilters && hasExpenseFilters) {
        if (sales.isEmpty && expenses.isEmpty) continue;
      } else if (hasSaleFilters) {
        if (sales.isEmpty) continue;
      } else if (hasExpenseFilters) {
        if (expenses.isEmpty) continue;
      }

      result.add(
        FilteredAccountingDay(day: day, sales: sales, expenses: expenses),
      );
    }

    return result;
  }

  static ReportTotals totals(List<FilteredAccountingDay> filtered) {
    var sales = 0.0;
    var expenses = 0.0;
    var opening = 0.0;
    var expected = 0.0;
    var actual = 0.0;
    for (final f in filtered) {
      opening += f.day.openingBalance;
      sales += f.filteredSalesTotal;
      expenses += f.filteredExpensesTotal;
      expected += f.day.expectedClosing;
      actual += f.day.actualCounterBalance;
    }
    return ReportTotals(
      days: filtered.length,
      opening: opening,
      sales: sales,
      expenses: expenses,
      expectedClosing: expected,
      actualClosing: actual,
      actualVsExpectedDifference: actual - expected,
    );
  }
}

class ReportTotals {
  const ReportTotals({
    required this.days,
    required this.opening,
    required this.sales,
    required this.expenses,
    required this.expectedClosing,
    required this.actualClosing,
    required this.actualVsExpectedDifference,
  });

  final int days;
  final double opening;
  final double sales;
  final double expenses;
  final double expectedClosing;
  final double actualClosing;
  final double actualVsExpectedDifference;
}

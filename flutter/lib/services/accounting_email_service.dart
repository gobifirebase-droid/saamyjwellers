import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../models/accounting_models.dart';
import '../models/shop_settings.dart';
import 'product_service.dart';

/// Sends daily accounting close reports to the shop inbox.
class AccountingEmailService {
  AccountingEmailService({ProductService? productService})
      : _products = productService ?? ProductService();

  final ProductService _products;

  Future<String> _notifyEmail() async {
    final settings = await _products.getShopSettings();
    final email = settings.enquiryNotifyEmail.trim();
    return email.isNotEmpty ? email : ShopSettings.defaultEnquiryNotifyEmail;
  }

  Future<void> sendCloseDayReport({
    required AccountingOpenDay openDay,
    required double actualCounterBalance,
    required double expectedClosing,
    required double variance,
    required DateTime closedAt,
  }) async {
    final notifyEmail = await _notifyEmail();
    final endpoint = 'https://formsubmit.co/ajax/$notifyEmail';

    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final dayFmt = DateFormat('dd MMM yyyy');
    final closedFmt = DateFormat('dd MMM yyyy, hh:mm a');
    final dayLabel = dayFmt.format(
      AccountingModels.parseDayKey(openDay.businessDate),
    );

    final salesLines = StringBuffer();
    if (openDay.sales.isEmpty) {
      salesLines.writeln('(none)');
    } else {
      for (var i = 0; i < openDay.sales.length; i++) {
        final s = openDay.sales[i];
        salesLines.writeln(
          '${i + 1}. ${s.customerName} — ${s.productName}\n'
          '   ${s.weightGrams.toStringAsFixed(2)} g · ${currency.format(s.amount)}',
        );
      }
    }

    final expenseLines = StringBuffer();
    if (openDay.expenses.isEmpty) {
      expenseLines.writeln('(none)');
    } else {
      for (var i = 0; i < openDay.expenses.length; i++) {
        final e = openDay.expenses[i];
        expenseLines.writeln(
          '${i + 1}. ${e.description} · ${currency.format(e.amount)}',
        );
      }
    }

    final varianceLabel = variance.abs() < 0.01
        ? 'Tally matches'
        : variance > 0
            ? 'Excess ${currency.format(variance)}'
            : 'Short ${currency.format(variance.abs())}';

    final body = '''
Daily accounting — day closed — Saamy Jewellers

Business date: $dayLabel
Closed at: ${closedFmt.format(closedAt)}

Opening balance: ${currency.format(openDay.openingBalance)}
Total sales: ${currency.format(openDay.totalSales)}
Total expenses: ${currency.format(openDay.totalExpenses)}
Expected closing: ${currency.format(expectedClosing)}
Actual counter balance: ${currency.format(actualCounterBalance)}
Variance: $varianceLabel

SALES (${openDay.sales.length})
$salesLines
EXPENSES (${openDay.expenses.length})
$expenseLines
''';

    final subject = 'Close day $dayLabel — Sales & expense report';

    final response = await http
        .post(
          Uri.parse(endpoint),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({
            '_subject': subject,
            '_template': 'table',
            '_captcha': 'false',
            'business_date': dayLabel,
            'closed_at': closedFmt.format(closedAt),
            'opening_balance': currency.format(openDay.openingBalance),
            'total_sales': currency.format(openDay.totalSales),
            'total_expenses': currency.format(openDay.totalExpenses),
            'expected_closing': currency.format(expectedClosing),
            'actual_counter': currency.format(actualCounterBalance),
            'variance': varianceLabel,
            'sales_count': '${openDay.sales.length}',
            'expenses_count': '${openDay.expenses.length}',
            'message': body,
          }),
        )
        .timeout(const Duration(seconds: 25));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Email failed (${response.statusCode}): ${response.body}',
      );
    }
  }
}

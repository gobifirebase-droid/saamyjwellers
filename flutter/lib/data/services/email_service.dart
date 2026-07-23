import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:sammy_jewellers/data/models/accounting_models.dart';
import 'package:sammy_jewellers/data/models/cart_item.dart';
import 'package:sammy_jewellers/data/models/shop_settings.dart';

/// Sends order / enquiry / accounting notification emails to the shop inbox
/// via FormSubmit — no payment gateway or backend server required. The
/// notify email must be confirmed once on FormSubmit's side on first send.
class EmailService {
  static const defaultShopEmail = ShopSettings.defaultEnquiryNotifyEmail;
  static final _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  static final _dateTimeFormat = DateFormat('dd MMM yyyy, hh:mm a');
  static final _dateFormat = DateFormat('dd MMM yyyy');

  Uri _endpointFor(String email) => Uri.parse('https://formsubmit.co/ajax/${email.trim()}');

  Future<void> _post(String toEmail, Map<String, dynamic> fields) async {
    final response = await http
        .post(
          _endpointFor(toEmail),
          headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
          body: jsonEncode(fields),
        )
        .timeout(const Duration(seconds: 25));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Email failed (${response.statusCode}): ${response.body}');
    }
  }

  Future<void> sendOrderPlacedEmail(OrderModel order, {String? notifyEmail}) async {
    final to = (notifyEmail ?? defaultShopEmail).trim();

    final itemLines = StringBuffer();
    for (var i = 0; i < order.items.length; i++) {
      final item = order.items[i];
      final code = item.productCode.isEmpty ? item.productId : item.productCode;
      itemLines.writeln(
        '${i + 1}. $code${item.description.isNotEmpty ? ' — ${item.description}' : ''}\n'
        '   Weight: ${item.weightGrams.toStringAsFixed(2)} g × ${item.quantity}\n'
        '   Actual: ${_currency.format(item.lineActualAmount)} | Due: ${_currency.format(item.linePaidAmount)}',
      );
    }

    final body = '''
New order — Saamy Jewellers

Order ID: ${order.id}
Placed at: ${_dateTimeFormat.format(order.placedAt)}

Customer: ${order.customerName} (@${order.username})
Mobile: ${order.mobileNumber}
Delivery address: ${order.deliveryAddress}
City: ${order.city}
Pincode: ${order.pincode}

Payment: Pay at store
Payment status: ${order.paymentStatus}

Items:
$itemLines
Total weight: ${order.totalWeightGrams.toStringAsFixed(2)} g
Actual amount: ${_currency.format(order.actualAmount)}
Amount due (pay at store): ${_currency.format(order.paidAmount)}
''';

    await _post(to, {
      '_subject': 'Saamy Jewellers — New order ${order.id} (Pay at store)',
      '_template': 'table',
      '_captcha': 'false',
      'order_id': order.id,
      'customer': order.customerName,
      'username': order.username,
      'mobile': order.mobileNumber,
      'delivery_address': order.deliveryAddress,
      'city': order.city,
      'pincode': order.pincode,
      'payment_method': 'Pay at store',
      'payment_status': order.paymentStatus,
      'actual_amount': _currency.format(order.actualAmount),
      'amount_due': _currency.format(order.paidAmount),
      'placed_at': _dateTimeFormat.format(order.placedAt),
      'message': body,
    });
  }

  /// Enquiry email sent when online ordering is off.
  Future<void> sendInterestEmail({
    required String enquiryId,
    required String customerName,
    required String mobile,
    required String email,
    required String city,
    required String notes,
    required List<CartItem> items,
    String? notifyEmail,
  }) async {
    final to = (notifyEmail ?? defaultShopEmail).trim();

    final itemLines = StringBuffer();
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final p = item.product;
      itemLines.writeln(
        '${i + 1}. ${p.displayProductId}${p.description.isNotEmpty ? ' — ${p.description}' : ''}\n'
        '   Weight: ${p.weightGrams.toStringAsFixed(2)} g × ${item.quantity}\n'
        '   Approx: ${_currency.format(item.linePaidTotal)}',
      );
    }

    final approxTotal = items.fold<double>(0, (acc, item) => acc + item.linePaidTotal);

    final body = '''
Product enquiry — Saamy Jewellers (Online orders OFF)

Enquiry ID: $enquiryId
Submitted at: ${_dateTimeFormat.format(DateTime.now())}

Customer: $customerName
Mobile: $mobile
Email: ${email.isEmpty ? '—' : email}
City: $city
Notes: ${notes.isEmpty ? '—' : notes}

Interested products:
$itemLines
Approx total: ${_currency.format(approxTotal)}

Please contact the customer shortly.
''';

    await _post(to, {
      '_subject': 'Saamy Jewellers — Product enquiry $enquiryId',
      '_template': 'table',
      '_captcha': 'false',
      'enquiry_id': enquiryId,
      'customer': customerName,
      'mobile': mobile,
      'email': email,
      'city': city,
      'notes': notes,
      'approx_total': _currency.format(approxTotal),
      'message': body,
    });
  }

  Future<void> sendCloseDayReport({
    required AccountingOpenDay openDay,
    required double actualCounterBalance,
    required double expectedClosing,
    required double variance,
    required DateTime closedAt,
    required String notifyEmail,
  }) async {
    final dayLabel = _dateFormat.format(AccountingModels.parseDayKey(openDay.businessDate));

    final salesLines = StringBuffer();
    if (openDay.sales.isEmpty) {
      salesLines.writeln('(none)');
    } else {
      for (var i = 0; i < openDay.sales.length; i++) {
        final s = openDay.sales[i];
        salesLines.writeln(
          '${i + 1}. ${s.customerName} — ${s.productName}\n'
          '   ${s.weightGrams.toStringAsFixed(2)} g · ${_currency.format(s.amount)}',
        );
      }
    }

    final expenseLines = StringBuffer();
    if (openDay.expenses.isEmpty) {
      expenseLines.writeln('(none)');
    } else {
      for (var i = 0; i < openDay.expenses.length; i++) {
        final e = openDay.expenses[i];
        expenseLines.writeln('${i + 1}. ${e.description} · ${_currency.format(e.amount)}');
      }
    }

    final varianceLabel = variance.abs() < 0.01
        ? 'Tally matches'
        : variance > 0
            ? 'Excess ${_currency.format(variance)}'
            : 'Short ${_currency.format(variance.abs())}';

    final body = '''
Daily accounting — day closed — Saamy Jewellers

Business date: $dayLabel
Closed at: ${_dateTimeFormat.format(closedAt)}

Opening balance: ${_currency.format(openDay.openingBalance)}
Total sales: ${_currency.format(openDay.totalSales)}
Total expenses: ${_currency.format(openDay.totalExpenses)}
Expected closing: ${_currency.format(expectedClosing)}
Actual counter balance: ${_currency.format(actualCounterBalance)}
Variance: $varianceLabel

SALES (${openDay.sales.length})
$salesLines
EXPENSES (${openDay.expenses.length})
$expenseLines
''';

    await _post(notifyEmail, {
      '_subject': 'Close day $dayLabel — Sales & expense report',
      '_template': 'table',
      '_captcha': 'false',
      'business_date': dayLabel,
      'closed_at': _dateTimeFormat.format(closedAt),
      'opening_balance': _currency.format(openDay.openingBalance),
      'total_sales': _currency.format(openDay.totalSales),
      'total_expenses': _currency.format(openDay.totalExpenses),
      'expected_closing': _currency.format(expectedClosing),
      'actual_counter': _currency.format(actualCounterBalance),
      'variance': varianceLabel,
      'sales_count': '${openDay.sales.length}',
      'expenses_count': '${openDay.expenses.length}',
      'message': body,
    });
  }
}

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:sammy_jewellers/data/models/accounting_models.dart';
import 'package:sammy_jewellers/data/models/cart_item.dart';
import 'package:sammy_jewellers/data/models/enquiry_model.dart';
import 'package:sammy_jewellers/data/models/shop_settings.dart';
import 'package:sammy_jewellers/data/models/store_order_model.dart';
import 'package:sammy_jewellers/data/repositories/shop_settings_repository.dart';

/// Sends order / enquiry / accounting notification emails via EmailJS.
///
/// Configure Service ID, Template ID, and Public Key in Admin → Store control.
/// In EmailJS dashboard, enable “API requests from non-browser applications”
/// so Android/iOS can send. Template should include `{{to_email}}`,
/// `{{subject}}`, and `{{message}}` (To Email field = `{{to_email}}`).
class EmailService {
  EmailService({ShopSettingsRepository? shopSettingsRepository})
      : _shopSettings = shopSettingsRepository ?? ShopSettingsRepository();

  static const defaultShopEmail = ShopSettings.defaultEnquiryNotifyEmail;
  static final _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  static final _dateTimeFormat = DateFormat('dd MMM yyyy, hh:mm a');
  static final _dateFormat = DateFormat('dd MMM yyyy');
  static const _emailJsEndpoint = 'https://api.emailjs.com/api/v1.0/email/send';

  final ShopSettingsRepository _shopSettings;

  List<String> _recipients({String? notifyEmail, List<String>? notifyEmails}) {
    final out = <String>[
      ...?notifyEmails,
      ...ShopSettings.parseEmailList(notifyEmail),
    ];
    final seen = <String>{};
    final unique = <String>[];
    for (final e in out) {
      final t = e.trim();
      if (t.isEmpty) continue;
      if (seen.add(t.toLowerCase())) unique.add(t);
    }
    if (unique.isEmpty) {
      return ShopSettings.parseEmailList(defaultShopEmail);
    }
    return unique;
  }

  Future<void> _post(String toEmail, Map<String, dynamic> fields) async {
    final email = toEmail.trim();
    if (email.isEmpty || !ShopSettings.isValidEmail(email)) {
      throw Exception(
        'Shop notify email is missing or invalid. Set it in Admin → Store control.',
      );
    }

    final settings = await _shopSettings.get();
    if (!settings.hasEmailJsConfig) {
      throw Exception(
        'EmailJS is not configured. Add Service ID, Template ID and Public Key '
        'in Admin → Store control.',
      );
    }

    final subject = (fields['subject'] ?? fields['_subject'] ?? 'Saamy Jewellers notification')
        .toString();
    final message = (fields['message'] ?? '').toString();

    final templateParams = <String, dynamic>{
      'to_email': email,
      'to_name': 'Saamy Jewellers',
      'subject': subject,
      'message': message,
    };
    fields.forEach((key, value) {
      if (key.startsWith('_')) return;
      templateParams[key] = value?.toString() ?? '';
    });

    final response = await http
        .post(
          Uri.parse(_emailJsEndpoint),
          headers: const {
            'Content-Type': 'application/json',
            // Helps some EmailJS account setups accept mobile / non-browser calls.
            'Origin': 'https://sammyjewellers.app',
          },
          body: jsonEncode({
            'service_id': settings.emailJsServiceId.trim(),
            'template_id': settings.emailJsTemplateId.trim(),
            'user_id': settings.emailJsPublicKey.trim(),
            'template_params': templateParams,
          }),
        )
        .timeout(const Duration(seconds: 25));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = response.body.trim();
      throw Exception(
        body.isEmpty
            ? 'EmailJS failed (${response.statusCode})'
            : 'EmailJS failed (${response.statusCode}): $body',
      );
    }
  }

  /// Sends to every address. Throws if any recipient fails.
  Future<void> _postToAll({
    String? notifyEmail,
    List<String>? notifyEmails,
    required Map<String, dynamic> fields,
  }) async {
    final recipients = _recipients(notifyEmail: notifyEmail, notifyEmails: notifyEmails);
    final errors = <String>[];
    await Future.wait(
      recipients.map((email) async {
        try {
          await _post(email, fields);
        } catch (e) {
          errors.add('$email: ${e.toString().replaceFirst('Exception: ', '')}');
        }
      }),
    );
    if (errors.isNotEmpty) {
      throw Exception(errors.join(' | '));
    }
  }

  Future<void> sendOrderPlacedEmail(
    OrderModel order, {
    String? notifyEmail,
    List<String>? notifyEmails,
  }) async {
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

    final subject = 'Saamy Jewellers — New order ${order.id} (Pay at store)';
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

    await _postToAll(
      notifyEmail: notifyEmail,
      notifyEmails: notifyEmails,
      fields: {
        'subject': subject,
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
      },
    );
  }

  Future<void> sendStoreOrderPlacedEmail(
    StoreOrderModel order, {
    String? notifyEmail,
    List<String>? notifyEmails,
  }) async {
    final itemLines = StringBuffer();
    for (var i = 0; i < order.items.length; i++) {
      final item = order.items[i];
      itemLines.writeln(
        '${i + 1}. ${item.itemName} (${item.metal}${item.purityLabel.isNotEmpty ? ' ${item.purityLabel}' : ''})\n'
        '   Weight: ${item.weightGrams.toStringAsFixed(2)} g | Rate: ${_currency.format(item.ratePerGram)}/g | '
        'Wastage: ${item.wastagePercent.toStringAsFixed(1)}% | Making: ${_currency.format(item.makingCharge)}\n'
        '   Line total: ${_currency.format(item.lineTotal)}',
      );
    }

    final subject = 'Saamy Jewellers — New in-store order ${order.id}';
    final body = '''
New in-store order — Saamy Jewellers

Order ID: ${order.id}
Placed at: ${_dateTimeFormat.format(order.createdAt)}
Status: ${StoreOrderStatus.label(order.status)}

Customer: ${order.customerName}
Mobile: ${order.mobileNumber}
${order.notes.isNotEmpty ? 'Notes: ${order.notes}\n' : ''}
Items:
$itemLines
Total weight: ${order.totalWeightGrams.toStringAsFixed(2)} g
Total amount: ${_currency.format(order.totalAmount)}
Advance received: ${_currency.format(order.advanceReceived)}
Balance to pay: ${_currency.format(order.balanceAmount)}
''';

    await _postToAll(
      notifyEmail: notifyEmail,
      notifyEmails: notifyEmails,
      fields: {
        'subject': subject,
        'order_id': order.id,
        'customer': order.customerName,
        'mobile': order.mobileNumber,
        'status': StoreOrderStatus.label(order.status),
        'total_amount': _currency.format(order.totalAmount),
        'advance_received': _currency.format(order.advanceReceived),
        'balance_due': _currency.format(order.balanceAmount),
        'placed_at': _dateTimeFormat.format(order.createdAt),
        'message': body,
      },
    );
  }

  Future<void> sendInterestEmail({
    required String enquiryId,
    required String customerName,
    required String mobile,
    required String email,
    required String city,
    required String notes,
    required List<CartItem> items,
    String? notifyEmail,
    List<String>? notifyEmails,
  }) async {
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
    final subject = 'Saamy Jewellers — Product enquiry $enquiryId';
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

    await _postToAll(
      notifyEmail: notifyEmail,
      notifyEmails: notifyEmails,
      fields: {
        'subject': subject,
        'enquiry_id': enquiryId,
        'customer': customerName,
        'mobile': mobile,
        'email': email,
        'city': city,
        'notes': notes,
        'approx_total': _currency.format(approxTotal),
        'message': body,
      },
    );
  }

  Future<void> sendInterestEmailForEnquiry(
    EnquiryModel enquiry, {
    String? notifyEmail,
    List<String>? notifyEmails,
  }) async {
    final itemLines = StringBuffer();
    for (var i = 0; i < enquiry.items.length; i++) {
      final item = enquiry.items[i];
      final code = item.productCode.isEmpty ? item.productId : item.productCode;
      itemLines.writeln(
        '${i + 1}. $code${item.description.isNotEmpty ? ' — ${item.description}' : ''}\n'
        '   Weight: ${item.weightGrams.toStringAsFixed(2)} g × ${item.quantity}\n'
        '   Approx: ${_currency.format(item.linePaidAmount)}',
      );
    }

    final subject = 'Saamy Jewellers — Product enquiry ${enquiry.id}';
    final body = '''
Product enquiry — Saamy Jewellers (Online orders OFF)

Enquiry ID: ${enquiry.id}
Submitted at: ${_dateTimeFormat.format(enquiry.createdAt)}

Customer: ${enquiry.customerName}
Mobile: ${enquiry.mobileNumber}
Email: ${enquiry.email.isEmpty ? '—' : enquiry.email}
City: ${enquiry.city}
Notes: ${enquiry.notes.isEmpty ? '—' : enquiry.notes}

Interested products:
$itemLines
Approx total: ${_currency.format(enquiry.approxTotal)}

Please contact the customer shortly.
''';

    await _postToAll(
      notifyEmail: notifyEmail,
      notifyEmails: notifyEmails,
      fields: {
        'subject': subject,
        'enquiry_id': enquiry.id,
        'customer': enquiry.customerName,
        'mobile': enquiry.mobileNumber,
        'email': enquiry.email,
        'city': enquiry.city,
        'notes': enquiry.notes,
        'approx_total': _currency.format(enquiry.approxTotal),
        'message': body,
      },
    );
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

    final subject = 'Close day $dayLabel — Sales & expense report';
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

    await _postToAll(
      notifyEmail: notifyEmail,
      fields: {
        'subject': subject,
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
      },
    );
  }
}

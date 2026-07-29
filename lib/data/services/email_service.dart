import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:sj_app/data/models/accounting_models.dart';
import 'package:sj_app/data/models/cart_item.dart';
import 'package:sj_app/data/models/enquiry_model.dart';
import 'package:sj_app/data/models/pending_email_draft.dart';
import 'package:sj_app/data/models/shop_settings.dart';
import 'package:sj_app/data/models/store_order_model.dart';
import 'package:sj_app/data/repositories/shop_settings_repository.dart';

/// Sends shop notifications via EmailJS.
///
/// Template vars: `{{email}}`, `{{subject}}`, `{{content}}`.
/// Configure keys in Admin → Store control.
class EmailService {
  EmailService({ShopSettingsRepository? shopSettingsRepository})
      : _shopSettings = shopSettingsRepository ?? ShopSettingsRepository();

  static final _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  static final _dateTimeFormat = DateFormat('dd MMM yyyy, hh:mm a');
  static final _dateFormat = DateFormat('dd MMM yyyy');
  static const _emailJsEndpoint = 'https://api.emailjs.com/api/v1.0/email/send';

  final ShopSettingsRepository _shopSettings;

  Future<void> sendPendingDraft(PendingEmailDraft draft) async {
    if (draft.recipients.isEmpty) {
      throw Exception('No notify recipients on this pending email.');
    }
    if (draft.subject.trim().isEmpty && draft.content.trim().isEmpty) {
      throw Exception('Pending email content is empty.');
    }
    final settings = await _shopSettings.get();
    await _postToAll(
      recipients: draft.recipients,
      subject: draft.subject,
      content: draft.content,
      settings: settings,
    );
  }

  Future<void> _postToAll({
    required List<String> recipients,
    required String subject,
    required String content,
    required ShopSettings settings,
  }) async {
    final unique = <String>[];
    final seen = <String>{};
    for (final e in recipients) {
      final t = e.trim();
      if (t.isEmpty) continue;
      if (seen.add(t.toLowerCase())) unique.add(t);
    }
    if (unique.isEmpty) {
      throw Exception('No valid notify emails. Set them in Admin → Store control.');
    }

    final errors = <String>[];
    await Future.wait(
      unique.map((email) async {
        try {
          await _post(
            email: email,
            subject: subject,
            content: content,
            settings: settings,
          );
        } catch (e) {
          errors.add('$email: ${e.toString().replaceFirst('Exception: ', '')}');
        }
      }),
    );
    if (errors.isNotEmpty) {
      throw Exception(errors.join(' | '));
    }
  }

  Future<void> _post({
    required String email,
    required String subject,
    required String content,
    required ShopSettings settings,
  }) async {
    if (!ShopSettings.isValidEmail(email)) {
      throw Exception('Invalid notify email: $email');
    }

    if (!settings.hasEmailJsConfig) {
      throw Exception(
        'EmailJS is not configured. Add Service ID, Template ID and Public Key '
        'in Admin → Store control.',
      );
    }

    final payload = <String, dynamic>{
      'service_id': settings.emailJsServiceId.trim(),
      'template_id': settings.emailJsTemplateId.trim(),
      'user_id': settings.emailJsPublicKey.trim(),
      'template_params': {
        'email': email.trim(),
        'subject': subject,
        'content': content,
      },
    };
    final privateKey = settings.emailJsPrivateKey.trim();
    if (privateKey.isNotEmpty) {
      payload['accessToken'] = privateKey;
    }

    final response = await http
        .post(
          Uri.parse(_emailJsEndpoint),
          headers: const {
            'Content-Type': 'application/json',
            'Origin': 'http://localhost',
          },
          body: jsonEncode(payload),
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

  PendingEmailDraft draftOrderPlacedEmail(
    OrderModel order, {
    required List<String> recipients,
  }) {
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
    final content = '''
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

    return PendingEmailDraft(
      subject: subject,
      content: content.trim(),
      recipients: recipients,
    );
  }

  PendingEmailDraft draftStoreOrderPlacedEmail(
    StoreOrderModel order, {
    required List<String> recipients,
  }) {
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
    final content = '''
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

    return PendingEmailDraft(
      subject: subject,
      content: content.trim(),
      recipients: recipients,
    );
  }

  PendingEmailDraft draftInterestEmail({
    required String enquiryId,
    required String customerName,
    required String mobile,
    required String email,
    required String city,
    required String notes,
    required List<CartItem> items,
    required List<String> recipients,
    DateTime? submittedAt,
  }) {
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
    final when = submittedAt ?? DateTime.now();
    final subject = 'Saamy Jewellers — Product enquiry $enquiryId';
    final content = '''
Product enquiry — Saamy Jewellers (Online orders OFF)

Enquiry ID: $enquiryId
Submitted at: ${_dateTimeFormat.format(when)}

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

    return PendingEmailDraft(
      subject: subject,
      content: content.trim(),
      recipients: recipients,
    );
  }

  PendingEmailDraft draftInterestEmailForEnquiry(
    EnquiryModel enquiry, {
    required List<String> recipients,
  }) {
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
    final content = '''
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

    return PendingEmailDraft(
      subject: subject,
      content: content.trim(),
      recipients: recipients,
    );
  }

  PendingEmailDraft draftCloseDayReport({
    required AccountingOpenDay openDay,
    required double actualCounterBalance,
    required double expectedClosing,
    required double variance,
    required DateTime closedAt,
    required List<String> recipients,
  }) {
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
    final content = '''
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

    return PendingEmailDraft(
      subject: subject,
      content: content.trim(),
      recipients: recipients,
    );
  }

  Future<void> sendCloseDayReport({
    required AccountingOpenDay openDay,
    required double actualCounterBalance,
    required double expectedClosing,
    required double variance,
    required DateTime closedAt,
    List<String>? notifyEmails,
  }) async {
    final settings = await _shopSettings.get();
    final recipients = notifyEmails ?? settings.orderNotifyEmails;
    final draft = draftCloseDayReport(
      openDay: openDay,
      actualCounterBalance: actualCounterBalance,
      expectedClosing: expectedClosing,
      variance: variance,
      closedAt: closedAt,
      recipients: recipients,
    );
    await sendPendingDraft(draft);
  }
}

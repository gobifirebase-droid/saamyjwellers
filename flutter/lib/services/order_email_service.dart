import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../models/cart_item.dart';
import '../models/shop_settings.dart';

/// Sends order / enquiry emails to the configured shop inbox (no payment gateway).
/// Uses FormSubmit — confirm the notify email once on first send.
class OrderEmailService {
  static const defaultShopEmail = ShopSettings.defaultEnquiryNotifyEmail;

  String _endpointFor(String email) =>
      'https://formsubmit.co/ajax/${email.trim()}';

  Future<void> sendOrderPlacedEmail(
    OrderModel order, {
    String? notifyEmail,
  }) async {
    final to = (notifyEmail ?? defaultShopEmail).trim();
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

    final itemLines = StringBuffer();
    for (var i = 0; i < order.items.length; i++) {
      final item = order.items[i];
      final code =
          item.productCode.isEmpty ? item.productId : item.productCode;
      itemLines.writeln(
        '${i + 1}. $code'
        '${item.description.isNotEmpty ? ' — ${item.description}' : ''}\n'
        '   Weight: ${item.weightGrams.toStringAsFixed(2)} g × ${item.quantity}\n'
        '   Actual: ${currency.format(item.lineActualAmount)} | '
        'Due: ${currency.format(item.linePaidAmount)}',
      );
    }

    final body = '''
New order — Saamy Jewellers

Order ID: ${order.id}
Placed at: ${dateFmt.format(order.placedAt)}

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
Actual amount: ${currency.format(order.actualAmount)}
Amount due (pay at store): ${currency.format(order.paidAmount)}
''';

    final response = await http
        .post(
          Uri.parse(_endpointFor(to)),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({
            '_subject':
                'Saamy Jewellers — New order ${order.id} (Pay at store)',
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
            'actual_amount': currency.format(order.actualAmount),
            'amount_due': currency.format(order.paidAmount),
            'placed_at': dateFmt.format(order.placedAt),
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

  /// Enquiry email when online ordering is off.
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
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

    final itemLines = StringBuffer();
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final p = item.product;
      final code = p.displayProductId;
      itemLines.writeln(
        '${i + 1}. $code'
        '${p.description.isNotEmpty ? ' — ${p.description}' : ''}\n'
        '   Weight: ${p.weightGrams.toStringAsFixed(2)} g × ${item.quantity}\n'
        '   Approx: ${currency.format(item.linePaidTotal)}',
      );
    }

    final approxTotal =
        items.fold<double>(0, (acc, item) => acc + item.linePaidTotal);

    final body = '''
Product enquiry — Saamy Jewellers (Online orders OFF)

Enquiry ID: $enquiryId
Submitted at: ${dateFmt.format(DateTime.now())}

Customer: $customerName
Mobile: $mobile
Email: ${email.isEmpty ? '—' : email}
City: $city
Notes: ${notes.isEmpty ? '—' : notes}

Interested products:
$itemLines
Approx total: ${currency.format(approxTotal)}

Please contact the customer shortly.
''';

    final response = await http
        .post(
          Uri.parse(_endpointFor(to)),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({
            '_subject':
                'Saamy Jewellers — Product enquiry $enquiryId',
            '_template': 'table',
            '_captcha': 'false',
            'enquiry_id': enquiryId,
            'customer': customerName,
            'mobile': mobile,
            'email': email,
            'city': city,
            'notes': notes,
            'approx_total': currency.format(approxTotal),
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

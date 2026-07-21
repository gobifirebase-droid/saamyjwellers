import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/cart_item.dart';
import '../models/user_model.dart';
import 'order_email_service.dart';

class OrderService {
  OrderService({
    FirebaseFirestore? firestore,
    OrderEmailService? emailService,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _email = emailService ?? OrderEmailService();

  final FirebaseFirestore _db;
  final OrderEmailService _email;
  static const _orders = 'orders';
  static const paymentMethodPayAtStore = 'pay_at_store';

  Future<OrderModel> placeOrder({
    required UserModel user,
    required List<CartItem> items,
    required String deliveryAddress,
    required String mobileNumber,
    required String city,
    required String pincode,
  }) async {
    if (items.isEmpty) {
      throw Exception('Cart is empty.');
    }
    final address = deliveryAddress.trim();
    final mobile = mobileNumber.trim();
    final cityValue = city.trim();
    final pin = pincode.trim();
    if (address.isEmpty) {
      throw Exception('Delivery address is required.');
    }
    if (mobile.isEmpty) {
      throw Exception('Mobile number is required.');
    }
    if (cityValue.isEmpty) {
      throw Exception('City is required.');
    }
    if (pin.isEmpty) {
      throw Exception('Pincode is required.');
    }

    final actualAmount =
        items.fold<double>(0, (acc, item) => acc + item.lineActualTotal);
    final amountDue =
        items.fold<double>(0, (acc, item) => acc + item.linePaidTotal);
    final now = DateTime.now();
    final doc = _db.collection(_orders).doc();

    final order = OrderModel(
      id: doc.id,
      userId: user.id,
      username: user.username,
      customerName: user.name,
      mobileNumber: mobile,
      deliveryAddress: address,
      city: cityValue,
      pincode: pin,
      items: items
          .map((e) => OrderItem.fromMap(e.toMap()))
          .toList(growable: false),
      actualAmount: actualAmount,
      paidAmount: amountDue,
      paymentMethod: paymentMethodPayAtStore,
      paymentStatus: 'pending',
      status: 'placed',
      placedAt: now,
    );

    await doc.set({
      'userId': order.userId,
      'username': order.username,
      'customerName': order.customerName,
      'mobileNumber': order.mobileNumber,
      'deliveryAddress': order.deliveryAddress,
      'city': order.city,
      'pincode': order.pincode,
      'items': items.map((e) => e.toMap()).toList(),
      'actualAmount': order.actualAmount,
      'paidAmount': order.paidAmount,
      'total': order.paidAmount,
      'paymentMethod': order.paymentMethod,
      'paymentStatus': order.paymentStatus,
      'status': order.status,
      'placedAt': now.toIso8601String(),
      'createdAt': now.toIso8601String(),
      'emailNotified': false,
      'shopNotifyEmail': OrderEmailService.shopEmail,
    });

    try {
      await _email.sendOrderPlacedEmail(order);
      await doc.update({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'emailError': FieldValue.delete(),
      });
    } catch (e) {
      await doc.update({
        'emailNotified': false,
        'emailError': e.toString(),
      });
      // Order is saved; email failure should not block the customer.
    }

    return order;
  }

  Stream<List<OrderModel>> watchAllOrders({int limit = 100}) {
    return _db.collection(_orders).limit(limit).snapshots().map((snap) {
      final list =
          snap.docs.map((d) => OrderModel.fromMap(d.id, d.data())).toList();
      list.sort((a, b) => b.placedAt.compareTo(a.placedAt));
      return list;
    });
  }

  Future<void> updateStatus(String orderId, String status) async {
    await _db.collection(_orders).doc(orderId).update({
      'status': status,
      'statusUpdatedAt': DateTime.now().toIso8601String(),
    });
  }

  Future<void> updatePaymentStatus(String orderId, String paymentStatus) async {
    final data = <String, dynamic>{
      'paymentStatus': paymentStatus,
      'paymentStatusUpdatedAt': DateTime.now().toIso8601String(),
    };
    if (paymentStatus == 'paid') {
      data['paidAt'] = DateTime.now().toIso8601String();
    }
    await _db.collection(_orders).doc(orderId).update(data);
  }

  Future<void> resendOrderEmail(OrderModel order) async {
    await _email.sendOrderPlacedEmail(order);
    await _db.collection(_orders).doc(order.id).update({
      'emailNotified': true,
      'emailNotifiedAt': DateTime.now().toIso8601String(),
      'emailError': FieldValue.delete(),
    });
  }

  static const _enquiries = 'enquiries';

  /// Offline / interest mode: save enquiry + email product details (no order).
  Future<String> submitInterest({
    required String customerName,
    required String mobileNumber,
    required String city,
    required List<CartItem> items,
    String email = '',
    String notes = '',
    String? userId,
    String? username,
  }) async {
    if (items.isEmpty) {
      throw Exception('No products selected.');
    }
    final name = customerName.trim();
    final mobile = mobileNumber.trim();
    final cityValue = city.trim();
    if (name.isEmpty) {
      throw Exception('Name is required.');
    }
    if (mobile.isEmpty) {
      throw Exception('Mobile number is required.');
    }
    if (cityValue.isEmpty) {
      throw Exception('City is required.');
    }

    final approxTotal =
        items.fold<double>(0, (acc, item) => acc + item.linePaidTotal);
    final now = DateTime.now();
    final doc = _db.collection(_enquiries).doc();

    await doc.set({
      'customerName': name,
      'mobileNumber': mobile,
      'email': email.trim(),
      'city': cityValue,
      'notes': notes.trim(),
      'userId': userId ?? '',
      'username': username ?? '',
      'items': items.map((e) => e.toMap()).toList(),
      'approxTotal': approxTotal,
      'type': 'interest',
      'status': 'new',
      'createdAt': now.toIso8601String(),
      'emailNotified': false,
      'shopNotifyEmail': OrderEmailService.shopEmail,
    });

    try {
      await _email.sendInterestEmail(
        enquiryId: doc.id,
        customerName: name,
        mobile: mobile,
        email: email.trim(),
        city: cityValue,
        notes: notes.trim(),
        items: items,
      );
      await doc.update({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'emailError': FieldValue.delete(),
      });
    } catch (e) {
      await doc.update({
        'emailNotified': false,
        'emailError': e.toString(),
      });
      // Enquiry is saved; email failure should not block the customer.
    }

    return doc.id;
  }

  /// Deletes every order document.
  Future<int> clearAllOrders() async {
    var deleted = 0;
    while (true) {
      final snap = await _db.collection(_orders).limit(400).get();
      if (snap.docs.isEmpty) break;
      final batch = _db.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
        deleted++;
      }
      await batch.commit();
    }
    return deleted;
  }
}

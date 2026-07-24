import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sammy_jewellers/core/firestore/firestore_paths.dart';
import 'package:sammy_jewellers/data/models/cart_item.dart';
import 'package:sammy_jewellers/data/models/user_model.dart';
import 'package:sammy_jewellers/data/repositories/shop_settings_repository.dart';
import 'package:sammy_jewellers/data/services/email_service.dart';

/// Firestore access for the `orders` collection (online ordering mode).
class OrderRepository {
  OrderRepository({
    FirebaseFirestore? firestore,
    EmailService? emailService,
    ShopSettingsRepository? shopSettingsRepository,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _email = emailService ?? EmailService(shopSettingsRepository: shopSettingsRepository),
        _shopSettings = shopSettingsRepository ?? ShopSettingsRepository(firestore: firestore);

  final FirebaseFirestore _db;
  final EmailService _email;
  final ShopSettingsRepository _shopSettings;

  static const paymentMethodPayAtStore = 'pay_at_store';

  CollectionReference<Map<String, dynamic>> get _orders =>
      _db.collection(FirestorePaths.orders);

  /// Saves the order and returns immediately. Shop email is sent in the
  /// background; failures appear under Admin → Pending emails.
  Future<OrderModel> placeOrder({
    required UserModel user,
    required List<CartItem> items,
    required String deliveryAddress,
    required String mobileNumber,
    required String city,
    required String pincode,
  }) async {
    if (items.isEmpty) throw Exception('Cart is empty.');
    final address = deliveryAddress.trim();
    final mobile = mobileNumber.trim();
    final cityValue = city.trim();
    final pin = pincode.trim();
    if (address.isEmpty) throw Exception('Delivery address is required.');
    if (mobile.isEmpty) throw Exception('Mobile number is required.');
    if (cityValue.isEmpty) throw Exception('City is required.');
    if (pin.isEmpty) throw Exception('Pincode is required.');

    final actualAmount = items.fold<double>(0, (acc, item) => acc + item.lineActualTotal);
    final amountDue = items.fold<double>(0, (acc, item) => acc + item.linePaidTotal);
    final now = DateTime.now();
    final doc = _orders.doc();

    final order = OrderModel(
      id: doc.id,
      userId: user.id,
      username: user.username,
      customerName: user.name,
      mobileNumber: mobile,
      deliveryAddress: address,
      city: cityValue,
      pincode: pin,
      items: items.map((e) => OrderItem.fromMap(e.toMap())).toList(growable: false),
      actualAmount: actualAmount,
      paidAmount: amountDue,
      paymentMethod: paymentMethodPayAtStore,
      paymentStatus: 'pending',
      status: 'placed',
      placedAt: now,
    );

    final shop = await _shopSettings.get();
    final notifyEmails = shop.orderNotifyEmails;
    final notifyEmail = notifyEmails.join(', ');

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
      'shopNotifyEmail': notifyEmail,
    });

    unawaited(_deliverOrderEmail(order, notifyEmails));

    return order;
  }

  Future<void> _deliverOrderEmail(OrderModel order, List<String> notifyEmails) async {
    try {
      await _email.sendOrderPlacedEmail(order, notifyEmails: notifyEmails);
      await _orders.doc(order.id).update({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'emailError': FieldValue.delete(),
        'shopNotifyEmail': notifyEmails.join(', '),
      });
    } catch (e) {
      await _orders.doc(order.id).update({
        'emailNotified': false,
        'emailError': e.toString().replaceFirst('Exception: ', ''),
        'shopNotifyEmail': notifyEmails.join(', '),
      });
    }
  }

  Stream<List<OrderModel>> watchAllOrders({int limit = 100}) {
    return _orders.limit(limit).snapshots().map((snap) {
      final list = snap.docs.map((d) => OrderModel.fromMap(d.id, d.data())).toList();
      list.sort((a, b) => b.placedAt.compareTo(a.placedAt));
      return list;
    });
  }

  Stream<List<OrderModel>> watchPendingEmail({int limit = 200}) {
    return watchAllOrders(limit: limit).map(
      (list) => list.where((e) => !e.emailNotified).toList(growable: false),
    );
  }

  Future<void> updateStatus(String orderId, String status) async {
    await _orders.doc(orderId).update({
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
    await _orders.doc(orderId).update(data);
  }

  Future<void> resendOrderEmail(OrderModel order) async {
    final shop = await _shopSettings.get();
    final notifyEmails = shop.orderNotifyEmails;
    try {
      await _email.sendOrderPlacedEmail(order, notifyEmails: notifyEmails);
      await _orders.doc(order.id).update({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'emailError': FieldValue.delete(),
        'shopNotifyEmail': notifyEmails.join(', '),
      });
    } catch (e) {
      final err = e.toString().replaceFirst('Exception: ', '');
      await _orders.doc(order.id).update({
        'emailNotified': false,
        'emailError': err,
        'shopNotifyEmail': notifyEmails.join(', '),
      });
      rethrow;
    }
  }

  Future<int> clearAllOrders() async {
    var deleted = 0;
    while (true) {
      final snap = await _orders.limit(400).get();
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

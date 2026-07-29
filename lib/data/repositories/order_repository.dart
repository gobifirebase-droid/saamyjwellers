import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sj_app/core/firestore/firestore_client.dart';
import 'package:sj_app/core/firestore/firestore_paths.dart';
import 'package:sj_app/core/firestore/resilient_snapshots.dart';
import 'package:sj_app/data/models/cart_item.dart';
import 'package:sj_app/data/models/pending_email_draft.dart';
import 'package:sj_app/data/models/soft_delete.dart';
import 'package:sj_app/data/models/user_model.dart';
import 'package:sj_app/data/repositories/shop_settings_repository.dart';
import 'package:sj_app/data/services/email_service.dart';

/// Firestore access for the `orders` collection (online ordering mode).
class OrderRepository {
  OrderRepository({
    FirebaseFirestore? firestore,
    EmailService? emailService,
    ShopSettingsRepository? shopSettingsRepository,
  })  : _db = firestore ?? FirestoreClient.instance.db,
        _email = emailService ?? EmailService(shopSettingsRepository: shopSettingsRepository),
        _shopSettings = shopSettingsRepository ??
            ShopSettingsRepository(firestore: firestore);

  final FirebaseFirestore _db;
  final EmailService _email;
  final ShopSettingsRepository _shopSettings;

  static const paymentMethodPayAtStore = 'pay_at_store';

  CollectionReference<Map<String, dynamic>> get _orders =>
      _db.collection(FirestorePaths.orders);

  /// Saves order + pending draft, returns immediately, then tries EmailJS.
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

    // Persist first — shop settings + EmailJS run after return.
    final write = doc.set({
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
    });
    unawaited(write.then((_) {}, onError: (_) {}));
    try {
      await write.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      // Continue — write may already be in Console while the client ack hangs.
    }

    unawaited(_prepareAndSendEmail(order));

    return order;
  }

  Future<void> _prepareAndSendEmail(OrderModel order) async {
    PendingEmailDraft? draft;
    try {
      final shop = await _shopSettings.get().timeout(const Duration(seconds: 12));
      final notifyEmails = shop.orderNotifyEmails;
      draft = _email.draftOrderPlacedEmail(order, recipients: notifyEmails);
      // Send first — only land in Pending emails if this fails.
      await _email.sendPendingDraft(draft);
      await _orders.doc(order.id).update({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'shopNotifyEmail': draft.recipientsLabel,
        'pendingEmail': draft.toMap(),
        'emailError': FieldValue.delete(),
      });
    } catch (e) {
      final err = e.toString().replaceFirst('Exception: ', '');
      try {
        await _orders.doc(order.id).update({
          'emailNotified': false,
          'emailError': err,
          if (draft != null) 'pendingEmail': draft.toMap(),
          if (draft != null) 'shopNotifyEmail': draft.recipientsLabel,
        });
      } catch (_) {}
    }
  }

  Stream<List<OrderModel>> watchAllOrders({
    int limit = 100,
    bool includeDeleted = false,
  }) {
    return resilientQuerySnapshots(_orders.limit(limit)).map((snap) {
      var list =
          snap.docs.map((d) => OrderModel.fromMap(d.id, d.data())).toList();
      list = includeDeleted
          ? list.where((e) => e.isDeleted).toList()
          : list.where((e) => !e.isDeleted).toList();
      list.sort((a, b) => b.placedAt.compareTo(a.placedAt));
      return list;
    });
  }

  Stream<List<OrderModel>> watchPendingEmail({int limit = 200}) {
    return watchAllOrders(limit: limit).map(
      (list) => list
          .where((e) => !e.emailNotified && e.emailError.trim().isNotEmpty)
          .toList(growable: false),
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

  /// Soft-delete one online order.
  Future<void> deleteOrder(String orderId, {String deletedBy = ''}) async {
    await _orders.doc(orderId).update(SoftDelete.markFields(deletedBy: deletedBy));
  }

  Future<void> permanentlyDeleteOrder(String orderId) async {
    await _orders.doc(orderId).delete();
  }

  Future<void> restoreOrder(String orderId) async {
    await _orders.doc(orderId).update(SoftDelete.restoreFields());
  }

  Future<int> clearDeletedOrders() async {
    var deleted = 0;
    while (true) {
      final snap = await _orders.limit(400).get();
      final doomed = snap.docs.where((d) {
        return SoftDelete.parseDeletedAt(d.data()['deletedAt']) != null;
      }).toList();
      if (doomed.isEmpty) break;
      final batch = _db.batch();
      for (final doc in doomed) {
        batch.delete(doc.reference);
        deleted++;
      }
      await batch.commit();
      if (snap.docs.length < 400) break;
    }
    return deleted;
  }

  /// Soft-deletes every live order (admin “clear all” → trash).
  Future<int> clearAllOrders({String deletedBy = ''}) async {
    var count = 0;
    final mark = SoftDelete.markFields(deletedBy: deletedBy);
    while (true) {
      final snap = await _orders.limit(400).get();
      final live = snap.docs.where((d) {
        return SoftDelete.parseDeletedAt(d.data()['deletedAt']) == null;
      }).toList();
      if (live.isEmpty) break;
      final batch = _db.batch();
      for (final doc in live) {
        batch.update(doc.reference, mark);
        count++;
      }
      await batch.commit();
      if (snap.docs.length < 400) break;
    }
    return count;
  }

  Future<void> resendOrderEmail(OrderModel order) async {
    final shop = await _shopSettings.get();
    final notifyEmails = shop.orderNotifyEmails;
    final draft = order.pendingEmail.isEmpty
        ? _email.draftOrderPlacedEmail(order, recipients: notifyEmails)
        : order.pendingEmail.recipients.isEmpty
            ? PendingEmailDraft(
                subject: order.pendingEmail.subject,
                content: order.pendingEmail.content,
                recipients: notifyEmails,
              )
            : order.pendingEmail;

    try {
      await _email.sendPendingDraft(draft);
      await _orders.doc(order.id).update({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'emailError': FieldValue.delete(),
        'shopNotifyEmail': draft.recipientsLabel,
        'pendingEmail': draft.toMap(),
      });
    } catch (e) {
      final err = e.toString().replaceFirst('Exception: ', '');
      await _orders.doc(order.id).update({
        'emailNotified': false,
        'emailError': err,
        'shopNotifyEmail': draft.recipientsLabel,
      });
      rethrow;
    }
  }

  Future<void> markEmailDone(String orderId) async {
    await _orders.doc(orderId).update({
      'emailNotified': true,
      'emailNotifiedAt': DateTime.now().toIso8601String(),
      'emailError': FieldValue.delete(),
    });
  }
}

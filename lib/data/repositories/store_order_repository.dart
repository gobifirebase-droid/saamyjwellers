import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sj_app/core/firestore/firestore_client.dart';
import 'package:sj_app/core/firestore/firestore_paths.dart';
import 'package:sj_app/core/firestore/resilient_snapshots.dart';
import 'package:sj_app/data/models/pending_email_draft.dart';
import 'package:sj_app/data/models/soft_delete.dart';
import 'package:sj_app/data/models/store_order_model.dart';
import 'package:sj_app/data/repositories/shop_settings_repository.dart';
import 'package:sj_app/data/services/email_service.dart';

/// Result of creating a store order (saved immediately; email in background).
class CreateStoreOrderResult {
  const CreateStoreOrderResult({required this.order});

  final StoreOrderModel order;
}

/// Firestore access for the `store_orders` collection — offline / in-store
/// orders taken manually by counter staff.
class StoreOrderRepository {
  StoreOrderRepository({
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

  CollectionReference<Map<String, dynamic>> get _orders =>
      _db.collection(FirestorePaths.storeOrders);

  Stream<List<StoreOrderModel>> watchAll({
    int limit = 300,
    bool includeDeleted = false,
  }) {
    return resilientQuerySnapshots(_orders.limit(limit)).map((snap) {
      var list =
          snap.docs.map((d) => StoreOrderModel.fromMap(d.id, d.data())).toList();
      list = includeDeleted
          ? list.where((e) => e.isDeleted).toList()
          : list.where((e) => !e.isDeleted).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Stream<List<StoreOrderModel>> watchPendingEmail({int limit = 300}) {
    return watchAll(limit: limit).map(
      (list) => list.where((e) => !e.emailNotified).toList(growable: false),
    );
  }

  /// Creates order + pending draft; EmailJS runs in background after save.
  Future<CreateStoreOrderResult> createOrder({
    required String customerName,
    required String mobileNumber,
    required List<StoreOrderItem> items,
    double advanceReceived = 0,
    String notes = '',
    String createdBy = '',
  }) async {
    if (items.isEmpty) throw Exception('Add at least one item.');
    final name = customerName.trim();
    final mobile = mobileNumber.trim();
    if (name.isEmpty) throw Exception('Customer name is required.');
    if (mobile.isEmpty) throw Exception('Mobile number is required.');

    final shop = await _shopSettings.get();
    final notifyEmails = shop.orderNotifyEmails;
    final notifyEmail = notifyEmails.join(', ');

    final doc = _orders.doc();
    final order = StoreOrderModel(
      id: doc.id,
      customerName: name,
      mobileNumber: mobile,
      items: items,
      advanceReceived: advanceReceived,
      status: StoreOrderStatus.pending,
      notes: notes.trim(),
      createdAt: DateTime.now(),
      createdBy: createdBy,
    );

    final draft = _email.draftStoreOrderPlacedEmail(order, recipients: notifyEmails);

    await doc.set({
      ...order.toMap(),
      'emailNotified': false,
      'shopNotifyEmail': notifyEmail,
      'pendingEmail': draft.toMap(),
    });

    unawaited(_trySendEmail(doc.id, draft));

    return CreateStoreOrderResult(
      order: order.copyWith(pendingEmail: draft),
    );
  }

  Future<void> _trySendEmail(String id, PendingEmailDraft draft) async {
    try {
      await _email.sendPendingDraft(draft);
      await _orders.doc(id).update({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'emailError': FieldValue.delete(),
      });
    } catch (e) {
      await _orders.doc(id).update({
        'emailNotified': false,
        'emailError': e.toString().replaceFirst('Exception: ', ''),
      });
    }
  }

  Future<void> updateStatus(String id, String status) async {
    await _orders.doc(id).update({
      'status': status,
      'statusUpdatedAt': DateTime.now().toIso8601String(),
    });
  }

  /// Marks order delivered with closing payment details.
  /// [discount] = remaining balance − [actualPaid] (forgiven amount).
  Future<void> deliverAndClose({
    required String id,
    required double actualPaid,
    required double discount,
    String paymentMode = '',
  }) async {
    final now = DateTime.now().toIso8601String();
    await _orders.doc(id).update({
      'status': StoreOrderStatus.delivered,
      'actualPaid': actualPaid,
      'discount': discount,
      'paymentMode': paymentMode.trim(),
      'balanceAmount': 0,
      'closedAt': now,
      'statusUpdatedAt': now,
    });
  }

  Future<void> updateAdvance(String id, double advanceReceived, double balanceAmount) async {
    await _orders.doc(id).update({
      'advanceReceived': advanceReceived,
      'balanceAmount': balanceAmount,
    });
  }

  Future<void> deleteOrder(String id, {String deletedBy = ''}) async {
    await _orders.doc(id).update(SoftDelete.markFields(deletedBy: deletedBy));
  }

  Future<void> permanentlyDeleteOrder(String id) async {
    await _orders.doc(id).delete();
  }

  Future<void> restoreOrder(String id) async {
    await _orders.doc(id).update(SoftDelete.restoreFields());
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

  Future<void> resendEmail(StoreOrderModel order) async {
    final shop = await _shopSettings.get();
    final notifyEmails = shop.orderNotifyEmails;
    final draft = order.pendingEmail.isEmpty
        ? _email.draftStoreOrderPlacedEmail(order, recipients: notifyEmails)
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

  Future<void> markEmailDone(String id) async {
    await _orders.doc(id).update({
      'emailNotified': true,
      'emailNotifiedAt': DateTime.now().toIso8601String(),
      'emailError': FieldValue.delete(),
    });
  }
}

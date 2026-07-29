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
  }) async* {
    final cache = <String, StoreOrderModel>{};
    var primed = false;

    await for (final snap in resilientQuerySnapshots(_orders.limit(limit))) {
      if (!primed) {
        cache.clear();
        var i = 0;
        for (final doc in snap.docs) {
          try {
            cache[doc.id] = StoreOrderModel.fromMap(doc.id, doc.data());
          } catch (_) {}
          i++;
          // Keep UI responsive while priming a large list.
          if (i % 40 == 0) await Future<void>.delayed(Duration.zero);
        }
        primed = true;
      } else {
        if (snap.docChanges.isEmpty) continue;
        for (final change in snap.docChanges) {
          switch (change.type) {
            case DocumentChangeType.removed:
              cache.remove(change.doc.id);
              break;
            case DocumentChangeType.added:
            case DocumentChangeType.modified:
              final data = change.doc.data();
              if (data == null) {
                cache.remove(change.doc.id);
                break;
              }
              try {
                final prev = cache[change.doc.id];
                // Email status updates should not re-parse items.
                if (prev != null &&
                    (data['customerName'] as String? ?? '') == prev.customerName &&
                    (data['status'] as String? ?? '') == prev.status &&
                    ((data['items'] is List) ? (data['items'] as List).length : 0) ==
                        prev.items.length &&
                    ((data['advanceReceived'] as num?)?.toDouble() ?? 0) ==
                        prev.advanceReceived) {
                  cache[change.doc.id] = prev.copyWith(
                    emailNotified: data['emailNotified'] as bool? ?? prev.emailNotified,
                    emailError: data['emailError'] as String? ?? prev.emailError,
                    pendingEmail: data['pendingEmail'] is Map
                        ? PendingEmailDraft.fromMap(
                            Map<String, dynamic>.from(data['pendingEmail'] as Map),
                          )
                        : prev.pendingEmail,
                    deletedAt: SoftDelete.parseDeletedAt(data['deletedAt']),
                    clearDeletedAt:
                        SoftDelete.parseDeletedAt(data['deletedAt']) == null &&
                            prev.deletedAt != null,
                  );
                } else {
                  cache[change.doc.id] =
                      StoreOrderModel.fromMap(change.doc.id, data);
                }
              } catch (_) {
                cache.remove(change.doc.id);
              }
              break;
          }
        }
      }

      final list = cache.values
          .where((e) => includeDeleted ? e.isDeleted : !e.isDeleted)
          .toList(growable: false)
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      yield list;
    }
  }

  Future<void> _prepareAndSendEmail(String id, StoreOrderModel order) async {
    PendingEmailDraft? draft;
    try {
      final shop = await _shopSettings.get().timeout(const Duration(seconds: 12));
      final notifyEmails = shop.orderNotifyEmails;
      draft = _email.draftStoreOrderPlacedEmail(order, recipients: notifyEmails);
      // Send first — do not write pendingEmail until a failure (avoids Pending queue flash).
      await _email.sendPendingDraft(draft);
      await _orders.doc(id).update({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'shopNotifyEmail': draft.recipientsLabel,
        'pendingEmail': draft.toMap(),
        'emailError': FieldValue.delete(),
      });
    } catch (e) {
      final err = e.toString().replaceFirst('Exception: ', '');
      try {
        await _orders.doc(id).update({
          'emailNotified': false,
          'emailError': err,
          if (draft != null) 'pendingEmail': draft.toMap(),
          if (draft != null) 'shopNotifyEmail': draft.recipientsLabel,
        });
      } catch (_) {
        // Order save already succeeded; pending-email mark is best-effort.
      }
    }
  }

  Stream<List<StoreOrderModel>> watchPendingEmail({int limit = 300}) {
    return watchAll(limit: limit).map(
      (list) => list
          .where((e) => !e.emailNotified && e.emailError.trim().isNotEmpty)
          .toList(growable: false),
    );
  }

  /// Creates the order immediately, then drafts/sends shop email in background.
  /// On email failure the order stays with [pendingEmail] for later resend.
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

    // Save first — do not wait for shop settings or EmailJS.
    // Cap wait: Firestore can ack late while the doc is already visible in Console.
    final write = doc.set({
      ...order.toMap(),
      'emailNotified': false,
    });
    // Avoid unhandled late errors if we proceed after timeout.
    unawaited(write.then((_) {}, onError: (_) {}));
    try {
      await write.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      // Continue — write is often already synced; UI must not stay on "Saving…".
    }

    // Always start email after the write attempt (never gated on UI).
    unawaited(_prepareAndSendEmail(doc.id, order));

    return CreateStoreOrderResult(order: order);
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

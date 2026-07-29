import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sj_app/core/firestore/firestore_client.dart';
import 'package:sj_app/core/firestore/firestore_paths.dart';
import 'package:sj_app/core/firestore/resilient_snapshots.dart';
import 'package:sj_app/data/models/cart_item.dart';
import 'package:sj_app/data/models/enquiry_model.dart';
import 'package:sj_app/data/models/pending_email_draft.dart';
import 'package:sj_app/data/models/soft_delete.dart';
import 'package:sj_app/data/repositories/shop_settings_repository.dart';
import 'package:sj_app/data/services/email_service.dart';

/// Result of submitting an enquiry (saved immediately; email in background).
class SubmitEnquiryResult {
  const SubmitEnquiryResult({required this.enquiryId});

  final String enquiryId;
}

/// Firestore access for the `enquiries` collection (offline / interest mode).
class EnquiryRepository {
  EnquiryRepository({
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

  CollectionReference<Map<String, dynamic>> get _enquiries =>
      _db.collection(FirestorePaths.enquiries);

  /// Saves enquiry immediately, then drafts/sends shop email in background.
  /// On email failure the enquiry stays with [emailError] for Pending emails retry.
  Future<SubmitEnquiryResult> submitInterest({
    required String customerName,
    required String mobileNumber,
    required String city,
    required List<CartItem> items,
    String email = '',
    String notes = '',
    String? userId,
    String? username,
  }) async {
    if (items.isEmpty) throw Exception('No products selected.');
    final name = customerName.trim();
    final mobile = mobileNumber.trim();
    final cityValue = city.trim();
    if (name.isEmpty) throw Exception('Name is required.');
    if (mobile.isEmpty) throw Exception('Mobile number is required.');
    if (cityValue.isEmpty) throw Exception('City is required.');

    final approxTotal = items.fold<double>(0, (acc, item) => acc + item.linePaidTotal);
    final now = DateTime.now();
    final doc = _enquiries.doc();
    final productIds = items.map((e) => e.product.id).where((s) => s.isNotEmpty).toList();
    final productCodes =
        items.map((e) => e.product.displayProductId).where((s) => s.isNotEmpty).toList();
    final customerEmail = email.trim();
    final customerNotes = notes.trim();

    // Persist first — no shop-settings wait; omit base64 images (keeps write small/fast).
    final write = doc.set({
      'customerName': name,
      'mobileNumber': mobile,
      'email': customerEmail,
      'city': cityValue,
      'notes': customerNotes,
      'userId': userId ?? '',
      'username': username ?? '',
      'items': items.map(_enquiryItemMap).toList(),
      'productIds': productIds,
      'productCodes': productCodes,
      'approxTotal': approxTotal,
      'type': 'interest',
      'status': 'new',
      'createdAt': now.toIso8601String(),
      'emailNotified': false,
    });
    unawaited(write.then((_) {}, onError: (_) {}));
    try {
      await write.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      // Doc often already synced; do not keep the submit spinner spinning.
    }

    unawaited(
      _prepareAndSendEmail(
        enquiryId: doc.id,
        customerName: name,
        mobile: mobile,
        email: customerEmail,
        city: cityValue,
        notes: customerNotes,
        items: items,
        submittedAt: now,
      ),
    );

    return SubmitEnquiryResult(enquiryId: doc.id);
  }

  /// Enquiry line payload without heavy catalog photos.
  static Map<String, dynamic> _enquiryItemMap(CartItem item) {
    final map = item.toMap();
    map['imageUrl'] = '';
    return map;
  }

  Future<void> _prepareAndSendEmail({
    required String enquiryId,
    required String customerName,
    required String mobile,
    required String email,
    required String city,
    required String notes,
    required List<CartItem> items,
    required DateTime submittedAt,
  }) async {
    PendingEmailDraft? draft;
    try {
      final shop = await _shopSettings.get().timeout(const Duration(seconds: 12));
      final notifyEmails = shop.enquiryNotifyEmails;
      draft = _email.draftInterestEmail(
        enquiryId: enquiryId,
        customerName: customerName,
        mobile: mobile,
        email: email,
        city: city,
        notes: notes,
        items: items,
        recipients: notifyEmails,
        submittedAt: submittedAt,
      );
      await _email.sendPendingDraft(draft);
      await _enquiries.doc(enquiryId).update({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'shopNotifyEmail': draft.recipientsLabel,
        'pendingEmail': draft.toMap(),
        'emailError': FieldValue.delete(),
      });
    } catch (e) {
      final err = e.toString().replaceFirst('Exception: ', '');
      try {
        await _enquiries.doc(enquiryId).update({
          'emailNotified': false,
          'emailError': err,
          if (draft != null) 'pendingEmail': draft.toMap(),
          if (draft != null) 'shopNotifyEmail': draft.recipientsLabel,
        });
      } catch (_) {}
    }
  }

  Stream<List<EnquiryModel>> watchAllEnquiries({
    int limit = 200,
    bool includeDeleted = false,
  }) {
    return resilientQuerySnapshots(_enquiries.limit(limit)).map((snap) {
      var list =
          snap.docs.map((d) => EnquiryModel.fromMap(d.id, d.data())).toList();
      list = includeDeleted
          ? list.where((e) => e.isDeleted).toList()
          : list.where((e) => !e.isDeleted).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Stream<List<EnquiryModel>> watchPendingEmail({int limit = 200}) {
    return watchAllEnquiries(limit: limit).map(
      (list) => list
          .where((e) => !e.emailNotified && e.emailError.trim().isNotEmpty)
          .toList(growable: false),
    );
  }

  Future<void> updateStatus(String enquiryId, String status) async {
    await _enquiries.doc(enquiryId).update({
      'status': status,
      'statusUpdatedAt': DateTime.now().toIso8601String(),
    });
  }

  /// Soft-delete — hides from live admin lists until permanently removed.
  Future<void> deleteEnquiry(String enquiryId, {String deletedBy = ''}) async {
    await _enquiries.doc(enquiryId).update(SoftDelete.markFields(deletedBy: deletedBy));
  }

  Future<void> permanentlyDeleteEnquiry(String enquiryId) async {
    await _enquiries.doc(enquiryId).delete();
  }

  Future<void> restoreEnquiry(String enquiryId) async {
    await _enquiries.doc(enquiryId).update(SoftDelete.restoreFields());
  }

  Future<int> clearDeletedEnquiries() async {
    var deleted = 0;
    while (true) {
      final snap = await _enquiries.limit(400).get();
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

  Future<void> resendEmail(EnquiryModel enquiry) async {
    final shop = await _shopSettings.get();
    final notifyEmails = shop.enquiryNotifyEmails;
    final draft = enquiry.pendingEmail.isEmpty
        ? _email.draftInterestEmailForEnquiry(enquiry, recipients: notifyEmails)
        : enquiry.pendingEmail.recipients.isEmpty
            ? PendingEmailDraft(
                subject: enquiry.pendingEmail.subject,
                content: enquiry.pendingEmail.content,
                recipients: notifyEmails,
              )
            : enquiry.pendingEmail;

    try {
      await _email.sendPendingDraft(draft);
      await _enquiries.doc(enquiry.id).update({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'emailError': FieldValue.delete(),
        'shopNotifyEmail': draft.recipientsLabel,
        'pendingEmail': draft.toMap(),
      });
    } catch (e) {
      final err = e.toString().replaceFirst('Exception: ', '');
      await _enquiries.doc(enquiry.id).update({
        'emailNotified': false,
        'emailError': err,
        'shopNotifyEmail': draft.recipientsLabel,
      });
      rethrow;
    }
  }

  Future<void> markEmailDone(String enquiryId) async {
    await _enquiries.doc(enquiryId).update({
      'emailNotified': true,
      'emailNotifiedAt': DateTime.now().toIso8601String(),
      'emailError': FieldValue.delete(),
    });
  }
}

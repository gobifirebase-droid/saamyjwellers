import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sammy_jewellers/core/firestore/firestore_paths.dart';
import 'package:sammy_jewellers/data/models/cart_item.dart';
import 'package:sammy_jewellers/data/models/enquiry_model.dart';
import 'package:sammy_jewellers/data/repositories/shop_settings_repository.dart';
import 'package:sammy_jewellers/data/services/email_service.dart';

/// Result of submitting an enquiry (saved immediately; email is background).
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
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _email = emailService ?? EmailService(shopSettingsRepository: shopSettingsRepository),
        _shopSettings = shopSettingsRepository ?? ShopSettingsRepository(firestore: firestore);

  final FirebaseFirestore _db;
  final EmailService _email;
  final ShopSettingsRepository _shopSettings;

  CollectionReference<Map<String, dynamic>> get _enquiries =>
      _db.collection(FirestorePaths.enquiries);

  /// Saves an enquiry and returns immediately. Shop email is sent in the
  /// background; failures are stored on the document for Admin → Pending emails.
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

    final shop = await _shopSettings.get();
    final notifyEmails = shop.enquiryNotifyEmails;
    final notifyEmail = notifyEmails.join(', ');
    final approxTotal = items.fold<double>(0, (acc, item) => acc + item.linePaidTotal);
    final now = DateTime.now();
    final doc = _enquiries.doc();
    final productIds = items.map((e) => e.product.id).where((s) => s.isNotEmpty).toList();
    final productCodes =
        items.map((e) => e.product.displayProductId).where((s) => s.isNotEmpty).toList();
    final customerEmail = email.trim();
    final customerNotes = notes.trim();

    await doc.set({
      'customerName': name,
      'mobileNumber': mobile,
      'email': customerEmail,
      'city': cityValue,
      'notes': customerNotes,
      'userId': userId ?? '',
      'username': username ?? '',
      'items': items.map((e) => e.toMap()).toList(),
      'productIds': productIds,
      'productCodes': productCodes,
      'approxTotal': approxTotal,
      'type': 'interest',
      'status': 'new',
      'createdAt': now.toIso8601String(),
      'emailNotified': false,
      'shopNotifyEmail': notifyEmail,
    });

    unawaited(
      _deliverInterestEmail(
        enquiryId: doc.id,
        customerName: name,
        mobile: mobile,
        email: customerEmail,
        city: cityValue,
        notes: customerNotes,
        items: items,
        notifyEmails: notifyEmails,
      ),
    );

    return SubmitEnquiryResult(enquiryId: doc.id);
  }

  Future<void> _deliverInterestEmail({
    required String enquiryId,
    required String customerName,
    required String mobile,
    required String email,
    required String city,
    required String notes,
    required List<CartItem> items,
    required List<String> notifyEmails,
  }) async {
    try {
      await _email.sendInterestEmail(
        enquiryId: enquiryId,
        customerName: customerName,
        mobile: mobile,
        email: email,
        city: city,
        notes: notes,
        items: items,
        notifyEmails: notifyEmails,
      );
      await _enquiries.doc(enquiryId).update({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'emailError': FieldValue.delete(),
        'shopNotifyEmail': notifyEmails.join(', '),
      });
    } catch (e) {
      final err = e.toString().replaceFirst('Exception: ', '');
      await _enquiries.doc(enquiryId).update({
        'emailNotified': false,
        'emailError': err,
        'shopNotifyEmail': notifyEmails.join(', '),
      });
    }
  }

  Stream<List<EnquiryModel>> watchAllEnquiries({int limit = 200}) {
    return _enquiries.limit(limit).snapshots().map((snap) {
      final list = snap.docs.map((d) => EnquiryModel.fromMap(d.id, d.data())).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Stream<List<EnquiryModel>> watchPendingEmail({int limit = 200}) {
    return watchAllEnquiries(limit: limit).map(
      (list) => list.where((e) => !e.emailNotified).toList(growable: false),
    );
  }

  Future<void> updateStatus(String enquiryId, String status) async {
    await _enquiries.doc(enquiryId).update({
      'status': status,
      'statusUpdatedAt': DateTime.now().toIso8601String(),
    });
  }

  Future<void> deleteEnquiry(String enquiryId) async {
    await _enquiries.doc(enquiryId).delete();
  }

  Future<void> resendEmail(EnquiryModel enquiry) async {
    final shop = await _shopSettings.get();
    final notifyEmails = shop.enquiryNotifyEmails;
    try {
      await _email.sendInterestEmailForEnquiry(enquiry, notifyEmails: notifyEmails);
      await _enquiries.doc(enquiry.id).update({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'emailError': FieldValue.delete(),
        'shopNotifyEmail': notifyEmails.join(', '),
      });
    } catch (e) {
      final err = e.toString().replaceFirst('Exception: ', '');
      await _enquiries.doc(enquiry.id).update({
        'emailNotified': false,
        'emailError': err,
        'shopNotifyEmail': notifyEmails.join(', '),
      });
      rethrow;
    }
  }

  Future<int> clearAllEnquiries() async {
    var deleted = 0;
    while (true) {
      final snap = await _enquiries.limit(400).get();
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

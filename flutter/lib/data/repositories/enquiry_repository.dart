import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sammy_jewellers/core/firestore/firestore_paths.dart';
import 'package:sammy_jewellers/data/models/cart_item.dart';
import 'package:sammy_jewellers/data/models/enquiry_model.dart';
import 'package:sammy_jewellers/data/repositories/shop_settings_repository.dart';
import 'package:sammy_jewellers/data/services/email_service.dart';

/// Firestore access for the `enquiries` collection (offline / interest mode).
class EnquiryRepository {
  EnquiryRepository({
    FirebaseFirestore? firestore,
    EmailService? emailService,
    ShopSettingsRepository? shopSettingsRepository,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _email = emailService ?? EmailService(),
        _shopSettings = shopSettingsRepository ?? ShopSettingsRepository(firestore: firestore);

  final FirebaseFirestore _db;
  final EmailService _email;
  final ShopSettingsRepository _shopSettings;

  CollectionReference<Map<String, dynamic>> get _enquiries => _db.collection(FirestorePaths.enquiries);

  /// Saves an enquiry and emails the shop with the product details. Used
  /// when online ordering is off, so sales can follow up directly.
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
    if (items.isEmpty) throw Exception('No products selected.');
    final name = customerName.trim();
    final mobile = mobileNumber.trim();
    final cityValue = city.trim();
    if (name.isEmpty) throw Exception('Name is required.');
    if (mobile.isEmpty) throw Exception('Mobile number is required.');
    if (cityValue.isEmpty) throw Exception('City is required.');

    final shop = await _shopSettings.get();
    final notifyEmail = shop.enquiryNotifyEmail;
    final approxTotal = items.fold<double>(0, (acc, item) => acc + item.linePaidTotal);
    final now = DateTime.now();
    final doc = _enquiries.doc();
    final productIds = items.map((e) => e.product.id).where((s) => s.isNotEmpty).toList();
    final productCodes =
        items.map((e) => e.product.displayProductId).where((s) => s.isNotEmpty).toList();

    await doc.set({
      'customerName': name,
      'mobileNumber': mobile,
      'email': email.trim(),
      'city': cityValue,
      'notes': notes.trim(),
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

    try {
      await _email.sendInterestEmail(
        enquiryId: doc.id,
        customerName: name,
        mobile: mobile,
        email: email.trim(),
        city: cityValue,
        notes: notes.trim(),
        items: items,
        notifyEmail: notifyEmail,
      );
      await doc.update({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'emailError': FieldValue.delete(),
      });
    } catch (e) {
      // Enquiry is saved; a failed notification email must not block the customer.
      await doc.update({'emailNotified': false, 'emailError': e.toString()});
    }

    return doc.id;
  }

  Stream<List<EnquiryModel>> watchAllEnquiries({int limit = 200}) {
    return _enquiries.limit(limit).snapshots().map((snap) {
      final list = snap.docs.map((d) => EnquiryModel.fromMap(d.id, d.data())).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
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

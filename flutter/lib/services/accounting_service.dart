import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/accounting_models.dart';
import '../models/shop_settings.dart';
import 'accounting_email_service.dart';
import 'product_service.dart';

class CloseDayResult {
  const CloseDayResult({required this.emailSent, this.emailError});

  final bool emailSent;
  final String? emailError;
}

class AccountingService {
  AccountingService({
    FirebaseFirestore? firestore,
    AccountingEmailService? emailService,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _email = emailService ?? AccountingEmailService();

  final FirebaseFirestore _db;
  final AccountingEmailService _email;
  static const _root = 'accounting';
  static const _current = 'current';
  static const _history = 'history';
  static const _sales = 'sales';
  static const _expenses = 'expenses';

  DocumentReference<Map<String, dynamic>> get _currentRef =>
      _db.collection(_root).doc(_current);

  CollectionReference<Map<String, dynamic>> get _salesRef =>
      _currentRef.collection(_sales);

  CollectionReference<Map<String, dynamic>> get _expensesRef =>
      _currentRef.collection(_expenses);

  CollectionReference<Map<String, dynamic>> get _historyRef =>
      _db.collection(_root).doc(_history).collection('days');

  String _historyDocId(String businessDate, int version) =>
      '${businessDate}_v$version';

  Future<int> _nextHistoryVersion(String businessDate) async {
    final snap = await _historyRef
        .where('businessDate', isEqualTo: businessDate)
        .get();
    return snap.docs.length + 1;
  }

  /// Live open day: current doc + sales + expenses subcollections.
  Stream<AccountingOpenDay> watchOpenDay() {
    late StreamController<AccountingOpenDay> controller;
    final subs = <StreamSubscription<dynamic>>[];

    controller = StreamController<AccountingOpenDay>(
      onListen: () {
        Future<void> refresh() async {
          if (controller.isClosed) return;
          try {
            controller.add(await _loadOpenDay());
          } catch (e, st) {
            if (!controller.isClosed) {
              controller.addError(e, st);
            }
          }
        }

        subs.add(_currentRef.snapshots().listen((_) => refresh()));
        subs.add(_salesRef.snapshots().listen((_) => refresh()));
        subs.add(_expensesRef.snapshots().listen((_) => refresh()));
        refresh();
      },
      onCancel: () async {
        for (final s in subs) {
          await s.cancel();
        }
        subs.clear();
      },
    );
    return controller.stream;
  }

  Future<AccountingOpenDay> getOpenDay() => _loadOpenDay();

  Future<AccountingOpenDay> _loadOpenDay() async {
    final doc = await _currentRef.get();
    final data = doc.data();
    final businessDate =
        data?['businessDate'] as String? ?? AccountingModels.todayKey();
    final opening = (data?['openingBalance'] as num?)?.toDouble() ?? 0;

    final salesSnap = await _salesRef.orderBy('saleDate').get();
    final expSnap = await _expensesRef.orderBy('expenseDate').get();

    final sales = salesSnap.docs
        .map((d) => AccountingSale.fromMap(d.id, d.data()))
        .toList();
    final expenses = expSnap.docs
        .map((d) => AccountingExpense.fromMap(d.id, d.data()))
        .toList();

    return AccountingOpenDay(
      businessDate: businessDate,
      openingBalance: opening,
      sales: sales,
      expenses: expenses,
    );
  }

  Stream<List<AccountingDayHistory>> watchHistory({int limit = 60}) {
    return _historyRef
        .orderBy('closedAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => AccountingDayHistory.fromMap(d.id, d.data()))
              .toList(),
        );
  }

  Future<void> ensureTodaySession() async {
    final today = AccountingModels.todayKey();
    final doc = await _currentRef.get();
    if (!doc.exists) {
      await _currentRef.set({
        'businessDate': today,
        'openingBalance': 0,
        'updatedAt': DateTime.now().toIso8601String(),
      });
    }
  }

  Future<void> setOpeningBalance(double amount) async {
    await ensureTodaySession();
    await _currentRef.set({
      'businessDate': AccountingModels.todayKey(),
      'openingBalance': amount,
      'updatedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }

  Future<void> addSale({
    required String customerName,
    required String productName,
    required double weightGrams,
    required double amount,
    DateTime? saleDate,
  }) async {
    await ensureTodaySession();
    final date = saleDate ?? DateTime.now();
    await _salesRef.add({
      'customerName': customerName.trim(),
      'productName': productName.trim(),
      'weightGrams': weightGrams,
      'amount': amount,
      'saleDate': date.toIso8601String(),
    });
  }

  Future<void> deleteSale(String id) async {
    await _salesRef.doc(id).delete();
  }

  Future<void> updateSale({
    required String id,
    required String customerName,
    required String productName,
    required double weightGrams,
    required double amount,
    DateTime? saleDate,
  }) async {
    final patch = <String, dynamic>{
      'customerName': customerName.trim(),
      'productName': productName.trim(),
      'weightGrams': weightGrams,
      'amount': amount,
    };
    if (saleDate != null) {
      patch['saleDate'] = saleDate.toIso8601String();
    }
    await _salesRef.doc(id).update(patch);
  }

  Future<void> addExpense({
    required String description,
    required double amount,
    DateTime? expenseDate,
  }) async {
    await ensureTodaySession();
    final date = expenseDate ?? DateTime.now();
    await _expensesRef.add({
      'description': description.trim(),
      'amount': amount,
      'expenseDate': date.toIso8601String(),
    });
  }

  Future<void> deleteExpense(String id) async {
    await _expensesRef.doc(id).delete();
  }

  /// Close day: archive to history, email report, then reset current session.
  Future<CloseDayResult> closeDay({required double actualCounterBalance}) async {
    final open = await _loadOpenDay();
    final expected = open.expectedClosing;
    final variance = actualCounterBalance - expected;
    final now = DateTime.now();
    final dayKey = open.businessDate;
    final version = await _nextHistoryVersion(dayKey);
    final historyDoc = _historyRef.doc(_historyDocId(dayKey, version));

    final notifyEmail = await ProductService().getShopSettings().then(
          (s) => s.enquiryNotifyEmail.trim().isNotEmpty
              ? s.enquiryNotifyEmail.trim()
              : ShopSettings.defaultEnquiryNotifyEmail,
        );

    await historyDoc.set({
      'businessDate': dayKey,
      'closeVersion': version,
      'openingBalance': open.openingBalance,
      'totalSales': open.totalSales,
      'totalExpenses': open.totalExpenses,
      'expectedClosing': expected,
      'actualCounterBalance': actualCounterBalance,
      'variance': variance,
      'sales': open.sales.map((s) => s.toMap()).toList(),
      'expenses': open.expenses.map((e) => e.toMap()).toList(),
      'closedAt': now.toIso8601String(),
      'emailNotified': false,
      'shopNotifyEmail': notifyEmail,
    });

    String? emailError;
    var emailSent = false;
    try {
      await _email.sendCloseDayReport(
        openDay: open,
        actualCounterBalance: actualCounterBalance,
        expectedClosing: expected,
        variance: variance,
        closedAt: now,
      );
      emailSent = true;
      await historyDoc.update({
        'emailNotified': true,
        'emailNotifiedAt': now.toIso8601String(),
        'emailError': FieldValue.delete(),
      });
    } catch (e) {
      emailError = e.toString();
      await historyDoc.update({
        'emailNotified': false,
        'emailError': emailError,
      });
    }

    await _clearCurrentEntries();
    await _currentRef.set({
      'businessDate': AccountingModels.todayKey(),
      'openingBalance': 0,
      'lastClosedAt': now.toIso8601String(),
      'updatedAt': now.toIso8601String(),
    });

    return CloseDayResult(emailSent: emailSent, emailError: emailError);
  }

  Future<void> _clearCurrentEntries() async {
    final batch = _db.batch();
    final sales = await _salesRef.get();
    for (final d in sales.docs) {
      batch.delete(d.reference);
    }
    final expenses = await _expensesRef.get();
    for (final d in expenses.docs) {
      batch.delete(d.reference);
    }
    await batch.commit();
  }

  /// Reset today's open session (sales, expenses, opening balance).
  Future<void> resetCurrentSession() async {
    await _clearCurrentEntries();
    await _currentRef.set({
      'businessDate': AccountingModels.todayKey(),
      'openingBalance': 0,
      'updatedAt': DateTime.now().toIso8601String(),
    });
  }

  /// Delete all archived closed-day records.
  Future<int> clearAllHistory() async {
    var deleted = 0;
    while (true) {
      final snap = await _historyRef.limit(400).get();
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

  /// Clear history and reset the open session.
  Future<void> clearAllAccountingData() async {
    await clearAllHistory();
    await resetCurrentSession();
  }
}

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sj_app/core/firestore/firestore_client.dart';
import 'package:sj_app/core/firestore/firestore_paths.dart';
import 'package:sj_app/core/firestore/resilient_snapshots.dart';
import 'package:sj_app/data/models/accounting_models.dart';
import 'package:sj_app/data/models/pending_email_draft.dart';
import 'package:sj_app/data/models/soft_delete.dart';
import 'package:sj_app/data/repositories/shop_settings_repository.dart';
import 'package:sj_app/data/services/email_service.dart';

class CloseDayResult {
  const CloseDayResult({
    this.emailSent = false,
    this.emailPending = false,
    this.emailError,
  });

  final bool emailSent;
  final bool emailPending;
  final String? emailError;
}

/// Firestore access for the daily accounting book: the open day
/// (`accounting/current` + sales/expenses subcollections) and its closed-day
/// history (`accounting/history/days`).
class AccountingRepository {
  AccountingRepository({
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

  DocumentReference<Map<String, dynamic>> get _currentRef =>
      _db.collection(FirestorePaths.accounting).doc(FirestorePaths.accountingCurrentDoc);

  CollectionReference<Map<String, dynamic>> get _salesRef =>
      _currentRef.collection(FirestorePaths.accountingSalesSubcollection);

  CollectionReference<Map<String, dynamic>> get _expensesRef =>
      _currentRef.collection(FirestorePaths.accountingExpensesSubcollection);

  CollectionReference<Map<String, dynamic>> get _historyRef => _db
      .collection(FirestorePaths.accounting)
      .doc(FirestorePaths.accountingHistoryDoc)
      .collection(FirestorePaths.accountingHistoryDaysSubcollection);

  String _historyDocId(String businessDate, int version) => '${businessDate}_v$version';

  /// Waits for a Firestore write briefly; continues if the client ack hangs
  /// (doc often already visible in Console).
  Future<void> _awaitWrite(
    Future<void> write, {
    Duration timeout = const Duration(seconds: 6),
  }) async {
    unawaited(write.then((_) {}, onError: (_) {}));
    try {
      await write.timeout(timeout);
    } on TimeoutException {
      // Ignore — caller proceeds so UI is not stuck on "Closing day…".
    }
  }

  /// Live open day: current doc + sales + expenses subcollections merged.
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
            if (!controller.isClosed) controller.addError(e, st);
          }
        }

        subs.add(resilientDocSnapshots(_currentRef).listen((_) => refresh()));
        subs.add(resilientQuerySnapshots(_salesRef).listen((_) => refresh()));
        subs.add(resilientQuerySnapshots(_expensesRef).listen((_) => refresh()));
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
    final businessDate = data?['businessDate'] as String? ?? AccountingModels.todayKey();
    final opening = (data?['openingBalance'] as num?)?.toDouble() ?? 0;

    final salesSnap = await _salesRef.orderBy('saleDate').get();
    final expSnap = await _expensesRef.orderBy('expenseDate').get();

    return AccountingOpenDay(
      businessDate: businessDate,
      openingBalance: opening,
      sales: salesSnap.docs.map((d) => AccountingSale.fromMap(d.id, d.data())).toList(),
      expenses: expSnap.docs.map((d) => AccountingExpense.fromMap(d.id, d.data())).toList(),
    );
  }

  Stream<List<AccountingDayHistory>> watchHistory({
    int limit = 60,
    bool includeDeleted = false,
  }) async* {
    final cache = <String, AccountingDayHistory>{};
    var primed = false;

    await for (final snap in resilientQuerySnapshots(
      _historyRef.orderBy('closedAt', descending: true).limit(limit),
    )) {
      if (!primed) {
        cache.clear();
        for (final doc in snap.docs) {
          try {
            cache[doc.id] = AccountingDayHistory.fromMap(doc.id, doc.data());
          } catch (_) {}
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
                final newDeletedAt = SoftDelete.parseDeletedAt(data['deletedAt']);
                // Soft-delete / restore only flips deletedAt — reuse prior parse
                // so the UI does not re-decode large sales/expenses payloads.
                if (prev != null &&
                    (data['businessDate'] as String? ?? prev.businessDate) ==
                        prev.businessDate &&
                    ((data['closeVersion'] as num?)?.toInt() ?? prev.closeVersion) ==
                        prev.closeVersion &&
                    ((data['totalSales'] as num?)?.toDouble() ?? prev.totalSales) ==
                        prev.totalSales &&
                    ((data['totalExpenses'] as num?)?.toDouble() ?? prev.totalExpenses) ==
                        prev.totalExpenses) {
                  cache[change.doc.id] = AccountingDayHistory(
                    id: prev.id,
                    businessDate: prev.businessDate,
                    closeVersion: prev.closeVersion,
                    openingBalance: prev.openingBalance,
                    totalSales: prev.totalSales,
                    totalExpenses: prev.totalExpenses,
                    expectedClosing: prev.expectedClosing,
                    actualCounterBalance: prev.actualCounterBalance,
                    variance: prev.variance,
                    closedAt: prev.closedAt,
                    sales: prev.sales,
                    expenses: prev.expenses,
                    deletedAt: newDeletedAt,
                    emailNotified:
                        data['emailNotified'] as bool? ?? prev.emailNotified,
                    emailError: data['emailError'] as String? ?? prev.emailError,
                    pendingEmail: data['pendingEmail'] is Map
                        ? PendingEmailDraft.fromMap(
                            Map<String, dynamic>.from(data['pendingEmail'] as Map),
                          )
                        : prev.pendingEmail,
                  );
                } else {
                  cache[change.doc.id] =
                      AccountingDayHistory.fromMap(change.doc.id, data);
                }
              } catch (_) {
                cache.remove(change.doc.id);
              }
              break;
          }
        }
      }

      final list = cache.values
          .where((d) => includeDeleted ? d.isDeleted : !d.isDeleted)
          .toList(growable: false)
        ..sort((a, b) => b.closedAt.compareTo(a.closedAt));
      yield list;
    }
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
    await _salesRef.add({
      'customerName': customerName.trim(),
      'productName': productName.trim(),
      'weightGrams': weightGrams,
      'amount': amount,
      'saleDate': (saleDate ?? DateTime.now()).toIso8601String(),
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
    if (saleDate != null) patch['saleDate'] = saleDate.toIso8601String();
    await _salesRef.doc(id).update(patch);
  }

  Future<void> addExpense({
    required String description,
    required double amount,
    DateTime? expenseDate,
  }) async {
    await ensureTodaySession();
    await _expensesRef.add({
      'description': description.trim(),
      'amount': amount,
      'expenseDate': (expenseDate ?? DateTime.now()).toIso8601String(),
    });
  }

  Future<void> deleteExpense(String id) async {
    await _expensesRef.doc(id).delete();
  }

  /// Archives the open day, resets opening, clears entries, and emails —
  /// returns immediately so Confirm close never sits on “Closing day…”.
  ///
  /// Pass [openDay] from the live screen to avoid reloading sales/expenses.
  Future<CloseDayResult> closeDay({
    required double actualCounterBalance,
    AccountingOpenDay? openDay,
  }) async {
    final open = openDay ??
        await _loadOpenDay().timeout(
          const Duration(seconds: 8),
          onTimeout: () => throw TimeoutException('Could not load today’s accounting in time.'),
        );
    final expected = open.expectedClosing;
    final variance = actualCounterBalance - expected;
    final now = DateTime.now();
    final dayKey = open.businessDate;
    // Skip history count query — timestamp version is unique enough.
    final version = now.millisecondsSinceEpoch;
    final historyDoc = _historyRef.doc(_historyDocId(dayKey, version));

    unawaited(
      _runCloseDayPipeline(
        historyDoc: historyDoc,
        open: open,
        actualCounterBalance: actualCounterBalance,
        expectedClosing: expected,
        variance: variance,
        closedAt: now,
        dayKey: dayKey,
        version: version,
      ),
    );

    return const CloseDayResult(emailPending: true);
  }

  Future<void> _runCloseDayPipeline({
    required DocumentReference<Map<String, dynamic>> historyDoc,
    required AccountingOpenDay open,
    required double actualCounterBalance,
    required double expectedClosing,
    required double variance,
    required DateTime closedAt,
    required String dayKey,
    required int version,
  }) async {
    // Clear sales/expenses without blocking the email.
    unawaited(() async {
      try {
        await _deleteKnownEntries(
          saleIds: open.sales.map((s) => s.id).toList(growable: false),
          expenseIds: open.expenses.map((e) => e.id).toList(growable: false),
        );
        await _clearCurrentEntries();
      } catch (_) {}
    }());

    // Reset opening so the live screen clears quickly.
    unawaited(
      _awaitWrite(
        _currentRef.set({
          'businessDate': AccountingModels.todayKey(),
          'openingBalance': 0,
          'lastClosedAt': closedAt.toIso8601String(),
          'updatedAt': closedAt.toIso8601String(),
        }),
        timeout: const Duration(seconds: 8),
      ),
    );

    // Draft email first so history + pending list have content even if send fails.
    PendingEmailDraft? draft;
    try {
      final settings = await _shopSettings.get().timeout(const Duration(seconds: 10));
      draft = _email.draftCloseDayReport(
        openDay: open,
        actualCounterBalance: actualCounterBalance,
        expectedClosing: expectedClosing,
        variance: variance,
        closedAt: closedAt,
        recipients: settings.orderNotifyEmails,
      );
    } catch (_) {
      // Still archive; send path records the error.
    }

    await _awaitWrite(
      historyDoc.set({
        'businessDate': dayKey,
        'closeVersion': version,
        'openingBalance': open.openingBalance,
        'totalSales': open.totalSales,
        'totalExpenses': open.totalExpenses,
        'expectedClosing': expectedClosing,
        'actualCounterBalance': actualCounterBalance,
        'variance': variance,
        'sales': open.sales.map((s) => s.toMap()).toList(),
        'expenses': open.expenses.map((e) => e.toMap()).toList(),
        'closedAt': closedAt.toIso8601String(),
        'emailNotified': false,
        'shopNotifyEmail': draft?.recipientsLabel ?? '',
        // Do not write pendingEmail yet — only after a failed send.
      }),
      timeout: const Duration(seconds: 15),
    );

    // Send immediately — do not wait for entry clears.
    await _sendCloseDayEmailInBackground(
      historyDocId: historyDoc.id,
      open: open,
      actualCounterBalance: actualCounterBalance,
      expectedClosing: expectedClosing,
      variance: variance,
      closedAt: closedAt,
      preparedDraft: draft,
    );
  }

  Future<void> _sendCloseDayEmailInBackground({
    required String historyDocId,
    required AccountingOpenDay open,
    required double actualCounterBalance,
    required double expectedClosing,
    required double variance,
    required DateTime closedAt,
    PendingEmailDraft? preparedDraft,
  }) async {
    PendingEmailDraft? draft = preparedDraft;
    try {
      if (draft == null || draft.recipients.isEmpty) {
        final settings = await _shopSettings.get().timeout(const Duration(seconds: 12));
        draft = _email.draftCloseDayReport(
          openDay: open,
          actualCounterBalance: actualCounterBalance,
          expectedClosing: expectedClosing,
          variance: variance,
          closedAt: closedAt,
          recipients: settings.orderNotifyEmails,
        );
      }

      await _email.sendPendingDraft(draft);
      await _historyRef.doc(historyDocId).set({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'emailError': FieldValue.delete(),
        'shopNotifyEmail': draft.recipientsLabel,
        'pendingEmail': draft.toMap(),
      }, SetOptions(merge: true));
    } catch (e) {
      final emailError = e.toString().replaceFirst('Exception: ', '');
      try {
        await _historyRef.doc(historyDocId).set({
          'emailNotified': false,
          'emailError': emailError,
          if (draft != null) 'pendingEmail': draft.toMap(),
          if (draft != null) 'shopNotifyEmail': draft.recipientsLabel,
        }, SetOptions(merge: true));
      } catch (_) {}
    }
  }

  Stream<List<AccountingDayHistory>> watchPendingEmail({int limit = 60}) {
    return watchHistory(limit: limit).map(
      (list) => list
          .where((e) => !e.isDeleted && !e.emailNotified && e.emailError.trim().isNotEmpty)
          .toList(growable: false),
    );
  }

  Future<void> resendCloseDayEmail(AccountingDayHistory day) async {
    final shop = await _shopSettings.get();
    final notifyEmails = shop.orderNotifyEmails;
    final draft = day.pendingEmail.isEmpty
        ? _email.draftCloseDayReport(
            openDay: day.toOpenDay(),
            actualCounterBalance: day.actualCounterBalance,
            expectedClosing: day.expectedClosing,
            variance: day.variance,
            closedAt: day.closedAt,
            recipients: notifyEmails,
          )
        : day.pendingEmail.recipients.isEmpty
            ? PendingEmailDraft(
                subject: day.pendingEmail.subject,
                content: day.pendingEmail.content,
                recipients: notifyEmails,
              )
            : day.pendingEmail;

    try {
      await _email.sendPendingDraft(draft);
      await _historyRef.doc(day.id).set({
        'emailNotified': true,
        'emailNotifiedAt': DateTime.now().toIso8601String(),
        'emailError': FieldValue.delete(),
        'shopNotifyEmail': draft.recipientsLabel,
        'pendingEmail': draft.toMap(),
      }, SetOptions(merge: true));
    } catch (e) {
      final err = e.toString().replaceFirst('Exception: ', '');
      await _historyRef.doc(day.id).set({
        'emailNotified': false,
        'emailError': err,
        'shopNotifyEmail': draft.recipientsLabel,
        'pendingEmail': draft.toMap(),
      }, SetOptions(merge: true));
      rethrow;
    }
  }

  Future<void> markCloseDayEmailDone(String id) async {
    await _historyRef.doc(id).set({
      'emailNotified': true,
      'emailNotifiedAt': DateTime.now().toIso8601String(),
      'emailError': FieldValue.delete(),
    }, SetOptions(merge: true));
  }

  Future<void> _deleteKnownEntries({
    required List<String> saleIds,
    required List<String> expenseIds,
  }) async {
    const chunk = 400;
    Future<void> commitChunk(List<DocumentReference> refs) async {
      if (refs.isEmpty) return;
      final batch = _db.batch();
      for (final ref in refs) {
        batch.delete(ref);
      }
      await _awaitWrite(batch.commit(), timeout: const Duration(seconds: 8));
    }

    for (var i = 0; i < saleIds.length; i += chunk) {
      await commitChunk(
        saleIds.skip(i).take(chunk).map(_salesRef.doc).toList(growable: false),
      );
    }
    for (var i = 0; i < expenseIds.length; i += chunk) {
      await commitChunk(
        expenseIds.skip(i).take(chunk).map(_expensesRef.doc).toList(growable: false),
      );
    }
  }

  Future<void> _clearCurrentEntries() async {
    // Bound the wipe so a hung Firestore get/commit cannot loop forever.
    for (var attempt = 0; attempt < 20; attempt++) {
      QuerySnapshot<Map<String, dynamic>> sales;
      QuerySnapshot<Map<String, dynamic>> expenses;
      try {
        sales = await _salesRef.limit(400).get().timeout(const Duration(seconds: 6));
        expenses = await _expensesRef.limit(400).get().timeout(const Duration(seconds: 6));
      } on TimeoutException {
        break;
      }
      if (sales.docs.isEmpty && expenses.docs.isEmpty) break;
      final batch = _db.batch();
      for (final d in sales.docs) {
        batch.delete(d.reference);
      }
      for (final d in expenses.docs) {
        batch.delete(d.reference);
      }
      await _awaitWrite(batch.commit(), timeout: const Duration(seconds: 8));
    }
  }

  Future<void> resetCurrentSession() async {
    await _clearCurrentEntries();
    await _currentRef.set({
      'businessDate': AccountingModels.todayKey(),
      'openingBalance': 0,
      'updatedAt': DateTime.now().toIso8601String(),
    });
  }

  Future<void> softDeleteHistoryDay(String id) async {
    await _historyRef.doc(id).update(SoftDelete.markFields());
  }

  Future<void> restoreHistoryDay(String id) async {
    await _historyRef.doc(id).update(SoftDelete.restoreFields());
  }

  Future<void> permanentlyDeleteHistoryDay(String id) async {
    await _historyRef.doc(id).delete();
  }

  /// Soft-deletes by document id only (no re-download of large sales/expenses payloads).
  Future<int> softDeleteHistoryByIds(List<String> ids) async {
    if (ids.isEmpty) return 0;
    const chunk = 400;
    var n = 0;
    final mark = SoftDelete.markFields();
    for (var i = 0; i < ids.length; i += chunk) {
      final slice = ids.skip(i).take(chunk).toList(growable: false);
      final batch = _db.batch();
      for (final id in slice) {
        batch.update(_historyRef.doc(id), mark);
      }
      await _awaitWrite(batch.commit(), timeout: const Duration(seconds: 8));
      n += slice.length;
    }
    return n;
  }

  /// Hard-deletes by document id only.
  Future<int> permanentlyDeleteHistoryByIds(List<String> ids) async {
    if (ids.isEmpty) return 0;
    const chunk = 400;
    var n = 0;
    for (var i = 0; i < ids.length; i += chunk) {
      final slice = ids.skip(i).take(chunk).toList(growable: false);
      final batch = _db.batch();
      for (final id in slice) {
        batch.delete(_historyRef.doc(id));
      }
      await _awaitWrite(batch.commit(), timeout: const Duration(seconds: 8));
      n += slice.length;
    }
    return n;
  }

  /// Soft-deletes every live closed-day record. Prefer [softDeleteHistoryByIds]
  /// with ids from the history list to avoid re-fetching huge day docs.
  Future<int> softDeleteAllHistory({List<String>? ids}) async {
    if (ids != null) return softDeleteHistoryByIds(ids);

    var n = 0;
    QueryDocumentSnapshot<Map<String, dynamic>>? cursor;
    for (var page = 0; page < 50; page++) {
      Query<Map<String, dynamic>> q = _historyRef.limit(400);
      if (cursor != null) {
        q = q.startAfterDocument(cursor);
      }
      QuerySnapshot<Map<String, dynamic>> snap;
      try {
        snap = await q.get().timeout(const Duration(seconds: 10));
      } on TimeoutException {
        break;
      }
      if (snap.docs.isEmpty) break;
      cursor = snap.docs.last;
      final liveIds = <String>[];
      for (final doc in snap.docs) {
        if (SoftDelete.parseDeletedAt(doc.data()['deletedAt']) != null) continue;
        liveIds.add(doc.id);
      }
      if (liveIds.isNotEmpty) {
        n += await softDeleteHistoryByIds(liveIds);
      }
      if (snap.docs.length < 400) break;
    }
    return n;
  }

  /// Permanently removes soft-deleted history docs.
  /// Prefer [permanentlyDeleteHistoryByIds] with ids from the deleted list.
  Future<int> permanentlyClearDeletedHistory({List<String>? ids}) async {
    if (ids != null) return permanentlyDeleteHistoryByIds(ids);

    var n = 0;
    QueryDocumentSnapshot<Map<String, dynamic>>? cursor;
    for (var page = 0; page < 50; page++) {
      Query<Map<String, dynamic>> q = _historyRef.limit(400);
      if (cursor != null) {
        q = q.startAfterDocument(cursor);
      }
      QuerySnapshot<Map<String, dynamic>> snap;
      try {
        snap = await q.get().timeout(const Duration(seconds: 10));
      } on TimeoutException {
        break;
      }
      if (snap.docs.isEmpty) break;
      cursor = snap.docs.last;
      final deletedIds = <String>[];
      for (final doc in snap.docs) {
        if (SoftDelete.parseDeletedAt(doc.data()['deletedAt']) == null) continue;
        deletedIds.add(doc.id);
      }
      if (deletedIds.isNotEmpty) {
        n += await permanentlyDeleteHistoryByIds(deletedIds);
      }
      if (snap.docs.length < 400) break;
    }
    return n;
  }

  /// @Deprecated Prefer [softDeleteAllHistory] — kept for callers expecting a wipe.
  Future<int> clearAllHistory() => softDeleteAllHistory();

  Future<void> clearAllAccountingData() async {
    await softDeleteAllHistory();
    await resetCurrentSession();
  }
}

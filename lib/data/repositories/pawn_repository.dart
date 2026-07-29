import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sj_app/core/firestore/firestore_client.dart';
import 'package:sj_app/core/firestore/firestore_paths.dart';
import 'package:sj_app/core/firestore/resilient_snapshots.dart';
import 'package:sj_app/data/models/pawn_ticket.dart';
import 'package:sj_app/data/models/soft_delete.dart';

/// Firestore access for admin pawn / pledge tickets.
class PawnRepository {
  PawnRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirestoreClient.instance.db;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _tickets =>
      _db.collection(FirestorePaths.pawnTickets);

  DocumentReference<Map<String, dynamic>> get _counterRef =>
      _db.collection(FirestorePaths.meta).doc(FirestorePaths.pawnTicketCounterDoc);

  Stream<List<PawnTicket>> watchTickets({bool includeDeleted = false}) {
    return resilientQuerySnapshots(_tickets).map((snap) {
      final list = snap.docs
          .map((d) => PawnTicket.fromMap(d.id, d.data()))
          .where((t) => includeDeleted ? t.isDeleted : !t.isDeleted)
          .toList();
      list.sort((a, b) => b.openDate.compareTo(a.openDate));
      return list;
    });
  }

  Future<PawnTicket?> getTicket(String id) async {
    final doc = await _tickets.doc(id).get();
    if (!doc.exists || doc.data() == null) return null;
    return PawnTicket.fromMap(doc.id, doc.data()!);
  }

  Future<String> _nextTicketNo() async {
    return _db.runTransaction((tx) async {
      final snap = await tx.get(_counterRef);
      final last = (snap.data()?['last'] as num?)?.toInt() ?? 0;
      final next = last + 1;
      tx.set(_counterRef, {'last': next}, SetOptions(merge: true));
      return 'PW-${next.toString().padLeft(6, '0')}';
    });
  }

  Future<String> createTicket(PawnTicket draft) async {
    final name = draft.customerName.trim();
    final mobile = draft.mobileNumber.trim();
    if (name.isEmpty) throw Exception('Customer name is required.');
    if (mobile.isEmpty) throw Exception('Mobile number is required.');
    final items = draft.effectiveItems;
    if (items.isEmpty) throw Exception('Add at least one item.');
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item.itemType.trim().isEmpty) {
        throw Exception('Item ${i + 1}: type is required.');
      }
      if (item.weightGrams <= 0) {
        throw Exception('Item ${i + 1}: weight must be greater than 0.');
      }
    }
    if (draft.loanAmount <= 0) throw Exception('Loan amount must be greater than 0.');
    if (draft.interestPercent < 0) {
      throw Exception('Interest % cannot be negative.');
    }

    final ticketNo = await _nextTicketNo();
    final now = DateTime.now();
    final ref = _tickets.doc();
    final ticket = draft.copyWith(
      ticketNo: ticketNo,
      status: PawnStatus.normalize(draft.status),
      items: items
          .map(
            (e) => e.copyWith(
              itemType: e.itemType.trim(),
              note: e.note.trim(),
            ),
          )
          .toList(),
    );
    await ref.set({
      ...ticket.toMap(),
      'ticketNo': ticketNo,
      'createdAt': now.toIso8601String(),
      'customerName': name,
      'mobileNumber': mobile,
    });
    return ref.id;
  }

  Future<void> updateTicket(PawnTicket ticket) async {
    if (ticket.id.isEmpty) throw Exception('Missing ticket id.');
    final items = ticket.effectiveItems;
    if (items.isEmpty) throw Exception('Add at least one item.');
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item.itemType.trim().isEmpty) {
        throw Exception('Item ${i + 1}: type is required.');
      }
      if (item.weightGrams <= 0) {
        throw Exception('Item ${i + 1}: weight must be greater than 0.');
      }
    }
    await _tickets.doc(ticket.id).set(
          ticket
              .copyWith(
                items: items
                    .map(
                      (e) => e.copyWith(
                        itemType: e.itemType.trim(),
                        note: e.note.trim(),
                      ),
                    )
                    .toList(),
              )
              .toMap(),
          SetOptions(merge: true),
        );
  }

  Future<void> addPayment({
    required String ticketId,
    required double amount,
    String note = '',
    String kind = 'payment',
    DateTime? paidAt,
  }) async {
    if (amount <= 0) throw Exception('Payment amount must be greater than 0.');
    final doc = await _tickets.doc(ticketId).get();
    if (!doc.exists || doc.data() == null) {
      throw Exception('Ticket not found.');
    }
    final ticket = PawnTicket.fromMap(doc.id, doc.data()!);
    if (!PawnStatus.isOpen(ticket.status)) {
      throw Exception('Cannot add payment to a ${ticket.status} ticket.');
    }
    final payment = PawnPayment(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      amount: amount,
      paidAt: paidAt ?? DateTime.now(),
      note: note.trim(),
      kind: kind,
    );
    final next = [...ticket.payments, payment];
    await _tickets.doc(ticketId).update({
      'payments': next.map((e) => e.toMap()).toList(),
    });
  }

  Future<void> setStatus(String ticketId, String status) async {
    await _tickets.doc(ticketId).update({
      'status': PawnStatus.normalize(status),
    });
  }

  Future<void> setNextReviewDate(String ticketId, DateTime? date) async {
    if (date == null) {
      await _tickets.doc(ticketId).update({
        'nextReviewDate': FieldValue.delete(),
      });
      return;
    }
    await _tickets.doc(ticketId).update({
      'nextReviewDate': date.toIso8601String(),
    });
  }

  /// Closes / redeems with 30-day month interest settlement.
  ///
  /// [months] and [interestPercent] override the auto-calculated values when set
  /// (used when staff adjusts settlement at redeem time).
  Future<PawnTicket> closeTicket({
    required String ticketId,
    required String status,
    DateTime? closedAt,
    int? months,
    double? interestPercent,
  }) async {
    final closedStatus = PawnStatus.normalize(status);
    if (closedStatus != PawnStatus.redeemed &&
        closedStatus != PawnStatus.closed &&
        closedStatus != PawnStatus.auction) {
      throw Exception('Close status must be Redeemed, Closed, or Auction.');
    }
    final doc = await _tickets.doc(ticketId).get();
    if (!doc.exists || doc.data() == null) {
      throw Exception('Ticket not found.');
    }
    final ticket = PawnTicket.fromMap(doc.id, doc.data()!);
    final when = closedAt ?? DateTime.now();
    final settledMonths = months ?? ticket.monthsAsOf(when);
    if (settledMonths < 1) {
      throw Exception('Months must be at least 1.');
    }
    final settledRate = interestPercent ?? ticket.interestPercent;
    if (settledRate < 0) {
      throw Exception('Interest % cannot be negative.');
    }
    final interest = PawnInterest.interestAmount(
      loanAmount: ticket.loanAmount,
      interestPercent: settledRate,
      months: settledMonths,
    );
    final due = ticket.loanAmount + interest - ticket.totalPaid;
    final balance = due < 0 ? 0.0 : due;
    final updated = ticket.copyWith(
      status: closedStatus,
      closedAt: when,
      closingMonths: settledMonths,
      closingInterest: interest,
      closingBalance: balance,
      clearNextReviewDate: true,
    );
    await _tickets.doc(ticketId).set({
      ...updated.toMap(),
      'closingInterestPercent': settledRate,
    }, SetOptions(merge: true));
    return updated;
  }

  Future<void> softDelete(String ticketId) async {
    await _tickets.doc(ticketId).update(SoftDelete.markFields());
  }

  Future<void> restore(String ticketId) async {
    await _tickets.doc(ticketId).update(SoftDelete.restoreFields());
  }

  Future<void> permanentlyDelete(String ticketId) async {
    await _tickets.doc(ticketId).delete();
  }

  Future<int> softDeleteAllOpenTickets() async {
    var n = 0;
    QueryDocumentSnapshot<Map<String, dynamic>>? cursor;
    while (true) {
      Query<Map<String, dynamic>> q = _tickets.limit(400);
      if (cursor != null) q = q.startAfterDocument(cursor);
      final snap = await q.get();
      if (snap.docs.isEmpty) break;
      cursor = snap.docs.last;
      final batch = _db.batch();
      var batchCount = 0;
      for (final doc in snap.docs) {
        if (SoftDelete.parseDeletedAt(doc.data()['deletedAt']) != null) continue;
        batch.update(doc.reference, SoftDelete.markFields());
        batchCount++;
        n++;
      }
      if (batchCount > 0) await batch.commit();
      if (snap.docs.length < 400) break;
    }
    return n;
  }

  Future<int> permanentlyClearDeletedTickets() async {
    var n = 0;
    QueryDocumentSnapshot<Map<String, dynamic>>? cursor;
    while (true) {
      Query<Map<String, dynamic>> q = _tickets.limit(400);
      if (cursor != null) q = q.startAfterDocument(cursor);
      final snap = await q.get();
      if (snap.docs.isEmpty) break;
      cursor = snap.docs.last;
      final batch = _db.batch();
      var batchCount = 0;
      for (final doc in snap.docs) {
        if (SoftDelete.parseDeletedAt(doc.data()['deletedAt']) == null) continue;
        batch.delete(doc.reference);
        batchCount++;
        n++;
      }
      if (batchCount > 0) await batch.commit();
      if (snap.docs.length < 400) break;
    }
    return n;
  }
}

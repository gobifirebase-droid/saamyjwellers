import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sammy_jewellers/core/firestore/firestore_paths.dart';
import 'package:sammy_jewellers/data/models/pawn_ticket.dart';
import 'package:sammy_jewellers/data/models/soft_delete.dart';

/// Firestore access for admin pawn / pledge tickets.
class PawnRepository {
  PawnRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _tickets =>
      _db.collection(FirestorePaths.pawnTickets);

  DocumentReference<Map<String, dynamic>> get _counterRef =>
      _db.collection(FirestorePaths.meta).doc(FirestorePaths.pawnTicketCounterDoc);

  Stream<List<PawnTicket>> watchTickets({bool includeDeleted = false}) {
    return _tickets.snapshots().map((snap) {
      final list = snap.docs
          .map((d) => PawnTicket.fromMap(d.id, d.data()))
          .where((t) => includeDeleted || !t.isDeleted)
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
    if (draft.itemType.trim().isEmpty) {
      throw Exception('Item type is required.');
    }
    if (draft.weightGrams <= 0) throw Exception('Weight must be greater than 0.');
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
    await _tickets.doc(ticket.id).set(ticket.toMap(), SetOptions(merge: true));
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
  Future<PawnTicket> closeTicket({
    required String ticketId,
    required String status,
    DateTime? closedAt,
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
    final months = ticket.monthsAsOf(when);
    final interest = ticket.interestAsOf(when);
    final balance = ticket.balanceAsOf(when);
    final updated = ticket.copyWith(
      status: closedStatus,
      closedAt: when,
      closingMonths: months,
      closingInterest: interest,
      closingBalance: balance,
      clearNextReviewDate: true,
    );
    await _tickets.doc(ticketId).set(updated.toMap(), SetOptions(merge: true));
    return updated;
  }

  Future<void> softDelete(String ticketId) async {
    await _tickets.doc(ticketId).update(SoftDelete.markFields());
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/admin_page_scaffold.dart';
import 'package:sammy_jewellers/core/widgets/product_image.dart';
import 'package:sammy_jewellers/data/models/pawn_ticket.dart';
import 'package:sammy_jewellers/data/repositories/pawn_repository.dart';
import 'package:sammy_jewellers/features/admin/pawn/admin_pawn_form_screen.dart';

class AdminPawnDetailScreen extends StatefulWidget {
  const AdminPawnDetailScreen({super.key, required this.ticketId});

  final String ticketId;

  @override
  State<AdminPawnDetailScreen> createState() => _AdminPawnDetailScreenState();
}

class _AdminPawnDetailScreenState extends State<AdminPawnDetailScreen> {
  final _repo = PawnRepository();
  PawnTicket? _ticket;
  bool _loading = true;
  String? _error;

  final _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  final _dateFmt = DateFormat('dd MMM yyyy');

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final t = await _repo.getTicket(widget.ticketId);
      if (!mounted) return;
      setState(() {
        _ticket = t;
        _loading = false;
        if (t == null) _error = 'Ticket not found';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _addPayment() async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cream,
        title: const Text('Record payment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amountCtrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount (₹)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final amount = double.tryParse(amountCtrl.text.trim());
    amountCtrl.dispose();
    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (ok != true || amount == null) return;
    try {
      await _repo.addPayment(
        ticketId: widget.ticketId,
        amount: amount,
        note: note,
      );
      await _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _extendReview() async {
    final t = _ticket;
    if (t == null) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: t.nextReviewDate ?? DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (picked == null) return;
    await _repo.setNextReviewDate(widget.ticketId, picked);
    await _reload();
  }

  Future<void> _changeStatus() async {
    final t = _ticket;
    if (t == null) return;
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Set status'),
        children: [
          for (final s in PawnStatus.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, s),
              child: Text(s),
            ),
        ],
      ),
    );
    if (next == null) return;
    if (next == PawnStatus.redeemed ||
        next == PawnStatus.closed ||
        next == PawnStatus.auction) {
      await _close(status: next);
      return;
    }
    await _repo.setStatus(widget.ticketId, next);
    await _reload();
  }

  Future<void> _close({required String status}) async {
    final t = _ticket;
    if (t == null) return;
    final asOf = DateTime.now();
    final months = t.monthsAsOf(asOf);
    final interest = t.interestAsOf(asOf);
    final balance = t.balanceAsOf(asOf);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cream,
        title: Text('$status ticket?'),
        content: Text(
          'Open date: ${_dateFmt.format(t.openDate)}\n'
          'Months (30-day): $months\n'
          'Interest @ ${t.interestPercent}%: ${_currency.format(interest)}\n'
          'Paid so far: ${_currency.format(t.totalPaid)}\n'
          'Closing balance: ${_currency.format(balance)}',
          style: const TextStyle(height: 1.45),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
            child: Text(status),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _repo.closeTicket(ticketId: widget.ticketId, status: status, closedAt: asOf);
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ticket marked $status')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _ticket;
    return AdminPageScaffold(
      title: t?.ticketNo.isNotEmpty == true ? t!.ticketNo : 'Pawn ticket',
      actions: [
        if (t != null)
          IconButton(
            tooltip: 'Edit',
            onPressed: () async {
              final changed = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => AdminPawnFormScreen(ticket: t),
                ),
              );
              if (changed == true) _reload();
            },
            icon: const Icon(Icons.edit_outlined),
          ),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : t == null
                  ? const Center(child: Text('Not found'))
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: adminPanelDecoration(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      t.customerName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 18,
                                      ),
                                    ),
                                  ),
                                  _StatusChip(status: t.status),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(t.mobileNumber),
                              const SizedBox(height: 10),
                              _kv('Item', '${t.itemType} · ${t.weightGrams}g · ${t.purity}'),
                              _kv('Loan', _currency.format(t.loanAmount)),
                              _kv('Interest', '${t.interestPercent}% per 30-day month'),
                              _kv('Open date', _dateFmt.format(t.openDate)),
                              if (t.nextReviewDate != null)
                                _kv('Next review', _dateFmt.format(t.nextReviewDate!)),
                              if (t.notes.isNotEmpty) _kv('Notes', t.notes),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: adminPanelDecoration(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Current settlement',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 8),
                              _kv('Months so far', '${t.monthsAsOf()}'),
                              _kv('Interest due', _currency.format(t.interestAsOf())),
                              _kv('Paid', _currency.format(t.totalPaid)),
                              _kv(
                                'Balance now',
                                _currency.format(t.balanceAsOf()),
                                emphasize: true,
                              ),
                              if (t.closedAt != null) ...[
                                const Divider(),
                                _kv('Closed on', _dateFmt.format(t.closedAt!)),
                                if (t.closingMonths != null)
                                  _kv('Closing months', '${t.closingMonths}'),
                                if (t.closingInterest != null)
                                  _kv(
                                    'Closing interest',
                                    _currency.format(t.closingInterest!),
                                  ),
                                if (t.closingBalance != null)
                                  _kv(
                                    'Closing balance',
                                    _currency.format(t.closingBalance!),
                                    emphasize: true,
                                  ),
                              ],
                            ],
                          ),
                        ),
                        if (t.photos.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 110,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: t.photos.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 8),
                              itemBuilder: (_, i) => ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: 110,
                                  child: AppStoredImage(
                                    imageData: t.photos[i],
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (PawnStatus.isOpen(t.status)) ...[
                              FilledButton.icon(
                                onPressed: _addPayment,
                                icon: const Icon(Icons.payments_outlined),
                                label: const Text('Add payment'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.deepGold,
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: _extendReview,
                                icon: const Icon(Icons.event_repeat_outlined),
                                label: const Text('Extend review'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _close(status: PawnStatus.redeemed),
                                icon: const Icon(Icons.verified_outlined),
                                label: const Text('Redeem'),
                              ),
                            ],
                            OutlinedButton.icon(
                              onPressed: _changeStatus,
                              icon: const Icon(Icons.flag_outlined),
                              label: const Text('Status'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Payments',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        if (t.payments.isEmpty)
                          const Text(
                            'No payments yet',
                            style: TextStyle(color: Colors.black54),
                          )
                        else
                          ...t.payments.reversed.map(
                            (p) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.currency_rupee),
                              title: Text(_currency.format(p.amount)),
                              subtitle: Text(
                                '${_dateFmt.format(p.paidAt)}'
                                '${p.note.isEmpty ? '' : ' · ${p.note}'}',
                              ),
                            ),
                          ),
                      ],
                    ),
    );
  }

  Widget _kv(String label, String value, {bool emphasize = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(
                color: Colors.black.withValues(alpha: 0.55),
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
                color: emphasize ? AppColors.deepGold : Colors.black87,
                fontSize: emphasize ? 15 : 13.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    Color bg;
    final s = PawnStatus.normalize(status);
    if (s == PawnStatus.interestDue) {
      bg = Colors.orange.shade700;
    } else if (s == PawnStatus.redeemed) {
      bg = Colors.green.shade700;
    } else if (s == PawnStatus.auction) {
      bg = Colors.deepPurple.shade600;
    } else if (s == PawnStatus.closed) {
      bg = Colors.blueGrey.shade600;
    } else {
      bg = AppColors.deepGold;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

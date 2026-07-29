import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/firestore/firestore_user_message.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/core/widgets/admin_print_preview_screen.dart';
import 'package:sj_app/core/widgets/product_image.dart';
import 'package:sj_app/data/models/pawn_ticket.dart';
import 'package:sj_app/data/repositories/pawn_repository.dart';
import 'package:sj_app/features/admin/pawn/admin_pawn_form_screen.dart';
import 'package:sj_app/features/admin/pawn/pawn_ticket_pdf.dart';

class AdminPawnDetailScreen extends StatefulWidget {
  const AdminPawnDetailScreen({super.key, required this.ticketId});

  final String ticketId;

  @override
  State<AdminPawnDetailScreen> createState() => _AdminPawnDetailScreenState();
}

class _AdminPawnDetailScreenState extends State<AdminPawnDetailScreen> {
  late final PawnRepository _repo;
  PawnTicket? _ticket;
  bool _loading = true;
  String? _error;

  final _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  final _dateFmt = DateFormat('dd MMM yyyy');

  @override
  void initState() {
    super.initState();
    _repo = context.read<PawnRepository>();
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

  Future<void> _printTicket() async {
    final t = _ticket;
    if (t == null) return;
    await AdminPrintPreviewScreen.open(
      context,
      title: 'Print ticket',
      fileName: 'saamy_pawn_${t.ticketNo.isEmpty ? t.id : t.ticketNo}.pdf',
      onLayout: (_) => PawnTicketPdf.build(ticket: t),
    );
  }

  Future<void> _deleteTicket() async {
    final t = _ticket;
    if (t == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cream,
        title: const Text('Delete ticket?'),
        content: Text(
          'Move ${t.ticketNo.isEmpty ? 'this ticket' : t.ticketNo} to deleted? '
          'It will no longer appear in the active list.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _repo.softDelete(widget.ticketId);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ticket deleted')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(firestoreUserMessage(e, action: 'Delete ticket'))),
      );
    }
  }

  Future<void> _restoreTicket() async {
    try {
      await _repo.restore(widget.ticketId);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ticket restored')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(firestoreUserMessage(e, action: 'Restore ticket'))),
      );
    }
  }

  Future<void> _deleteForeverTicket() async {
    final t = _ticket;
    if (t == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cream,
        title: const Text('Delete forever?'),
        content: Text(
          'Permanently delete ${t.ticketNo.isEmpty ? 'this ticket' : t.ticketNo}? '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Delete forever'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _repo.permanentlyDelete(widget.ticketId);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ticket permanently deleted')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(firestoreUserMessage(e, action: 'Delete forever'))),
      );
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
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountCtrl,
                autofocus: true,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount (₹)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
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
      initialDate:
          t.nextReviewDate ?? DateTime.now().add(const Duration(days: 30)),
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
    final result = await showDialog<_RedeemSettlement>(
      context: context,
      builder: (ctx) => _RedeemSettlementDialog(
        ticket: t,
        status: status,
        asOf: asOf,
        currency: _currency,
        dateFmt: _dateFmt,
      ),
    );
    if (result == null) return;
    try {
      await _repo.closeTicket(
        ticketId: widget.ticketId,
        status: status,
        closedAt: asOf,
        months: result.months,
        interestPercent: result.interestPercent,
      );
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Ticket marked $status · balance ${_currency.format(result.closingBalance)}',
          ),
        ),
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
        if (t != null) ...[
          IconButton(
            tooltip: 'Print',
            onPressed: _printTicket,
            icon: const Icon(Icons.print_outlined),
          ),
          if (!t.isDeleted) ...[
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
            IconButton(
              tooltip: 'Delete',
              onPressed: _deleteTicket,
              icon: const Icon(Icons.delete_outline),
            ),
          ] else ...[
            IconButton(
              tooltip: 'Restore',
              onPressed: _restoreTicket,
              icon: const Icon(Icons.restore),
            ),
            IconButton(
              tooltip: 'Delete forever',
              onPressed: _deleteForeverTicket,
              icon: const Icon(Icons.delete_forever),
            ),
          ],
        ],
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
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 18,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(child: _StatusChip(status: t.status)),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(t.mobileNumber),
                              const SizedBox(height: 10),
                              _kv(
                                'Items',
                                '${t.effectiveItems.length} · '
                                '${t.totalWeightGrams.toStringAsFixed(2)} g total',
                              ),
                              _kv('Loan', _currency.format(t.loanAmount)),
                              _kv(
                                'Interest',
                                '${t.interestPercent}% per 30-day month',
                              ),
                              _kv('Open date', _dateFmt.format(t.openDate)),
                              if (t.nextReviewDate != null)
                                _kv(
                                  'Next review',
                                  _dateFmt.format(t.nextReviewDate!),
                                ),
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
                                'Pledged items',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 8),
                              if (t.effectiveItems.isEmpty)
                                const Text(
                                  'No items',
                                  style: TextStyle(color: Colors.black54),
                                )
                              else
                                for (var i = 0;
                                    i < t.effectiveItems.length;
                                    i++) ...[
                                  if (i > 0) const Divider(height: 16),
                                  Text(
                                    '${i + 1}. ${t.effectiveItems[i].itemType}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${t.effectiveItems[i].weightGrams} g · '
                                    '${t.effectiveItems[i].purity}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Colors.black.withValues(alpha: 0.7),
                                    ),
                                  ),
                                  if (t.effectiveItems[i].note.isNotEmpty)
                                    Text(
                                      t.effectiveItems[i].note,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: Colors.black54,
                                      ),
                                    ),
                                ],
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
                              _kv(
                                'Interest due',
                                _currency.format(t.interestAsOf()),
                              ),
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
                              separatorBuilder: (_, _) => const SizedBox(width: 8),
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
                                onPressed: () =>
                                    _close(status: PawnStatus.redeemed),
                                icon: const Icon(Icons.verified_outlined),
                                label: const Text('Redeem'),
                              ),
                            ],
                            OutlinedButton.icon(
                              onPressed: _changeStatus,
                              icon: const Icon(Icons.flag_outlined),
                              label: const Text('Status'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _printTicket,
                              icon: const Icon(Icons.print_outlined),
                              label: const Text('Print'),
                            ),
                            if (!t.isDeleted)
                              OutlinedButton.icon(
                                onPressed: _deleteTicket,
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.redAccent,
                                ),
                                label: const Text(
                                  'Delete',
                                  style: TextStyle(color: Colors.redAccent),
                                ),
                              )
                            else ...[
                              OutlinedButton.icon(
                                onPressed: _restoreTicket,
                                icon: const Icon(Icons.restore),
                                label: const Text('Restore'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _deleteForeverTicket,
                                icon: Icon(
                                  Icons.delete_forever,
                                  color: Colors.red.shade700,
                                ),
                                label: Text(
                                  'Delete forever',
                                  style: TextStyle(color: Colors.red.shade700),
                                ),
                              ),
                            ],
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
            width: 110,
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
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _RedeemSettlement {
  const _RedeemSettlement({
    required this.months,
    required this.interestPercent,
    required this.closingInterest,
    required this.closingBalance,
  });

  final int months;
  final double interestPercent;
  final double closingInterest;
  final double closingBalance;
}

class _RedeemSettlementDialog extends StatefulWidget {
  const _RedeemSettlementDialog({
    required this.ticket,
    required this.status,
    required this.asOf,
    required this.currency,
    required this.dateFmt,
  });

  final PawnTicket ticket;
  final String status;
  final DateTime asOf;
  final NumberFormat currency;
  final DateFormat dateFmt;

  @override
  State<_RedeemSettlementDialog> createState() =>
      _RedeemSettlementDialogState();
}

class _RedeemSettlementDialogState extends State<_RedeemSettlementDialog> {
  late final TextEditingController _monthsCtrl;
  late final TextEditingController _rateCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    final suggestedMonths = widget.ticket.monthsAsOf(widget.asOf);
    _monthsCtrl = TextEditingController(text: '$suggestedMonths');
    _rateCtrl = TextEditingController(
      text: widget.ticket.interestPercent.toString(),
    );
  }

  @override
  void dispose() {
    _monthsCtrl.dispose();
    _rateCtrl.dispose();
    super.dispose();
  }

  int? get _months {
    final n = int.tryParse(_monthsCtrl.text.trim());
    if (n == null || n < 1) return null;
    return n;
  }

  double? get _rate {
    final n = double.tryParse(_rateCtrl.text.trim());
    if (n == null || n < 0) return null;
    return n;
  }

  double get _interest {
    final months = _months;
    final rate = _rate;
    if (months == null || rate == null) return 0;
    return PawnInterest.interestAmount(
      loanAmount: widget.ticket.loanAmount,
      interestPercent: rate,
      months: months,
    );
  }

  double get _balance {
    final due = widget.ticket.loanAmount + _interest - widget.ticket.totalPaid;
    return due < 0 ? 0 : due;
  }

  void _submit() {
    final months = _months;
    final rate = _rate;
    if (months == null) {
      setState(() => _error = 'Enter months (at least 1)');
      return;
    }
    if (rate == null) {
      setState(() => _error = 'Enter a valid interest %');
      return;
    }
    Navigator.pop(
      context,
      _RedeemSettlement(
        months: months,
        interestPercent: rate,
        closingInterest: _interest,
        closingBalance: _balance,
      ),
    );
  }

  void _resetSuggested() {
    setState(() {
      _monthsCtrl.text = '${widget.ticket.monthsAsOf(widget.asOf)}';
      _rateCtrl.text = widget.ticket.interestPercent.toString();
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.ticket;
    final suggestedMonths = t.monthsAsOf(widget.asOf);
    final canCalc = _months != null && _rate != null;

    return AlertDialog(
      backgroundColor: AppColors.cream,
      title: Text('${widget.status} — adjust settlement'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Open ${widget.dateFmt.format(t.openDate)} · '
                'Loan ${widget.currency.format(t.loanAmount)} · '
                'Paid ${widget.currency.format(t.totalPaid)}',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: Colors.black.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Suggested: $suggestedMonths month(s) @ ${t.interestPercent}%',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _monthsCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Months (30-day) *',
                  helperText: 'Adjust if settlement differs from auto count',
                  isDense: true,
                ),
                onChanged: (_) => setState(() => _error = null),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _rateCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Interest % / month *',
                  helperText: 'Adjust rate for this closing only',
                  isDense: true,
                ),
                onChanged: (_) => setState(() => _error = null),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: adminPanelDecoration(radius: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'New closing figures',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    _line(
                      'Interest',
                      canCalc
                          ? widget.currency.format(_interest)
                          : '—',
                    ),
                    _line(
                      'Closing balance',
                      canCalc
                          ? widget.currency.format(_balance)
                          : '—',
                      emphasize: true,
                    ),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _resetSuggested,
          child: const Text('Reset'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
          child: Text(widget.status),
        ),
      ],
    );
  }

  Widget _line(String label, String value, {bool emphasize = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: Colors.black.withValues(alpha: 0.6),
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
              color: emphasize ? AppColors.deepGold : Colors.black87,
              fontSize: emphasize ? 15 : 13.5,
            ),
          ),
        ],
      ),
    );
  }
}

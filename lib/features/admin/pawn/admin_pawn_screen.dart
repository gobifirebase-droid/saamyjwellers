import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/firestore/firestore_user_message.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/data/models/pawn_ticket.dart';
import 'package:sj_app/data/repositories/pawn_repository.dart';
import 'package:sj_app/features/admin/pawn/admin_pawn_detail_screen.dart';
import 'package:sj_app/features/admin/pawn/admin_pawn_form_screen.dart';

class AdminPawnScreen extends StatefulWidget {
  const AdminPawnScreen({super.key});

  @override
  State<AdminPawnScreen> createState() => _AdminPawnScreenState();
}

class _AdminPawnScreenState extends State<AdminPawnScreen> {
  late final PawnRepository _repo;
  final _ticketCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();

  String? _statusFilter;
  DateTime? _openFrom;
  DateTime? _openTo;
  bool _filtersExpanded = false;
  bool _showDeleted = false;
  bool _busy = false;

  final _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  final _dateFmt = DateFormat('dd MMM yyyy');

  @override
  void initState() {
    super.initState();
    _repo = context.read<PawnRepository>();
  }

  @override
  void dispose() {
    _ticketCtrl.dispose();
    _mobileCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  List<PawnTicket> _filtered(List<PawnTicket> all) {
    final ticketQ = _ticketCtrl.text.trim().toLowerCase();
    final mobileQ = _mobileCtrl.text.trim().toLowerCase();
    final nameQ = _nameCtrl.text.trim().toLowerCase();
    final status = _statusFilter;

    return all.where((t) {
      if (ticketQ.isNotEmpty &&
          !t.ticketNo.toLowerCase().contains(ticketQ) &&
          !t.id.toLowerCase().contains(ticketQ)) {
        return false;
      }
      if (mobileQ.isNotEmpty && !t.mobileNumber.toLowerCase().contains(mobileQ)) {
        return false;
      }
      if (nameQ.isNotEmpty && !t.customerName.toLowerCase().contains(nameQ)) {
        return false;
      }
      if (status != null && PawnStatus.normalize(t.status) != status) {
        return false;
      }
      if (_openFrom != null) {
        final from = DateTime(_openFrom!.year, _openFrom!.month, _openFrom!.day);
        final open = DateTime(t.openDate.year, t.openDate.month, t.openDate.day);
        if (open.isBefore(from)) return false;
      }
      if (_openTo != null) {
        final to = DateTime(_openTo!.year, _openTo!.month, _openTo!.day);
        final open = DateTime(t.openDate.year, t.openDate.month, t.openDate.day);
        if (open.isAfter(to)) return false;
      }
      return true;
    }).toList();
  }

  Future<void> _pickFrom() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _openFrom ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) setState(() => _openFrom = picked);
  }

  Future<void> _pickTo() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _openTo ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) setState(() => _openTo = picked);
  }

  void _clearFilters() {
    setState(() {
      _ticketCtrl.clear();
      _mobileCtrl.clear();
      _nameCtrl.clear();
      _statusFilter = null;
      _openFrom = null;
      _openTo = null;
    });
  }

  Future<void> _softDeleteOne(PawnTicket t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete ticket?'),
        content: Text(
          'Soft-delete ${t.ticketNo.isEmpty ? 'this ticket' : t.ticketNo}? '
          'It will move to deleted.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _repo.softDelete(t.id);
      if (!mounted) return;
      _showSnack('Ticket deleted');
    } catch (e) {
      if (!mounted) return;
      _showSnack(firestoreUserMessage(e, action: 'Delete ticket'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreOne(PawnTicket t) async {
    setState(() => _busy = true);
    try {
      await _repo.restore(t.id);
      if (!mounted) return;
      _showSnack('Ticket restored');
    } catch (e) {
      if (!mounted) return;
      _showSnack(firestoreUserMessage(e, action: 'Restore ticket'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteForeverOne(PawnTicket t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete forever?'),
        content: Text(
          'Permanently delete ${t.ticketNo.isEmpty ? 'this ticket' : t.ticketNo}? '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Delete forever'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _repo.permanentlyDelete(t.id);
      if (!mounted) return;
      _showSnack('Ticket permanently deleted');
    } catch (e) {
      if (!mounted) return;
      _showSnack(firestoreUserMessage(e, action: 'Delete forever'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<T?> _runWithProgressDialog<T>(Future<T> Function() work) async {
    if (!mounted) return null;
    BuildContext? dialogContext;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        useRootNavigator: true,
        builder: (ctx) {
          dialogContext = ctx;
          return const PopScope(
            canPop: false,
            child: Center(
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              ),
            ),
          );
        },
      ),
    );
    await Future<void>.delayed(Duration.zero);
    try {
      return await work();
    } finally {
      final ctx = dialogContext;
      if (ctx != null && ctx.mounted) {
        Navigator.of(ctx).pop();
      }
    }
  }

  Future<void> _softDeleteAll() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete all tickets?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Soft-deletes every live pawn ticket. Type DELETE to confirm.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(labelText: 'Type DELETE', isDense: true),
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim() == 'DELETE'),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Move to deleted'),
          ),
        ],
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => ctrl.dispose());
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final n = await _runWithProgressDialog(() => _repo.softDeleteAllOpenTickets());
      if (!mounted) return;
      _showSnack(n == null || n == 0 ? 'Nothing to clear' : 'Moved $n ticket(s) to deleted');
    } catch (e) {
      if (!mounted) return;
      _showSnack(firestoreUserMessage(e, action: 'Clear tickets'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearTrash() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Permanently clear deleted?'),
        content: const Text(
          'Permanently removes soft-deleted tickets. Cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Clear permanently'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final n = await _runWithProgressDialog(() => _repo.permanentlyClearDeletedTickets());
      if (!mounted) return;
      _showSnack(n == null || n == 0 ? 'Trash already empty' : 'Removed $n deleted ticket(s)');
    } catch (e) {
      if (!mounted) return;
      _showSnack(firestoreUserMessage(e, action: 'Clear trash'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminPageScaffold(
      title: 'Pawn / Pledge',
      actions: [
        IconButton(
          tooltip: _showDeleted ? 'Clear trash' : 'Delete all tickets',
          onPressed: _busy ? null : (_showDeleted ? _clearTrash : _softDeleteAll),
          icon: Icon(
            _showDeleted ? Icons.delete_forever_outlined : Icons.delete_sweep_outlined,
            color: Colors.red.shade700,
          ),
        ),
      ],
      floatingActionButton: _showDeleted
          ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                final created = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(builder: (_) => const AdminPawnFormScreen()),
                );
                if (created == true && mounted) setState(() {});
              },
              backgroundColor: AppColors.deepGold,
              icon: const Icon(Icons.add),
              label: const Text('New ticket'),
            ),
      body: StreamBuilder<List<PawnTicket>>(
        stream: _repo.watchTickets(includeDeleted: _showDeleted),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text(firestoreUserMessage(snap.error!)));
          }
          final all = snap.data ?? [];
          final list = _filtered(all);

          return Column(
            children: [
              Material(
                color: AppColors.softGoldBg.withValues(alpha: 0.45),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(
                    children: [
                      FilterChip(
                        label: Text(_showDeleted ? 'Showing deleted' : 'Show deleted'),
                        selected: _showDeleted,
                        onSelected: _busy ? null : (v) => setState(() => _showDeleted = v),
                      ),
                      const Spacer(),
                      if (_busy)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Container(
                  decoration: adminPanelDecoration(),
                  child: ExpansionTile(
                    initiallyExpanded: _filtersExpanded,
                    onExpansionChanged: (v) =>
                        setState(() => _filtersExpanded = v),
                    title: const Text(
                      'Search & filters',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    children: [
                      TextField(
                        controller: _ticketCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Ticket no.',
                          isDense: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Customer name',
                          isDense: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _mobileCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Mobile',
                          isDense: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String?>(
                        initialValue: _statusFilter,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Status',
                          isDense: true,
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('All'),
                          ),
                          ...PawnStatus.values.map(
                            (s) => DropdownMenuItem<String?>(
                              value: s,
                              child: Text(
                                s,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (v) => setState(() => _statusFilter = v),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _pickFrom,
                              child: Text(
                                _openFrom == null
                                    ? 'Open from'
                                    : 'From ${_dateFmt.format(_openFrom!)}',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _pickTo,
                              child: Text(
                                _openTo == null
                                    ? 'Open to'
                                    : 'To ${_dateFmt.format(_openTo!)}',
                              ),
                            ),
                          ),
                        ],
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _clearFilters,
                          child: const Text('Clear filters'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${list.length} of ${all.length} ticket(s)',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? Center(
                        child: Text(
                          _showDeleted
                              ? 'No deleted tickets'
                              : 'No pawn tickets found',
                          style: const TextStyle(color: Colors.black54),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final t = list[i];
                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        AdminPawnDetailScreen(ticketId: t.id),
                                  ),
                                );
                              },
                              child: Ink(
                                decoration: adminPanelDecoration(),
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            t.ticketNo,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.deepGold,
                                            ),
                                          ),
                                        ),
                                        if (!t.isDeleted)
                                          IconButton(
                                            tooltip: 'Delete',
                                            visualDensity: VisualDensity.compact,
                                            onPressed:
                                                _busy ? null : () => _softDeleteOne(t),
                                            icon: const Icon(Icons.delete_outline, size: 20),
                                          )
                                        else ...[
                                          IconButton(
                                            tooltip: 'Restore',
                                            visualDensity: VisualDensity.compact,
                                            onPressed:
                                                _busy ? null : () => _restoreOne(t),
                                            icon: const Icon(Icons.restore, size: 20),
                                          ),
                                          IconButton(
                                            tooltip: 'Delete forever',
                                            visualDensity: VisualDensity.compact,
                                            onPressed:
                                                _busy ? null : () => _deleteForeverOne(t),
                                            icon: Icon(
                                              Icons.delete_forever,
                                              size: 20,
                                              color: Colors.red.shade700,
                                            ),
                                          ),
                                        ],
                                        Flexible(
                                          child: Text(
                                            t.isDeleted ? 'Deleted' : t.status,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.end,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.black.withValues(
                                                alpha: 0.65,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      t.customerName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                    ),
                                    Text(
                                      '${t.mobileNumber} · ${t.itemsLabel}'
                                      '${t.effectiveItems.length > 1 ? ' (${t.effectiveItems.length})' : ''}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Loan ${_currency.format(t.loanAmount)} · '
                                      '${t.interestPercent}%/mo · '
                                      '${t.totalWeightGrams.toStringAsFixed(1)}g · '
                                      'Open ${_dateFmt.format(t.openDate)}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: Colors.black.withValues(
                                          alpha: 0.7,
                                        ),
                                      ),
                                    ),
                                    if (PawnStatus.isOpen(t.status) && !t.isDeleted)
                                      Text(
                                        'Balance now ${_currency.format(t.balanceAsOf())}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.deepGold,
                                          fontSize: 13,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

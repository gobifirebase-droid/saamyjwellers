import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/firestore/firestore_user_message.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/core/widgets/admin_print_preview_screen.dart';
import 'package:sj_app/data/models/accounting_models.dart';
import 'package:sj_app/data/repositories/accounting_repository.dart';
import 'package:sj_app/data/services/pdf_service.dart';
import 'package:sj_app/features/admin/accounting/utils/accounting_history_filter.dart';

class AdminAccountingHistoryScreen extends StatefulWidget {
  const AdminAccountingHistoryScreen({super.key});

  @override
  State<AdminAccountingHistoryScreen> createState() => _AdminAccountingHistoryScreenState();
}

class _AdminAccountingHistoryScreenState extends State<AdminAccountingHistoryScreen> {
  late final AccountingRepository _repo;
  final _customerCtrl = TextEditingController();
  final _saleMinCtrl = TextEditingController();
  final _saleMaxCtrl = TextEditingController();
  final _expMinCtrl = TextEditingController();
  final _expMaxCtrl = TextEditingController();

  bool _filtersVisible = false;
  bool _showDeleted = false;
  DateTime? _fromDate;
  DateTime? _toDate;
  TallyFilter _tallyFilter = TallyFilter.all;

  /// Stable stream so setState does not resubscribe and re-parse every day doc.
  Stream<List<AccountingDayHistory>>? _historyStream;
  bool? _streamIncludeDeleted;

  /// Optimistic hide while Firestore delete/update is in flight.
  final Set<String> _optimisticallyHiddenIds = {};

  /// Last ids from the history stream (avoids re-fetching large day docs on clear-all).
  List<String> _lastHistoryIds = const [];

  Stream<List<AccountingDayHistory>> get _cachedHistoryStream {
    if (_historyStream == null || _streamIncludeDeleted != _showDeleted) {
      _streamIncludeDeleted = _showDeleted;
      _optimisticallyHiddenIds.clear();
      _historyStream = _repo.watchHistory(limit: 500, includeDeleted: _showDeleted);
    }
    return _historyStream!;
  }

  @override
  void initState() {
    super.initState();
    _repo = context.read<AccountingRepository>();
  }

  @override
  void dispose() {
    _customerCtrl.dispose();
    _saleMinCtrl.dispose();
    _saleMaxCtrl.dispose();
    _expMinCtrl.dispose();
    _expMaxCtrl.dispose();
    super.dispose();
  }

  AccountingHistoryFilters get _filters => AccountingHistoryFilters(
        fromDate: _fromDate,
        toDate: _toDate,
        saleAmountMin: double.tryParse(_saleMinCtrl.text.trim()),
        saleAmountMax: double.tryParse(_saleMaxCtrl.text.trim()),
        customerQuery: _customerCtrl.text,
        expenseAmountMin: double.tryParse(_expMinCtrl.text.trim()),
        expenseAmountMax: double.tryParse(_expMaxCtrl.text.trim()),
        tallyFilter: _tallyFilter,
      );

  void _clearFilters() {
    setState(() {
      _fromDate = null;
      _toDate = null;
      _customerCtrl.clear();
      _saleMinCtrl.clear();
      _saleMaxCtrl.clear();
      _expMinCtrl.clear();
      _expMaxCtrl.clear();
      _tallyFilter = TallyFilter.all;
    });
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final initial = isFrom ? (_fromDate ?? DateTime.now()) : (_toDate ?? _fromDate ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
      } else {
        _toDate = picked;
      }
    });
  }

  Future<void> _printReport(List<FilteredAccountingDay> filtered) async {
    if (filtered.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nothing to print for current filters')),
      );
      return;
    }
    final filters = _filters;
    await AdminPrintPreviewScreen.open(
      context,
      title: 'Print accounting report',
      fileName: 'saamy_accounting_history.pdf',
      onLayout: (_) => AccountingHistoryReportPdf.build(days: filtered, filters: filters),
    );
  }

  Future<void> _printSingleReport(FilteredAccountingDay filteredDay) async {
    final filters = AccountingHistoryFilters(
      fromDate: AccountingModels.parseDayKey(filteredDay.day.businessDate),
      toDate: AccountingModels.parseDayKey(filteredDay.day.businessDate),
    );
    await AdminPrintPreviewScreen.open(
      context,
      title: 'Print day report',
      fileName: 'saamy_accounting_${filteredDay.day.businessDate}_v${filteredDay.day.closeVersion}.pdf',
      onLayout: (_) => AccountingHistoryReportPdf.build(days: [filteredDay], filters: filters),
    );
  }

  Future<bool> _softDeleteOne(AccountingDayHistory day) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete day record?'),
        content: Text(
          'Soft-delete closed day ${day.businessDate} (v${day.closeVersion})? '
          'It will move to deleted and can be cleared permanently later.',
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
    if (ok != true || !mounted) return false;
    setState(() => _optimisticallyHiddenIds.add(day.id));
    try {
      await _repo.softDeleteHistoryDay(day.id);
      if (!mounted) return false;
      _showSnack('Day record deleted');
      return true;
    } catch (e) {
      if (!mounted) return false;
      setState(() => _optimisticallyHiddenIds.remove(day.id));
      _showSnack(firestoreUserMessage(e, action: 'Delete'));
      return false;
    }
  }

  Future<bool> _restoreOne(AccountingDayHistory day) async {
    setState(() => _optimisticallyHiddenIds.add(day.id));
    try {
      await _repo.restoreHistoryDay(day.id);
      if (!mounted) return false;
      _showSnack('Day record restored');
      return true;
    } catch (e) {
      if (!mounted) return false;
      setState(() => _optimisticallyHiddenIds.remove(day.id));
      _showSnack(firestoreUserMessage(e, action: 'Restore'));
      return false;
    }
  }

  Future<bool> _deleteForeverOne(AccountingDayHistory day) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete forever?'),
        content: Text(
          'Permanently delete ${day.businessDate} (v${day.closeVersion})? '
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
    if (ok != true || !mounted) return false;
    // Hide immediately — do not block UI or resubscribe the history stream.
    setState(() => _optimisticallyHiddenIds.add(day.id));
    try {
      await _repo.permanentlyDeleteHistoryDay(day.id);
      if (!mounted) return false;
      _showSnack('Day record permanently deleted');
      return true;
    } catch (e) {
      if (!mounted) return false;
      setState(() => _optimisticallyHiddenIds.remove(day.id));
      _showSnack(firestoreUserMessage(e, action: 'Delete forever'));
      return false;
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _clearHistory() async {
    if (_showDeleted) {
      await _clearTrash();
      return;
    }
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear accounting history'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Soft-deletes every live closed-day record (not permanent). '
              'Type DELETE to confirm.',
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

    final ids = List<String>.from(_lastHistoryIds);
    if (ids.isEmpty) {
      _showSnack('Nothing to clear');
      return;
    }
    // Hide immediately; Firestore runs in background — no page spinner / back lock.
    setState(() => _optimisticallyHiddenIds.addAll(ids));
    _showSnack('Moved ${ids.length} record(s) to deleted');
    unawaited(() async {
      try {
        final n = await _repo.softDeleteAllHistory(ids: ids);
        if (!mounted) return;
        if (n == 0) _showSnack('Nothing to clear');
      } catch (e) {
        if (!mounted) return;
        setState(() {
          for (final id in ids) {
            _optimisticallyHiddenIds.remove(id);
          }
        });
        _showSnack(firestoreUserMessage(e, action: 'Clear history'));
      }
    }());
  }

  Future<void> _clearTrash() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Permanently clear deleted?'),
        content: const Text(
          'Permanently removes soft-deleted closed-day records. Cannot be undone.',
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
    final ids = List<String>.from(_lastHistoryIds);
    if (ids.isEmpty) {
      _showSnack('Trash already empty');
      return;
    }
    setState(() => _optimisticallyHiddenIds.addAll(ids));
    _showSnack('Removed ${ids.length} deleted record(s)');
    unawaited(() async {
      try {
        final n = await _repo.permanentlyClearDeletedHistory(ids: ids);
        if (!mounted) return;
        if (n == 0) _showSnack('Trash already empty');
      } catch (e) {
        if (!mounted) return;
        setState(() {
          for (final id in ids) {
            _optimisticallyHiddenIds.remove(id);
          }
        });
        _showSnack(firestoreUserMessage(e, action: 'Clear trash'));
      }
    }());
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final dateFmt = DateFormat('dd MMM yyyy');
    final closedFmt = DateFormat('dd MMM yyyy, hh:mm a');
    final dayPickFmt = DateFormat('dd MMM yyyy');

    return AdminPageScaffold(
      title: 'Accounting history',
      actions: [
        IconButton(
          tooltip: _filtersVisible ? 'Hide filters' : 'Show filters',
          onPressed: () => setState(() => _filtersVisible = !_filtersVisible),
          icon: Badge(
            isLabelVisible: _filters.hasActiveFilters,
            child: Icon(_filtersVisible ? Icons.filter_alt : Icons.filter_alt_outlined),
          ),
        ),
        IconButton(
          tooltip: _showDeleted ? 'Clear trash' : 'Clear all history',
          onPressed: _clearHistory,
          icon: Icon(
            _showDeleted ? Icons.delete_forever_outlined : Icons.delete_sweep_outlined,
            color: Colors.red.shade700,
          ),
        ),
      ],
      body: Column(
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
                    onSelected: (v) => setState(() {
                      _showDeleted = v;
                      // Stream getter recreates when includeDeleted changes.
                    }),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<AccountingDayHistory>>(
              stream: _cachedHistoryStream,
              builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text(firestoreUserMessage(snap.error!)));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          // Cache ids for clear-all / clear-trash (id-only updates, no re-fetch).
          _lastHistoryIds =
              snap.data!.map((d) => d.id).toList(growable: false);
          final all = snap.data!
              .where((d) => !_optimisticallyHiddenIds.contains(d.id))
              .toList(growable: false);
          final filtered = AccountingHistoryFilter.apply(all, _filters);
          final totals = AccountingHistoryFilter.totals(filtered);

          if (all.isEmpty) {
            return Center(
              child: Text(
                _showDeleted
                    ? 'No deleted closed days'
                    : 'No closed days yet.\nUse Close day on the Accounting screen.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.black54),
              ),
            );
          }

          return Column(
            children: [
              if (_filtersVisible)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: adminPanelDecoration(),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _pickDate(isFrom: true),
                                icon: const Icon(Icons.date_range, size: 18),
                                label: Text(
                                  _fromDate == null ? 'From date' : dayPickFmt.format(_fromDate!),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _pickDate(isFrom: false),
                                icon: const Icon(Icons.date_range, size: 18),
                                label: Text(
                                  _toDate == null ? 'To date' : dayPickFmt.format(_toDate!),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _customerCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Customer name contains',
                            prefixIcon: Icon(Icons.person_search_outlined),
                            isDense: true,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _saleMinCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Sale amount min ₹', isDense: true),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _saleMaxCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Sale amount max ₹', isDense: true),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _expMinCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Expense amount min ₹', isDense: true),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _expMaxCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Expense amount max ₹', isDense: true),
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text('Tally: ', style: TextStyle(fontSize: 13)),
                            ChoiceChip(
                              label: const Text('All'),
                              selected: _tallyFilter == TallyFilter.all,
                              onSelected: (_) => setState(() => _tallyFilter = TallyFilter.all),
                              visualDensity: VisualDensity.compact,
                            ),
                            ChoiceChip(
                              label: const Text('Tally OK'),
                              selected: _tallyFilter == TallyFilter.tallyOk,
                              onSelected: (_) => setState(() => _tallyFilter = TallyFilter.tallyOk),
                              visualDensity: VisualDensity.compact,
                            ),
                            ChoiceChip(
                              label: const Text('Mismatch'),
                              selected: _tallyFilter == TallyFilter.notTally,
                              onSelected: (_) => setState(() => _tallyFilter = TallyFilter.notTally),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(onPressed: _clearFilters, child: const Text('Clear filters')),
                        ),
                      ],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 380;
                    return Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${filtered.length} of ${all.length} days',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: Colors.black54),
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: filtered.isEmpty ? null : () => _printReport(filtered),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.deepGold,
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.print_outlined, size: 18),
                          label: Text(compact ? 'Print' : 'Print all report'),
                        ),
                      ],
                    );
                  },
                ),
              ),
              if (filtered.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.softGoldBg.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      'Filtered totals — Sales ${currency.format(totals.sales)} · '
                      'Expenses ${currency.format(totals.expenses)}',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text('No days match these filters.', style: TextStyle(color: Colors.black54)),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: filtered.length,
                        separatorBuilder: (_, i) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final f = filtered[index];
                          final h = f.day;
                          final dayLabel = dateFmt.format(AccountingModels.parseDayKey(h.businessDate));
                          final versionLabel = 'v${h.closeVersion}';
                          final matched = h.variance.abs() < 0.01;
                          final lineFilterActive =
                              f.sales.length != h.sales.length || f.expenses.length != h.expenses.length;

                          return Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => _AccountingHistoryDetailScreen(
                                      filtered: f,
                                      onPrint: () => _printSingleReport(f),
                                      onSoftDelete: h.isDeleted
                                          ? null
                                          : () async {
                                              final deleted = await _softDeleteOne(h);
                                              return deleted;
                                            },
                                      onRestore: !h.isDeleted
                                          ? null
                                          : () => _restoreOne(h),
                                      onDeleteForever: !h.isDeleted
                                          ? null
                                          : () => _deleteForeverOne(h),
                                    ),
                                  ),
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  dayLabel,
                                                  style: GoogleFonts.cinzel(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 16,
                                                    color: AppColors.deepGold,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: AppColors.softGoldBg,
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
                                                ),
                                                child: Text(
                                                  versionLabel,
                                                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (!h.isDeleted)
                                          IconButton(
                                            tooltip: 'Delete',
                                            visualDensity: VisualDensity.compact,
                                            onPressed: () => _softDeleteOne(h),
                                            icon: const Icon(Icons.delete_outline, size: 20),
                                          )
                                        else ...[
                                          IconButton(
                                            tooltip: 'Restore',
                                            visualDensity: VisualDensity.compact,
                                            onPressed: () => _restoreOne(h),
                                            icon: const Icon(Icons.restore, size: 20),
                                          ),
                                          IconButton(
                                            tooltip: 'Delete forever',
                                            visualDensity: VisualDensity.compact,
                                            onPressed: () => _deleteForeverOne(h),
                                            icon: Icon(Icons.delete_forever, size: 20, color: Colors.red.shade700),
                                          ),
                                        ],
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: matched ? Colors.green.shade50 : Colors.orange.shade50,
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(
                                              color: matched ? Colors.green.shade200 : Colors.orange.shade200,
                                            ),
                                          ),
                                          child: Text(
                                            matched
                                                ? 'Tally OK'
                                                : h.variance > 0
                                                    ? 'Excess'
                                                    : 'Short',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              color: matched ? Colors.green.shade800 : Colors.orange.shade900,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (lineFilterActive)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          'Showing ${f.sales.length} sales · ${f.expenses.length} expenses',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.blue.shade700,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Opening ${currency.format(h.openingBalance)} · '
                                      'Sales +${currency.format(h.totalSales)} · '
                                      'Exp −${currency.format(h.totalExpenses)}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Expected ${currency.format(h.expectedClosing)} · '
                                      'Actual ${currency.format(h.actualCounterBalance)}',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                    Text(
                                      'Closed ${closedFmt.format(h.closedAt)} · $versionLabel'
                                      '${h.isDeleted ? ' · Deleted' : ''}',
                                      style: const TextStyle(fontSize: 11, color: Colors.black54),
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
          ),
        ],
      ),
    );
  }
}

class _AccountingHistoryDetailScreen extends StatelessWidget {
  const _AccountingHistoryDetailScreen({
    required this.filtered,
    required this.onPrint,
    this.onSoftDelete,
    this.onRestore,
    this.onDeleteForever,
  });

  final FilteredAccountingDay filtered;
  final VoidCallback onPrint;
  final Future<bool> Function()? onSoftDelete;
  final Future<bool> Function()? onRestore;
  final Future<bool> Function()? onDeleteForever;

  @override
  Widget build(BuildContext context) {
    final history = filtered.day;
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final dateFmt = DateFormat('dd MMM yyyy');
    final closedFmt = DateFormat('dd MMM yyyy, hh:mm a');
    final dayLabel = dateFmt.format(AccountingModels.parseDayKey(history.businessDate));
    final matched = history.variance.abs() < 0.01;

    return AdminPageScaffold(
      title: '$dayLabel · v${history.closeVersion}',
      actions: [
        if (onRestore != null)
          IconButton(
            onPressed: () async {
              final ok = await onRestore!();
              if (ok && context.mounted) Navigator.of(context).pop();
            },
            tooltip: 'Restore',
            icon: const Icon(Icons.restore),
          ),
        if (onDeleteForever != null)
          IconButton(
            onPressed: () async {
              final ok = await onDeleteForever!();
              if (ok && context.mounted) Navigator.of(context).pop();
            },
            tooltip: 'Delete forever',
            icon: const Icon(Icons.delete_forever),
          ),
        if (onSoftDelete != null)
          IconButton(
            onPressed: () async {
              final deleted = await onSoftDelete!();
              if (deleted && context.mounted) Navigator.of(context).pop();
            },
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
          ),
        IconButton(onPressed: onPrint, tooltip: 'Print report', icon: const Icon(Icons.print_outlined)),
      ],
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: adminPanelDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        dayLabel,
                        style: GoogleFonts.cinzel(fontWeight: FontWeight.w700, fontSize: 18, color: AppColors.deepGold),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.softGoldBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
                      ),
                      child: Text(
                        'v${history.closeVersion}',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: matched ? Colors.green.shade50 : Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: matched ? Colors.green.shade200 : Colors.orange.shade200),
                      ),
                      child: Text(
                        matched
                            ? 'Tally OK'
                            : history.variance > 0
                                ? 'Excess'
                                : 'Short',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: matched ? Colors.green.shade800 : Colors.orange.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Closed ${closedFmt.format(history.closedAt)}'
                  '${history.isDeleted ? ' · Deleted' : ''}',
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 12),
                _DetailRow('Opening', currency.format(history.openingBalance)),
                _DetailRow('Total sales', currency.format(history.totalSales)),
                _DetailRow('Total expenses', currency.format(history.totalExpenses)),
                const SizedBox(height: 4),
                _DetailRow('Expected closing', currency.format(history.expectedClosing), bold: true),
                _DetailRow('Actual counter', currency.format(history.actualCounterBalance), bold: true),
                _DetailRow(
                  'Variance',
                  currency.format(history.variance),
                  color: matched ? Colors.green.shade800 : Colors.orange.shade900,
                  bold: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _DetailSectionCard(
            title: 'Sales',
            count: filtered.sales.length,
            emptyText: 'No sales in this report',
            subtotal: filtered.sales.isEmpty ? null : currency.format(filtered.filteredSalesTotal),
            children: filtered.sales
                .map(
                  (s) => _DetailLineItem(
                    title: s.customerName,
                    subtitle: '${s.productName} · ${s.weightGrams}g',
                    amount: currency.format(s.amount),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 12),
          _DetailSectionCard(
            title: 'Expenses',
            count: filtered.expenses.length,
            emptyText: 'No expenses in this report',
            subtotal: filtered.expenses.isEmpty ? null : currency.format(filtered.filteredExpensesTotal),
            children: filtered.expenses
                .map((e) => _DetailLineItem(title: e.description, amount: currency.format(e.amount)))
                .toList(),
          ),
        ],
      ),
    );
  }
}

class _DetailSectionCard extends StatelessWidget {
  const _DetailSectionCard({
    required this.title,
    required this.count,
    required this.emptyText,
    required this.children,
    this.subtotal,
  });

  final String title;
  final int count;
  final String emptyText;
  final List<Widget> children;
  final String? subtotal;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: adminPanelDecoration(radius: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: GoogleFonts.cinzel(fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.deepGold),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.softGoldBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                ),
                child: Text('$count', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (children.isEmpty)
            Text(emptyText, style: const TextStyle(color: Colors.black54))
          else ...[
            ...children,
            if (subtotal != null) ...[
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Subtotal', style: TextStyle(fontWeight: FontWeight.w800)),
                  Text(subtotal!, style: const TextStyle(fontWeight: FontWeight.w800)),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _DetailLineItem extends StatelessWidget {
  const _DetailLineItem({required this.title, required this.amount, this.subtitle});

  final String title;
  final String? subtitle;
  final String amount;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: const TextStyle(fontSize: 11, color: Colors.black54)),
                ],
              ],
            ),
          ),
          Text(amount, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value, {this.bold = false, this.color});

  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: Colors.black87)),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              fontSize: 13,
              color: color ?? AppColors.charcoal,
            ),
          ),
        ],
      ),
    );
  }
}

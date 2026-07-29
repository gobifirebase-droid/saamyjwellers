import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/core/widgets/keyboard_aware_dialog_shell.dart';
import 'package:sj_app/data/models/accounting_models.dart';
import 'package:sj_app/data/repositories/accounting_repository.dart';
import 'package:sj_app/features/admin/accounting/admin_accounting_history_screen.dart';
import 'package:sj_app/state/auth_controller.dart';

class AdminAccountingScreen extends StatefulWidget {
  const AdminAccountingScreen({super.key});

  @override
  State<AdminAccountingScreen> createState() => _AdminAccountingScreenState();
}

class _AdminAccountingScreenState extends State<AdminAccountingScreen> with SingleTickerProviderStateMixin {
  late final AccountingRepository _repo;
  final _openingCtrl = TextEditingController();
  final _openingFocus = FocusNode();
  final _openingFieldKey = GlobalKey();
  final _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  final _dateFmt = DateFormat('dd MMM yyyy');
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _repo = context.read<AccountingRepository>();
    _tabController = TabController(length: 2, vsync: this);
    _openingFocus.addListener(_onOpeningFocus);
    _repo.ensureTodaySession();
  }

  void _onOpeningFocus() {
    if (!_openingFocus.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _openingFieldKey.currentContext;
      if (ctx == null || !mounted) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.15,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _openingFocus.removeListener(_onOpeningFocus);
    _openingFocus.dispose();
    _tabController.dispose();
    _openingCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveOpening() async {
    final amount = double.tryParse(_openingCtrl.text.trim());
    if (amount == null || amount < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid opening balance')),
      );
      return;
    }
    await _repo.setOpeningBalance(amount);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Opening balance saved')),
    );
  }

  Future<void> _addSale() async {
    final result = await showDialog<_SaleFormResult>(
      context: context,
      builder: (ctx) => const _SaleFormDialog(),
    );
    if (result == null) return;
    await _repo.addSale(
      customerName: result.customer,
      productName: result.product,
      weightGrams: result.weight,
      amount: result.amount,
    );
  }

  Future<void> _editSale(AccountingSale sale) async {
    final result = await showDialog<_SaleFormResult>(
      context: context,
      builder: (ctx) => _SaleFormDialog(sale: sale),
    );
    if (result == null) return;
    await _repo.updateSale(
      id: sale.id,
      customerName: result.customer,
      productName: result.product,
      weightGrams: result.weight,
      amount: result.amount,
    );
  }

  Future<void> _addExpense() async {
    final result = await showDialog<_ExpenseFormResult>(
      context: context,
      builder: (ctx) => const _ExpenseFormDialog(),
    );
    if (result == null) return;
    await _repo.addExpense(description: result.description, amount: result.amount);
  }

  Future<void> _closeDay(AccountingOpenDay day) async {
    if (day.openingBalance <= 0 && day.sales.isEmpty && day.expenses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Set opening balance or add entries before closing')),
      );
      return;
    }

    final actual = await showDialog<double>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _CloseDayDialog(expectedClosing: day.expectedClosing, currency: _currency),
    );
    if (actual == null || !mounted) return;

    // closeDay returns immediately; archive / clear / email run in background.
    _openingCtrl.clear();
    try {
      final result = await _repo.closeDay(
        actualCounterBalance: actual,
        openDay: day,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.emailPending
                ? 'Day closed. Close-day email sending now (check Pending emails if it fails).'
                : result.emailSent
                    ? 'Day closed — report emailed to shop'
                    : 'Day closed — saved to history. Email failed: ${result.emailError ?? 'unknown error'}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Close failed: $e')),
      );
    }
  }

  Future<void> _resetToday() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset today'),
        content: const Text(
          'Clear opening balance, all sales, and all expenses for today? Nothing will be saved to history.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _repo.resetCurrentSession();
    _openingCtrl.clear();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Today’s session reset')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canView = context.watch<AuthController>().canViewAccounting;
    if (!canView) {
      return AdminPageScaffold(
        title: 'Accounting',
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 40, color: AppColors.gold.withValues(alpha: 0.8)),
                const SizedBox(height: 12),
                const Text(
                  'Accounting is only available to Admin.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
                  child: const Text('Go back'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return AdminPageScaffold(
      title: 'Accounting',
      actions: [
        TextButton.icon(
          onPressed: _resetToday,
          icon: Icon(Icons.restart_alt, color: Colors.red.shade700, size: 20),
          label: Text(
            'Reset',
            style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: 'History',
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdminAccountingHistoryScreen()),
            );
          },
          icon: const Icon(Icons.history),
        ),
      ],
      body: StreamBuilder<AccountingOpenDay>(
        stream: _repo.watchOpenDay(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          final day = snap.data ?? AccountingOpenDay.empty();
          final today = AccountingModels.todayKey();
          final dayLabel = _dateFmt.format(AccountingModels.parseDayKey(day.businessDate));
          final isToday = day.businessDate == today;

          return LayoutBuilder(
            builder: (context, constraints) {
              final landscape =
                  MediaQuery.orientationOf(context) == Orientation.landscape;
              final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

              final openingRow = Row(
                key: _openingFieldKey,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _openingCtrl,
                      focusNode: _openingFocus,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        labelText: day.openingBalance > 0
                            ? 'Opening (${_currency.format(day.openingBalance)})'
                            : 'Opening balance',
                        labelStyle: const TextStyle(fontSize: 12),
                        hintText: 'Enter opening ₹',
                        isDense: true,
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(
                            color: AppColors.gold.withValues(alpha: 0.4),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(
                            color: AppColors.gold.withValues(alpha: 0.35),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _saveOpening,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.deepGold,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      minimumSize: const Size(0, 36),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Save',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              );

              final tabs = DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.28),
                  ),
                ),
                child: TabBar(
                  controller: _tabController,
                  labelColor: AppColors.charcoal,
                  unselectedLabelColor: Colors.black45,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: BoxDecoration(
                    color: AppColors.champagne,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.45),
                    ),
                  ),
                  dividerColor: Colors.transparent,
                  labelStyle: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                  tabs: [
                    Tab(
                      height: landscape ? 30 : 36,
                      text: 'Sales (${day.sales.length})',
                    ),
                    Tab(
                      height: landscape ? 30 : 36,
                      text: 'Expenses (${day.expenses.length})',
                    ),
                  ],
                ),
              );

              // When keyboard is open, keep only opening field so the UI fits.
              final topChrome = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!isToday && !keyboardOpen)
                    Container(
                      margin: const EdgeInsets.only(bottom: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange.shade200),
                      ),
                      child: Text(
                        'Session: $dayLabel — close before starting today.',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.orange.shade900,
                        ),
                      ),
                    ),
                  if (!keyboardOpen && !landscape) ...[
                    const _AccountingDateTimeHeader(compact: true),
                    const SizedBox(height: 4),
                  ],
                  if (!keyboardOpen) ...[
                    _SummaryCard(
                      currency: _currency,
                      opening: day.openingBalance,
                      totalSales: day.totalSales,
                      totalExpenses: day.totalExpenses,
                      expectedClosing: day.expectedClosing,
                      compact: true,
                      singleRow: landscape,
                    ),
                    SizedBox(height: landscape ? 2 : 4),
                  ],
                  openingRow,
                ],
              );

              return Padding(
                padding: EdgeInsets.fromLTRB(12, landscape ? 4 : 6, 12, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                      flex: keyboardOpen ? 2 : (landscape ? 3 : 4),
                      child: SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        child: topChrome,
                      ),
                    ),
                    SizedBox(height: landscape ? 2 : 4),
                    tabs,
                    SizedBox(height: landscape ? 2 : 4),
                    Expanded(
                      flex: keyboardOpen ? 5 : (landscape ? 5 : 6),
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _SalesTab(
                            sales: day.sales,
                            currency: _currency,
                            compact: landscape || keyboardOpen,
                            onAdd: _addSale,
                            onEdit: _editSale,
                            onDelete: (id) => _repo.deleteSale(id),
                          ),
                          _ExpensesTab(
                            expenses: day.expenses,
                            currency: _currency,
                            compact: landscape || keyboardOpen,
                            onAdd: _addExpense,
                            onDelete: (id) => _repo.deleteExpense(id),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
      bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final landscape =
                MediaQuery.orientationOf(context) == Orientation.landscape;
            final barHeight = landscape ? 40.0 : 48.0;
            return Padding(
              padding: EdgeInsets.fromLTRB(16, landscape ? 4 : 8, 16, landscape ? 6 : 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _resetToday,
                      style: OutlinedButton.styleFrom(
                        minimumSize: Size.fromHeight(barHeight),
                        foregroundColor: Colors.red.shade700,
                        side: BorderSide(color: Colors.red.shade300),
                        visualDensity: landscape
                            ? VisualDensity.compact
                            : VisualDensity.standard,
                      ),
                      icon: const Icon(Icons.restart_alt, size: 20),
                      label: const Text('Reset'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: () async {
                        final openDay = await _repo.getOpenDay();
                        if (!mounted) return;
                        await _closeDay(openDay);
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.charcoal,
                        minimumSize: Size.fromHeight(barHeight),
                        visualDensity: landscape
                            ? VisualDensity.compact
                            : VisualDensity.standard,
                      ),
                      icon: const Icon(Icons.lock_outline),
                      label: Text(
                        'Close day',
                        style: GoogleFonts.cinzel(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AccountingDateTimeHeader extends StatefulWidget {
  const _AccountingDateTimeHeader({this.compact = false});

  final bool compact;

  @override
  State<_AccountingDateTimeHeader> createState() => _AccountingDateTimeHeaderState();
}

class _AccountingDateTimeHeaderState extends State<_AccountingDateTimeHeader> {
  Timer? _timer;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('EEEE, dd MMMM yyyy').format(_now);
    final timeStr = DateFormat('hh:mm:ss a').format(_now);
    final compact = widget.compact;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: compact ? 6 : 10,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
        boxShadow: [
          BoxShadow(
            color: AppColors.gold.withValues(alpha: 0.12),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  dateStr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.cinzel(
                    fontSize: compact ? 13 : 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.deepGold,
                    height: 1.2,
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Today’s accounts',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.black.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              timeStr,
              style: GoogleFonts.playfairDisplay(
                fontSize: compact ? 18 : 22,
                fontWeight: FontWeight.w600,
                color: AppColors.charcoal,
                letterSpacing: 0.5,
                height: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SalesTab extends StatelessWidget {
  const _SalesTab({
    required this.sales,
    required this.currency,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    this.compact = false,
  });

  final List<AccountingSale> sales;
  final NumberFormat currency;
  final VoidCallback onAdd;
  final void Function(AccountingSale sale) onEdit;
  final void Function(String id) onDelete;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.tonalIcon(
            onPressed: onAdd,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add sale'),
            style: FilledButton.styleFrom(
              foregroundColor: AppColors.deepGold,
              backgroundColor: AppColors.champagne,
              visualDensity: VisualDensity.compact,
              minimumSize: Size(0, compact ? 32 : 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
        SizedBox(height: compact ? 2 : 4),
        Expanded(
          child: sales.isEmpty
              ? const _EmptyHint(text: 'No sales recorded today')
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 8),
                  itemCount: sales.length,
                  itemBuilder: (context, i) {
                    final s = sales[i];
                    return _SaleTile(
                      sale: s,
                      currency: currency,
                      onEdit: () => onEdit(s),
                      onDelete: () => onDelete(s.id),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _ExpensesTab extends StatelessWidget {
  const _ExpensesTab({
    required this.expenses,
    required this.currency,
    required this.onAdd,
    required this.onDelete,
    this.compact = false,
  });

  final List<AccountingExpense> expenses;
  final NumberFormat currency;
  final VoidCallback onAdd;
  final void Function(String id) onDelete;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.tonalIcon(
            onPressed: onAdd,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add expense'),
            style: FilledButton.styleFrom(
              foregroundColor: Colors.red.shade800,
              backgroundColor: Colors.red.shade50,
              visualDensity: VisualDensity.compact,
              minimumSize: Size(0, compact ? 32 : 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
        SizedBox(height: compact ? 2 : 4),
        Expanded(
          child: expenses.isEmpty
              ? const _EmptyHint(text: 'No expenses recorded today')
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 8),
                  itemCount: expenses.length,
                  itemBuilder: (context, i) {
                    final e = expenses[i];
                    return _ExpenseTile(expense: e, currency: currency, onDelete: () => onDelete(e.id));
                  },
                ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.currency,
    required this.opening,
    required this.totalSales,
    required this.totalExpenses,
    required this.expectedClosing,
    this.compact = false,
    this.singleRow = false,
  });

  final NumberFormat currency;
  final double opening;
  final double totalSales;
  final double totalExpenses;
  final double expectedClosing;
  final bool compact;
  final bool singleRow;

  @override
  Widget build(BuildContext context) {
    final tiles = [
      _MetricTile(
        label: 'Opening',
        value: currency.format(opening),
        compact: compact,
      ),
      _MetricTile(
        label: 'Sales',
        value: '+ ${currency.format(totalSales)}',
        valueColor: const Color(0xFF1B7A3D),
        compact: compact,
      ),
      _MetricTile(
        label: 'Expenses',
        value: '− ${currency.format(totalExpenses)}',
        valueColor: Colors.red.shade700,
        compact: compact,
      ),
      _MetricTile(
        label: 'Expected',
        value: currency.format(expectedClosing),
        emphasize: true,
        compact: compact,
      ),
    ];

    return Container(
      padding: EdgeInsets.all(compact ? (singleRow ? 6 : 8) : 12),
      decoration: BoxDecoration(
        color: AppColors.ivory,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.32)),
      ),
      child: singleRow
          ? Row(
              children: [
                for (var i = 0; i < tiles.length; i++) ...[
                  if (i > 0) SizedBox(width: compact ? 4 : 8),
                  Expanded(child: tiles[i]),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: tiles[0]),
                    SizedBox(width: compact ? 6 : 8),
                    Expanded(child: tiles[1]),
                  ],
                ),
                SizedBox(height: compact ? 6 : 8),
                Row(
                  children: [
                    Expanded(child: tiles[2]),
                    SizedBox(width: compact ? 6 : 8),
                    Expanded(child: tiles[3]),
                  ],
                ),
                if (!compact) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Opening + Sales − Expenses',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.black.withValues(alpha: 0.45),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    this.valueColor,
    this.emphasize = false,
    this.compact = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool emphasize;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: emphasize ? AppColors.champagne : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: emphasize
              ? AppColors.gold.withValues(alpha: 0.55)
              : AppColors.gold.withValues(alpha: 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 8 : 10,
              letterSpacing: 0.4,
              fontWeight: FontWeight.w700,
              color: Colors.black.withValues(alpha: 0.45),
            ),
          ),
          SizedBox(height: compact ? 2 : 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: compact ? 12 : 15,
                fontWeight: emphasize ? FontWeight.w900 : FontWeight.w800,
                color: valueColor ?? AppColors.charcoal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.inbox_outlined, size: 36, color: AppColors.gold.withValues(alpha: 0.7)),
                    const SizedBox(height: 10),
                    Text(
                      text,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.black54, fontSize: 13, height: 1.35),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SaleTile extends StatelessWidget {
  const _SaleTile({required this.sale, required this.currency, required this.onEdit, required this.onDelete});

  final AccountingSale sale;
  final NumberFormat currency;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.22)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        leading: CircleAvatar(
          backgroundColor: AppColors.champagne,
          child: const Icon(Icons.shopping_bag_outlined, color: AppColors.deepGold, size: 20),
        ),
        title: Text(sale.customerName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        subtitle: Text(
          '${sale.productName} · ${sale.weightGrams.toStringAsFixed(2)} g',
          style: const TextStyle(fontSize: 12, color: Colors.black54),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              currency.format(sale.amount),
              style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.deepGold, fontSize: 13),
            ),
            IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined, size: 20), onPressed: onEdit),
            IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline, size: 20), onPressed: onDelete),
          ],
        ),
      ),
    );
  }
}

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({required this.expense, required this.currency, required this.onDelete});

  final AccountingExpense expense;
  final NumberFormat currency;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.22)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        leading: CircleAvatar(
          backgroundColor: Colors.red.shade50,
          child: Icon(Icons.payments_outlined, color: Colors.red.shade700, size: 20),
        ),
        title: Text(expense.description, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              currency.format(expense.amount),
              style: TextStyle(fontWeight: FontWeight.w800, color: Colors.red.shade700, fontSize: 13),
            ),
            IconButton(icon: const Icon(Icons.delete_outline, size: 20), onPressed: onDelete),
          ],
        ),
      ),
    );
  }
}

class _SaleFormResult {
  const _SaleFormResult({required this.customer, required this.product, required this.weight, required this.amount});

  final String customer;
  final String product;
  final double weight;
  final double amount;
}

class _SaleFormDialog extends StatefulWidget {
  const _SaleFormDialog({this.sale});

  final AccountingSale? sale;

  @override
  State<_SaleFormDialog> createState() => _SaleFormDialogState();
}

class _SaleFormDialogState extends State<_SaleFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _customerCtrl;
  late final TextEditingController _productCtrl;
  late final TextEditingController _weightCtrl;
  late final TextEditingController _amountCtrl;

  bool get _isEdit => widget.sale != null;

  @override
  void initState() {
    super.initState();
    final s = widget.sale;
    _customerCtrl = TextEditingController(text: s?.customerName ?? '');
    _productCtrl = TextEditingController(text: s?.productName ?? '');
    _weightCtrl = TextEditingController(text: s != null ? s.weightGrams.toString() : '');
    _amountCtrl = TextEditingController(text: s != null ? s.amount.toString() : '');
  }

  @override
  void dispose() {
    _customerCtrl.dispose();
    _productCtrl.dispose();
    _weightCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardAwareDialogShell(
      child: Dialog(
        insetPadding: EdgeInsets.zero,
        backgroundColor: AppColors.cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _isEdit ? 'Edit sale' : 'Add sale',
                  style: GoogleFonts.cinzel(fontWeight: FontWeight.w700, fontSize: 18),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _customerCtrl,
                  decoration: const InputDecoration(labelText: 'Customer name *', isDense: true),
                  validator: (v) => (v?.trim().isEmpty ?? true) ? 'Required' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _productCtrl,
                  decoration: const InputDecoration(labelText: 'Product name *', isDense: true),
                  validator: (v) => (v?.trim().isEmpty ?? true) ? 'Required' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _weightCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Weight (g) *', isDense: true),
                  validator: (v) {
                    final n = double.tryParse(v ?? '');
                    if (n == null || n <= 0) return 'Enter weight';
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Amount (₹) *', isDense: true),
                  validator: (v) {
                    final n = double.tryParse(v ?? '');
                    if (n == null || n < 0) return 'Enter amount';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          if (!(_formKey.currentState?.validate() ?? false)) return;
                          Navigator.pop(
                            context,
                            _SaleFormResult(
                              customer: _customerCtrl.text.trim(),
                              product: _productCtrl.text.trim(),
                              weight: double.parse(_weightCtrl.text),
                              amount: double.parse(_amountCtrl.text),
                            ),
                          );
                        },
                        style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
                        child: Text(_isEdit ? 'Save' : 'Add'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpenseFormResult {
  const _ExpenseFormResult({required this.description, required this.amount});

  final String description;
  final double amount;
}

class _ExpenseFormDialog extends StatefulWidget {
  const _ExpenseFormDialog();

  @override
  State<_ExpenseFormDialog> createState() => _ExpenseFormDialogState();
}

class _ExpenseFormDialogState extends State<_ExpenseFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _descCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardAwareDialogShell(
      child: Dialog(
        insetPadding: EdgeInsets.zero,
        backgroundColor: AppColors.cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Add expense',
                  style: GoogleFonts.cinzel(fontWeight: FontWeight.w700, fontSize: 18),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descCtrl,
                  decoration: const InputDecoration(labelText: 'Expense description *', isDense: true),
                  validator: (v) => (v?.trim().isEmpty ?? true) ? 'Required' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Amount spent (₹) *', isDense: true),
                  validator: (v) {
                    final n = double.tryParse(v ?? '');
                    if (n == null || n <= 0) return 'Enter amount';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          if (!(_formKey.currentState?.validate() ?? false)) return;
                          Navigator.pop(
                            context,
                            _ExpenseFormResult(
                              description: _descCtrl.text.trim(),
                              amount: double.parse(_amountCtrl.text),
                            ),
                          );
                        },
                        style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
                        child: const Text('Add'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CloseDayDialog extends StatefulWidget {
  const _CloseDayDialog({required this.expectedClosing, required this.currency});

  final double expectedClosing;
  final NumberFormat currency;

  @override
  State<_CloseDayDialog> createState() => _CloseDayDialogState();
}

class _CloseDayDialogState extends State<_CloseDayDialog> {
  final _actualCtrl = TextEditingController();

  double? get _actual => double.tryParse(_actualCtrl.text.trim());

  double? get _variance {
    final a = _actual;
    if (a == null) return null;
    return a - widget.expectedClosing;
  }

  @override
  void dispose() {
    _actualCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final variance = _variance;
    return KeyboardAwareDialogShell(
      child: Dialog(
        insetPadding: EdgeInsets.zero,
        backgroundColor: AppColors.cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Close day', style: GoogleFonts.cinzel(fontWeight: FontWeight.w700, fontSize: 18)),
              const SizedBox(height: 12),
              Text(
                'Expected closing: ${widget.currency.format(widget.expectedClosing)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text('Opening + Sales − Expenses', style: TextStyle(fontSize: 12, color: Colors.black54)),
              const SizedBox(height: 12),
              TextField(
                controller: _actualCtrl,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Actual balance in counter *',
                  helperText: 'Count cash in drawer / counter now',
                  isDense: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (variance != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: variance.abs() < 0.01 ? Colors.green.shade50 : Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: variance.abs() < 0.01 ? Colors.green.shade200 : Colors.orange.shade200),
                  ),
                  child: Text(
                    variance.abs() < 0.01
                        ? 'Tally matches ✓'
                        : variance > 0
                            ? 'Excess: ${widget.currency.format(variance)}'
                            : 'Short: ${widget.currency.format(variance.abs())}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: variance.abs() < 0.01 ? Colors.green.shade800 : Colors.orange.shade900,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              const Text(
                'Today’s sales & expenses will move to Accounting history and reset.',
                style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.3),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _actual == null ? null : () => Navigator.pop(context, _actual),
                      style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
                      child: const Text('Confirm close'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

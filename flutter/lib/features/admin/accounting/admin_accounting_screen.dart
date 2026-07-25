import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/admin_page_scaffold.dart';
import 'package:sammy_jewellers/data/models/accounting_models.dart';
import 'package:sammy_jewellers/data/repositories/accounting_repository.dart';
import 'package:sammy_jewellers/features/admin/accounting/admin_accounting_history_screen.dart';

class AdminAccountingScreen extends StatefulWidget {
  const AdminAccountingScreen({super.key});

  @override
  State<AdminAccountingScreen> createState() => _AdminAccountingScreenState();
}

class _AdminAccountingScreenState extends State<AdminAccountingScreen> with SingleTickerProviderStateMixin {
  final _repo = AccountingRepository();
  final _openingCtrl = TextEditingController();
  final _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  final _dateFmt = DateFormat('dd MMM yyyy');
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _repo.ensureTodaySession();
  }

  @override
  void dispose() {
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

    try {
      final result = await _repo.closeDay(actualCounterBalance: actual);
      _openingCtrl.clear();
      if (!mounted) return;
      if (result.emailSent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Day closed — report emailed to shop')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Day closed — saved to history. Email failed: ${result.emailError ?? 'unknown error'}',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Close failed: $e')));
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
              final shortHeight = constraints.maxHeight < 420;
              final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
              final compactChrome = shortHeight || landscape;

              final header = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!isToday)
                    Container(
                      margin: EdgeInsets.only(bottom: compactChrome ? 4 : 8),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.orange.shade200),
                      ),
                      child: Text(
                        'Session: $dayLabel — close before starting today.',
                        style: TextStyle(fontSize: 11, color: Colors.orange.shade900),
                      ),
                    ),
                  _AccountingDateTimeHeader(compact: compactChrome),
                  SizedBox(height: compactChrome ? 4 : 8),
                  _SummaryCard(
                    currency: _currency,
                    opening: day.openingBalance,
                    totalSales: day.totalSales,
                    totalExpenses: day.totalExpenses,
                    expectedClosing: day.expectedClosing,
                    compact: true,
                  ),
                  SizedBox(height: compactChrome ? 4 : 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _openingCtrl,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(fontSize: 13),
                          decoration: InputDecoration(
                            labelText: 'Opening ₹',
                            labelStyle: const TextStyle(fontSize: 12),
                            hintText: day.openingBalance > 0
                                ? _currency.format(day.openingBalance)
                                : '0',
                            isDense: true,
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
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
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Save', style: TextStyle(fontSize: 13)),
                      ),
                      if (day.openingBalance > 0) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: Text(
                            'Saved: ${_currency.format(day.openingBalance)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.deepGold,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: compactChrome ? 6 : 10),
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    child: TabBar(
                      controller: _tabController,
                      labelColor: AppColors.deepGold,
                      unselectedLabelColor: Colors.black54,
                      indicatorColor: AppColors.deepGold,
                      indicatorWeight: 3,
                      labelStyle: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                      tabs: [
                        Tab(text: 'Sales (${day.sales.length})'),
                        Tab(text: 'Expenses (${day.expenses.length})'),
                      ],
                    ),
                  ),
                ],
              );

              return Padding(
                padding: EdgeInsets.fromLTRB(12, compactChrome ? 4 : 8, 12, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (compactChrome)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: constraints.maxHeight * 0.48,
                        ),
                        child: SingleChildScrollView(child: header),
                      )
                    else
                      header,
                    SizedBox(height: compactChrome ? 4 : 6),
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _SalesTab(
                            sales: day.sales,
                            currency: _currency,
                            onAdd: _addSale,
                            onEdit: _editSale,
                            onDelete: (id) => _repo.deleteSale(id),
                          ),
                          _ExpensesTab(
                            expenses: day.expenses,
                            currency: _currency,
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
      bottomNavigationBar: SafeArea(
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
  });

  final List<AccountingSale> sales;
  final NumberFormat currency;
  final VoidCallback onAdd;
  final void Function(AccountingSale sale) onEdit;
  final void Function(String id) onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add sale'),
          ),
        ),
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
  });

  final List<AccountingExpense> expenses;
  final NumberFormat currency;
  final VoidCallback onAdd;
  final void Function(String id) onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add expense'),
          ),
        ),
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
  });

  final NumberFormat currency;
  final double opening;
  final double totalSales;
  final double totalExpenses;
  final double expectedClosing;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF7A6210), AppColors.deepGold, AppColors.richGold]),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(color: AppColors.gold.withValues(alpha: 0.22), blurRadius: 8, offset: const Offset(0, 2)),
          ],
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: _SummaryRow(label: 'Opening', value: currency.format(opening), compact: true)),
                Expanded(
                  child: _SummaryRow(label: 'Sales', value: '+ ${currency.format(totalSales)}', compact: true),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: _SummaryRow(label: 'Expenses', value: '− ${currency.format(totalExpenses)}', compact: true),
                ),
                Expanded(
                  child: _SummaryRow(
                    label: 'Expected',
                    value: currency.format(expectedClosing),
                    bold: true,
                    compact: true,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF7A6210), AppColors.deepGold, AppColors.richGold]),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: AppColors.gold.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        children: [
          _SummaryRow(label: 'Opening', value: currency.format(opening)),
          _SummaryRow(label: 'Sales', value: '+ ${currency.format(totalSales)}'),
          _SummaryRow(label: 'Expenses', value: '− ${currency.format(totalExpenses)}'),
          const Divider(color: Colors.white38, height: 20),
          _SummaryRow(label: 'Expected closing', value: currency.format(expectedClosing), bold: true),
          const SizedBox(height: 4),
          Text(
            'Opening + Sales − Expenses',
            style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.75)),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value, this.bold = false, this.compact = false});

  final String label;
  final String value;
  final bool bold;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 2 : 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              fontSize: compact ? 11 : null,
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
                fontSize: compact ? (bold ? 13 : 11) : (bold ? 18 : 14),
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.35)),
      ),
      child: Text(text, style: const TextStyle(color: Colors.black54, fontSize: 13)),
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
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(sale.customerName, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${sale.productName} · ${sale.weightGrams.toStringAsFixed(2)} g'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              currency.format(sale.amount),
              style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.deepGold),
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
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(expense.description, style: const TextStyle(fontWeight: FontWeight.w700)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              currency.format(expense.amount),
              style: TextStyle(fontWeight: FontWeight.w800, color: Colors.red.shade700),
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
    return AlertDialog(
      title: Text(_isEdit ? 'Edit sale' : 'Add sale'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _customerCtrl,
                decoration: const InputDecoration(labelText: 'Customer name *'),
                validator: (v) => (v?.trim().isEmpty ?? true) ? 'Required' : null,
              ),
              TextFormField(
                controller: _productCtrl,
                decoration: const InputDecoration(labelText: 'Product name *'),
                validator: (v) => (v?.trim().isEmpty ?? true) ? 'Required' : null,
              ),
              TextFormField(
                controller: _weightCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Weight (g) *'),
                validator: (v) {
                  final n = double.tryParse(v ?? '');
                  if (n == null || n <= 0) return 'Enter weight';
                  return null;
                },
              ),
              TextFormField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount (₹) *'),
                validator: (v) {
                  final n = double.tryParse(v ?? '');
                  if (n == null || n < 0) return 'Enter amount';
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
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
          child: Text(_isEdit ? 'Save' : 'Add'),
        ),
      ],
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
    return AlertDialog(
      title: const Text('Add expense'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _descCtrl,
              decoration: const InputDecoration(labelText: 'Expense description *'),
              validator: (v) => (v?.trim().isEmpty ?? true) ? 'Required' : null,
            ),
            TextFormField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount spent (₹) *'),
              validator: (v) {
                final n = double.tryParse(v ?? '');
                if (n == null || n <= 0) return 'Enter amount';
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            Navigator.pop(
              context,
              _ExpenseFormResult(description: _descCtrl.text.trim(), amount: double.parse(_amountCtrl.text)),
            );
          },
          child: const Text('Add'),
        ),
      ],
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
    return AlertDialog(
      title: Text('Close day', style: GoogleFonts.cinzel(fontWeight: FontWeight.w700)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Expected closing: ${widget.currency.format(widget.expectedClosing)}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text('Opening + Sales − Expenses', style: TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 16),
          TextField(
            controller: _actualCtrl,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Actual balance in counter *',
              helperText: 'Count cash in drawer / counter now',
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
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _actual == null ? null : () => Navigator.pop(context, _actual),
          style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
          child: const Text('Confirm close'),
        ),
      ],
    );
  }
}

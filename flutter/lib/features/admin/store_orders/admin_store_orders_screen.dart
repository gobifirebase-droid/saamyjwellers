import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/admin_page_scaffold.dart';
import 'package:sammy_jewellers/data/models/product_model.dart';
import 'package:sammy_jewellers/data/models/store_order_model.dart';
import 'package:sammy_jewellers/data/repositories/rate_repository.dart';
import 'package:sammy_jewellers/data/repositories/store_order_repository.dart';
import 'package:sammy_jewellers/features/admin/widgets/admin_show_deleted_bar.dart';

/// Admin screen for offline / in-store orders taken manually at the counter.
///
/// Distinct from [Icons.receipt_long_outlined] "Orders" (online cart
/// checkouts) — this is for walk-in customers ordering an item to be made,
/// where staff enter weight/wastage/making charges by hand.
class AdminStoreOrdersScreen extends StatefulWidget {
  const AdminStoreOrdersScreen({super.key});

  @override
  State<AdminStoreOrdersScreen> createState() => _AdminStoreOrdersScreenState();
}

class _AdminStoreOrdersScreenState extends State<AdminStoreOrdersScreen> {
  final _repo = StoreOrderRepository();
  final _searchCtrl = TextEditingController();
  String _searchQ = '';
  String? _statusFilter;
  bool _searchVisible = false;
  bool _showDeleted = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<StoreOrderModel> _filtered(List<StoreOrderModel> orders) {
    final q = _searchQ.trim().toLowerCase();
    final qDigits = q.replaceAll(RegExp(r'\D'), '');
    return orders.where((o) {
      if (_statusFilter != null && o.status != _statusFilter) return false;
      if (q.isEmpty) return true;
      final nameMatch = o.customerName.toLowerCase().contains(q);
      final mobileDigits = o.mobileNumber.replaceAll(RegExp(r'\D'), '');
      final mobileMatch = qDigits.isNotEmpty && mobileDigits.contains(qDigits);
      final idMatch = o.id.toLowerCase().contains(q);
      return nameMatch || mobileMatch || idMatch;
    }).toList();
  }

  Future<void> _openAdd() async {
    final result = await Navigator.of(context).push<CreateStoreOrderResult>(
      MaterialPageRoute(builder: (_) => AddStoreOrderScreen(repo: _repo)),
    );
    if (result == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Order saved. Shop email sending in background.')),
    );
  }

  Future<void> _delete(StoreOrderModel order) async {
    final forever = order.isDeleted || _showDeleted;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(forever ? 'Delete forever' : 'Delete order'),
        content: Text(
          forever
              ? 'Permanently delete the order for "${order.customerName}"? This cannot be undone.'
              : 'Move the order for "${order.customerName}" to deleted?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: Text(forever ? 'Delete forever' : 'Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      if (forever) {
        await _repo.permanentlyDeleteOrder(order.id);
      } else {
        await _repo.deleteOrder(order.id);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(forever ? 'Order permanently deleted' : 'Order moved to deleted'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  Future<void> _clearDeleted() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear all deleted'),
        content: const Text(
          'Permanently delete every soft-deleted store order? This cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Clear all'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final n = await _repo.clearDeletedOrders();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Permanently deleted $n order(s)')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  Future<void> _restore(StoreOrderModel order) async {
    try {
      await _repo.restoreOrder(order.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Store order restored')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  Future<void> _changeStatus(StoreOrderModel order, String status) async {
    try {
      await _repo.updateStatus(order.id, status);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  Future<void> _resendEmail(StoreOrderModel order) async {
    try {
      await _repo.resendEmail(order);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Order email resent to shop inbox')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

    return AdminPageScaffold(
      title: 'Store Orders',
      actions: [
        IconButton(
          tooltip: _searchVisible ? 'Hide search' : 'Search orders',
          onPressed: () => setState(() => _searchVisible = !_searchVisible),
          icon: Badge(
            isLabelVisible: _searchQ.trim().isNotEmpty,
            child: Icon(_searchVisible ? Icons.search_off : Icons.search),
          ),
        ),
      ],
      floatingActionButton: _showDeleted
          ? null
          : FloatingActionButton.extended(
        onPressed: _openAdd,
        backgroundColor: AppColors.deepGold,
        icon: const Icon(Icons.add),
        label: const Text('New order'),
      ),
      body: StreamBuilder<List<StoreOrderModel>>(
        stream: _repo.watchAll(includeDeleted: _showDeleted),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Could not load orders.\n${snap.error}', textAlign: TextAlign.center),
              ),
            );
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final allOrders = snap.data!;
          final orders = _filtered(allOrders);

          return Column(
            children: [
              AdminShowDeletedBar(
                showDeleted: _showDeleted,
                onChanged: (v) => setState(() => _showDeleted = v),
                onClearDeleted: _clearDeleted,
                clearEnabled: allOrders.isNotEmpty,
              ),
              if (_searchVisible)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: TextField(
                    controller: _searchCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Search name, mobile or order ID',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _searchQ = v),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _StatusFilterChip(
                        label: 'All',
                        selected: _statusFilter == null,
                        onTap: () => setState(() => _statusFilter = null),
                      ),
                      for (final s in StoreOrderStatus.all)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: _StatusFilterChip(
                            label: StoreOrderStatus.label(s),
                            selected: _statusFilter == s,
                            onTap: () => setState(() => _statusFilter = s),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${orders.length} of ${allOrders.length} order(s)',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ),
              ),
              Expanded(
                child: allOrders.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.storefront_outlined, size: 56, color: AppColors.gold.withValues(alpha: 0.7)),
                            const SizedBox(height: 12),
                            Text(
                              'No store orders yet',
                              style: GoogleFonts.cinzel(fontSize: 18, fontWeight: FontWeight.w600, color: AppColors.deepGold),
                            ),
                            const SizedBox(height: 6),
                            const Text('Tap "New order" to add a walk-in order.', style: TextStyle(color: Colors.black54)),
                          ],
                        ),
                      )
                    : orders.isEmpty
                        ? const Center(child: Text('No orders match these filters.'))
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                            itemCount: orders.length,
                            separatorBuilder: (_, i) => const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final order = orders[index];
                              return _StoreOrderCard(
                                order: order,
                                currency: currency,
                                dateFmt: dateFmt,
                                showDeleted: _showDeleted,
                                onStatus: (s) => _changeStatus(order, s),
                                onDelete: () => _delete(order),
                                onRestore: () => _restore(order),
                                onResendEmail: () => _resendEmail(order),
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

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.gold.withValues(alpha: 0.35),
      backgroundColor: Colors.white,
      side: BorderSide(color: AppColors.gold.withValues(alpha: 0.5)),
    );
  }
}

class _StoreOrderCard extends StatelessWidget {
  const _StoreOrderCard({
    required this.order,
    required this.currency,
    required this.dateFmt,
    required this.showDeleted,
    required this.onStatus,
    required this.onDelete,
    required this.onRestore,
    required this.onResendEmail,
  });

  final StoreOrderModel order;
  final NumberFormat currency;
  final DateFormat dateFmt;
  final bool showDeleted;
  final ValueChanged<String> onStatus;
  final VoidCallback onDelete;
  final VoidCallback onRestore;
  final VoidCallback onResendEmail;

  Color _statusColor() {
    switch (order.status) {
      case StoreOrderStatus.delivered:
        return Colors.green.shade700;
      case StoreOrderStatus.cancelled:
        return Colors.red.shade700;
      case StoreOrderStatus.ready:
        return Colors.blue.shade700;
      case StoreOrderStatus.inProgress:
        return Colors.orange.shade800;
      default:
        return AppColors.deepGold;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, AppColors.champagne.withValues(alpha: 0.8)],
        ),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.customerName,
                  style: GoogleFonts.cinzel(fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.charcoal),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _statusColor().withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _statusColor().withValues(alpha: 0.6)),
                ),
                child: Text(
                  StoreOrderStatus.label(order.status).toUpperCase(),
                  style: GoogleFonts.cinzel(fontSize: 10, fontWeight: FontWeight.w700, color: _statusColor(), letterSpacing: 0.6),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Actions',
                onSelected: (value) {
                  if (value == 'delete') {
                    onDelete();
                  } else if (value == 'restore') {
                    onRestore();
                  } else if (value == 'resend_email') {
                    onResendEmail();
                  } else if (value.startsWith('status:')) {
                    onStatus(value.substring('status:'.length));
                  }
                },
                itemBuilder: (_) => [
                  if (!showDeleted) ...[
                    for (final s in StoreOrderStatus.all)
                      PopupMenuItem(value: 'status:$s', child: Text('Mark ${StoreOrderStatus.label(s)}')),
                    const PopupMenuDivider(),
                    const PopupMenuItem(value: 'resend_email', child: Text('Resend email to shop')),
                  ],
                  if (showDeleted)
                    const PopupMenuItem(value: 'restore', child: Text('Restore')),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      showDeleted ? 'Delete forever' : 'Delete order',
                      style: TextStyle(color: Colors.red.shade700),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Mobile: ${order.mobileNumber}  ·  ID: ${order.id.substring(0, order.id.length > 8 ? 8 : order.id.length)}',
            style: const TextStyle(fontSize: 11, color: Colors.black45),
          ),
          const SizedBox(height: 4),
          Text(dateFmt.format(order.createdAt), style: const TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 8),
          ...order.items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                '• ${item.itemName} — ${item.weightGrams.toStringAsFixed(2)}g '
                '${item.purityLabel.isNotEmpty ? item.purityLabel : item.metal} '
                '(${currency.format(item.lineTotal)})',
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (!order.emailNotified)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(Icons.error_outline, size: 14, color: Colors.orange.shade800),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      order.emailError.isEmpty
                          ? 'Shop email not sent'
                          : 'Shop email not sent: ${order.emailError}',
                      style: TextStyle(fontSize: 11, color: Colors.orange.shade800),
                    ),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Total ${currency.format(order.totalAmount)}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.deepGold),
                ),
              ),
              Text('Adv ${currency.format(order.advanceReceived)}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Balance due: ${currency.format(order.balanceAmount)}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: order.balanceAmount <= 0.5 ? Colors.green.shade700 : Colors.red.shade700,
            ),
          ),
        ],
      ),
    );
  }
}

/// One editable item row inside [AddStoreOrderScreen]'s form.
class _ItemRow {
  _ItemRow({required double defaultRate})
      : nameCtrl = TextEditingController(),
        weightCtrl = TextEditingController(),
        rateCtrl = TextEditingController(text: defaultRate == 0 ? '' : defaultRate.toStringAsFixed(0)),
        wastageCtrl = TextEditingController(text: '0'),
        makingCtrl = TextEditingController(text: '0');

  final TextEditingController nameCtrl;
  final TextEditingController weightCtrl;
  final TextEditingController rateCtrl;
  final TextEditingController wastageCtrl;
  final TextEditingController makingCtrl;
  String metal = 'Gold';
  String purity = '22';

  double get weight => double.tryParse(weightCtrl.text.trim()) ?? 0;
  double get rate => double.tryParse(rateCtrl.text.trim()) ?? 0;
  double get wastage => double.tryParse(wastageCtrl.text.trim()) ?? 0;
  double get making => double.tryParse(makingCtrl.text.trim()) ?? 0;

  double get metalValue => rate * weight;
  double get lineTotal => metalValue + (metalValue * wastage / 100) + making;

  StoreOrderItem toItem() => StoreOrderItem(
        itemName: nameCtrl.text.trim(),
        metal: metal,
        purity: purity,
        weightGrams: weight,
        ratePerGram: rate,
        wastagePercent: wastage,
        makingCharge: making,
      );

  void dispose() {
    nameCtrl.dispose();
    weightCtrl.dispose();
    rateCtrl.dispose();
    wastageCtrl.dispose();
    makingCtrl.dispose();
  }
}

/// Full-screen form to create a new offline/in-store order with multiple
/// items. New item rows auto-fill their rate from the live gold/silver rate
/// (editable afterwards to match whatever was actually quoted).
class AddStoreOrderScreen extends StatefulWidget {
  const AddStoreOrderScreen({super.key, required this.repo});

  final StoreOrderRepository repo;

  @override
  State<AddStoreOrderScreen> createState() => _AddStoreOrderScreenState();
}

class _AddStoreOrderScreenState extends State<AddStoreOrderScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _advanceCtrl = TextEditingController(text: '0');
  final _rateRepo = RateRepository();

  MetalRates? _rates;
  final List<_ItemRow> _items = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadRates();
  }

  Future<void> _loadRates() async {
    try {
      final rates = await _rateRepo.getRates();
      if (!mounted) return;
      setState(() {
        _rates = rates;
        _items.add(_ItemRow(defaultRate: rates.gold22kPerGram));
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _items.add(_ItemRow(defaultRate: 0)));
    }
  }

  double _defaultRateFor(String metal, String purity) {
    final rates = _rates;
    if (rates == null) return 0;
    if (metal.toLowerCase() == 'silver') return rates.silverPerGram;
    return purity == '24' ? rates.gold24kPerGram : rates.gold22kPerGram;
  }

  void _addItem() {
    setState(() => _items.add(_ItemRow(defaultRate: _defaultRateFor('Gold', '22'))));
  }

  void _removeItem(int index) {
    if (_items.length <= 1) return;
    setState(() => _items.removeAt(index).dispose());
  }

  double get _totalAmount => _items.fold(0.0, (sum, i) => sum + i.lineTotal);
  double get _advance => double.tryParse(_advanceCtrl.text.trim()) ?? 0;
  double get _balance {
    final b = _totalAmount - _advance;
    return b < 0 ? 0 : b;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _notesCtrl.dispose();
    _advanceCtrl.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_items.every((i) => i.nameCtrl.text.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one item with a name.')),
      );
      return;
    }
    for (final item in _items) {
      if (item.nameCtrl.text.trim().isEmpty) continue;
      if (item.weight <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Enter weight for "${item.nameCtrl.text.trim()}".')),
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      final items = _items.where((i) => i.nameCtrl.text.trim().isNotEmpty).map((i) => i.toItem()).toList();
      final result = await widget.repo.createOrder(
        customerName: _nameCtrl.text,
        mobileNumber: _mobileCtrl.text,
        items: items,
        advanceReceived: _advance,
        notes: _notesCtrl.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final loadingRates = _items.isEmpty;

    return AdminPageScaffold(
      title: 'New store order',
      body: loadingRates
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: adminPanelDecoration(),
                    child: Column(
                      children: [
                        TextFormField(
                          controller: _nameCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Customer name',
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter customer name' : null,
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _mobileCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Mobile number',
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter mobile number' : null,
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _notesCtrl,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Notes (optional)',
                            prefixIcon: Icon(Icons.notes_outlined),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Text('Items', style: GoogleFonts.cinzel(fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.deepGold)),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: _addItem,
                        icon: const Icon(Icons.add),
                        label: const Text('Add item'),
                      ),
                    ],
                  ),
                  for (var i = 0; i < _items.length; i++)
                    _ItemRowCard(
                      key: ValueKey(_items[i]),
                      row: _items[i],
                      index: i,
                      currency: currency,
                      canRemove: _items.length > 1,
                      onRemove: () => _removeItem(i),
                      onChanged: () => setState(() {}),
                      defaultRateFor: _defaultRateFor,
                    ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: adminPanelDecoration(),
                    child: Column(
                      children: [
                        TextFormField(
                          controller: _advanceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Advance received (₹)',
                            prefixIcon: Icon(Icons.currency_rupee),
                          ),
                          onChanged: (_) => setState(() {}),
                          validator: (v) {
                            final n = double.tryParse(v ?? '');
                            if (n == null || n < 0) return 'Enter a valid amount';
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        _summaryRow('Total weight', '${_items.fold<double>(0, (s, i) => s + i.weight).toStringAsFixed(2)} g'),
                        _summaryRow('Total amount', currency.format(_totalAmount), bold: true),
                        _summaryRow('Advance received', currency.format(_advance)),
                        _summaryRow('Balance to pay', currency.format(_balance), bold: true, color: Colors.red.shade700),
                      ],
                    ),
                  ),
                ],
              ),
            ),
      floatingActionButton: loadingRates
          ? null
          : FloatingActionButton.extended(
              onPressed: _saving ? null : _save,
              backgroundColor: AppColors.deepGold,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Saving…' : 'Save order'),
            ),
    );
  }

  Widget _summaryRow(String label, String value, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13, color: Colors.black54))),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 15 : 13,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color ?? AppColors.charcoal,
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemRowCard extends StatelessWidget {
  const _ItemRowCard({
    super.key,
    required this.row,
    required this.index,
    required this.currency,
    required this.canRemove,
    required this.onRemove,
    required this.onChanged,
    required this.defaultRateFor,
  });

  final _ItemRow row;
  final int index;
  final NumberFormat currency;
  final bool canRemove;
  final VoidCallback onRemove;
  final VoidCallback onChanged;
  final double Function(String metal, String purity) defaultRateFor;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: adminPanelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Item ${index + 1}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.deepGold),
                ),
              ),
              if (canRemove)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: onRemove,
                  icon: Icon(Icons.close, size: 18, color: Colors.red.shade700),
                ),
            ],
          ),
          TextFormField(
            controller: row.nameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Item name', isDense: true),
            onChanged: (_) => onChanged(),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('metal-${row.metal}'),
                  initialValue: row.metal,
                  decoration: const InputDecoration(labelText: 'Metal', isDense: true),
                  items: const [
                    DropdownMenuItem(value: 'Gold', child: Text('Gold')),
                    DropdownMenuItem(value: 'Silver', child: Text('Silver')),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    row.metal = v;
                    row.rateCtrl.text = defaultRateFor(v, row.purity).toStringAsFixed(0);
                    onChanged();
                  },
                ),
              ),
              const SizedBox(width: 8),
              if (row.metal == 'Gold')
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('purity-${row.purity}'),
                    initialValue: row.purity,
                    decoration: const InputDecoration(labelText: 'Purity', isDense: true),
                    items: const [
                      DropdownMenuItem(value: '22', child: Text('22ct (916)')),
                      DropdownMenuItem(value: '24', child: Text('24ct')),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      row.purity = v;
                      row.rateCtrl.text = defaultRateFor(row.metal, v).toStringAsFixed(0);
                      onChanged();
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: row.weightCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Weight (g)', isDense: true),
                  onChanged: (_) => onChanged(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  controller: row.rateCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Rate/gram (₹)', isDense: true),
                  onChanged: (_) => onChanged(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: row.wastageCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Wastage %', isDense: true),
                  onChanged: (_) => onChanged(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  controller: row.makingCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Making charge (₹)', isDense: true),
                  onChanged: (_) => onChanged(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              'Line total: ${currency.format(row.lineTotal)}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.deepGold),
            ),
          ),
        ],
      ),
    );
  }
}

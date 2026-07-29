import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:sj_app/core/firestore/firestore_user_message.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/core/widgets/admin_print_preview_screen.dart';
import 'package:sj_app/data/models/product_model.dart';
import 'package:sj_app/data/models/store_order_model.dart';
import 'package:sj_app/data/repositories/rate_repository.dart';
import 'package:sj_app/data/repositories/store_order_repository.dart';
import 'package:sj_app/data/services/pdf_service.dart';
import 'package:sj_app/features/admin/widgets/admin_show_deleted_bar.dart';

/// Admin screen for offline / in-store orders taken manually at the counter.
///
/// Distinct from [Icons.receipt_long_outlined] "Orders" (online cart
/// checkouts) — this is for walk-in customers ordering an item to be made,
/// where staff enter weight/wastage/making charges by hand.
class AdminStoreOrdersScreen extends StatefulWidget {
  const AdminStoreOrdersScreen({super.key, this.history = false});

  /// When true, shows delivered/cancelled orders with search (history).
  final bool history;

  @override
  State<AdminStoreOrdersScreen> createState() => _AdminStoreOrdersScreenState();
}

class _AdminStoreOrdersScreenState extends State<AdminStoreOrdersScreen> {
  late final StoreOrderRepository _repo;
  final _searchCtrl = TextEditingController();
  String _searchQ = '';
  String? _statusFilter;
  bool _searchVisible = false;
  bool _showDeleted = false;

  Stream<List<StoreOrderModel>>? _ordersStream;
  bool? _streamIncludeDeleted;

  bool get _isHistory => widget.history;

  Stream<List<StoreOrderModel>> get _cachedOrdersStream {
    if (_ordersStream == null || _streamIncludeDeleted != _showDeleted) {
      _streamIncludeDeleted = _showDeleted;
      _ordersStream = _repo.watchAll(includeDeleted: _showDeleted);
    }
    return _ordersStream!;
  }

  List<String> get _statusChoices =>
      _isHistory ? StoreOrderStatus.history : StoreOrderStatus.current;

  @override
  void initState() {
    super.initState();
    _repo = context.read<StoreOrderRepository>();
    if (_isHistory) _searchVisible = true;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<StoreOrderModel> _filtered(List<StoreOrderModel> orders) {
    final q = _searchQ.trim().toLowerCase();
    final qDigits = q.replaceAll(RegExp(r'\D'), '');
    return orders.where((o) {
      if (_isHistory) {
        if (!StoreOrderStatus.isHistory(o.status)) return false;
      } else {
        if (!StoreOrderStatus.isCurrent(o.status)) return false;
      }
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
      const SnackBar(
        content: Text('Order saved. Shop email will send in the background.'),
      ),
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(firestoreUserMessage(e))));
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(firestoreUserMessage(e))));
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(firestoreUserMessage(e))));
    }
  }

  Future<void> _changeStatus(StoreOrderModel order, String status) async {
    if (status == StoreOrderStatus.delivered) {
      await _deliverAndClose(order);
      return;
    }
    try {
      await _repo.updateStatus(order.id, status);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(firestoreUserMessage(e))));
    }
  }

  Future<void> _deliverAndClose(StoreOrderModel order) async {
    final result = await Navigator.of(context).push<_DeliverCloseResult>(
      MaterialPageRoute(
        builder: (_) => _DeliverCloseScreen(order: order),
      ),
    );
    if (result == null || !mounted) return;
    try {
      await _repo.deliverAndClose(
        id: order.id,
        actualPaid: result.actualPaid,
        discount: result.discount,
        paymentMode: result.paymentMode,
      );
      if (!mounted) return;
      final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.discount > 0
                ? 'Delivered · paid ${currency.format(result.actualPaid)} · discount ${currency.format(result.discount)}'
                : 'Order delivered and closed',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(firestoreUserMessage(e))));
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(firestoreUserMessage(e))));
    }
  }

  Future<void> _printOrder(StoreOrderModel order) async {
    await AdminPrintPreviewScreen.open(
      context,
      title: 'Print store order',
      fileName: 'saamy_store_order_${order.id}.pdf',
      onLayout: (_) => StoreOrderReceiptPdf.build(order: order),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

    return AdminPageScaffold(
      title: _isHistory ? 'Store order history' : 'Store Orders',
      actions: [
        if (!_isHistory)
          IconButton(
            tooltip: 'Order history',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const AdminStoreOrdersScreen(history: true),
                ),
              );
            },
            icon: const Icon(Icons.history),
          ),
        IconButton(
          tooltip: _searchVisible ? 'Hide search' : 'Search orders',
          onPressed: () => setState(() => _searchVisible = !_searchVisible),
          icon: Badge(
            isLabelVisible: _searchQ.trim().isNotEmpty,
            child: Icon(_searchVisible ? Icons.search_off : Icons.search),
          ),
        ),
      ],
      floatingActionButton: (_showDeleted || _isHistory)
          ? null
          : FloatingActionButton.extended(
        onPressed: _openAdd,
        backgroundColor: AppColors.deepGold,
        icon: const Icon(Icons.add),
        label: const Text('New order'),
      ),
      body: StreamBuilder<List<StoreOrderModel>>(
        stream: _cachedOrdersStream,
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
          final scoped = allOrders
              .where(
                (o) => _isHistory
                    ? StoreOrderStatus.isHistory(o.status)
                    : StoreOrderStatus.isCurrent(o.status),
              )
              .toList();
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
                    decoration: InputDecoration(
                      labelText: _isHistory
                          ? 'Search history by name, mobile or order ID'
                          : 'Search name, mobile or order ID',
                      prefixIcon: const Icon(Icons.search),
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
                      for (final s in _statusChoices)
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
                    '${orders.length} of ${scoped.length} ${_isHistory ? 'history ' : ''}order(s)',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ),
              ),
              Expanded(
                child: scoped.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _isHistory ? Icons.history : Icons.storefront_outlined,
                              size: 56,
                              color: AppColors.gold.withValues(alpha: 0.7),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _isHistory ? 'No history orders yet' : 'No current store orders',
                              style: GoogleFonts.cinzel(fontSize: 18, fontWeight: FontWeight.w600, color: AppColors.deepGold),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _isHistory
                                  ? 'Delivered and cancelled orders appear here.'
                                  : 'Tap "New order" to add a walk-in order.',
                              style: const TextStyle(color: Colors.black54),
                            ),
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
                                onPrint: () => _printOrder(order),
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
    required this.onPrint,
    required this.onRestore,
    required this.onResendEmail,
  });

  final StoreOrderModel order;
  final NumberFormat currency;
  final DateFormat dateFmt;
  final bool showDeleted;
  final ValueChanged<String> onStatus;
  final VoidCallback onDelete;
  final VoidCallback onPrint;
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
                  } else if (value == 'print') {
                    onPrint();
                  } else if (value == 'resend_email') {
                    onResendEmail();
                  } else if (value.startsWith('status:')) {
                    onStatus(value.substring('status:'.length));
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'print',
                    child: Text('Print order'),
                  ),
                  const PopupMenuDivider(),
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
          if (order.status == StoreOrderStatus.delivered && (order.actualPaid > 0 || order.discount > 0)) ...[
            const SizedBox(height: 2),
            Text(
              'Paid ${currency.format(order.actualPaid)}'
              '${order.discount > 0 ? ' · Discount ${currency.format(order.discount)}' : ''}'
              '${order.paymentMode.isNotEmpty ? ' · ${order.paymentMode}' : ''}',
              style: TextStyle(fontSize: 12, color: Colors.green.shade800, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 2),
          Text(
            order.status == StoreOrderStatus.delivered
                ? 'Closed · balance ${currency.format(order.balanceAmount)}'
                : 'Balance due: ${currency.format(order.balanceAmount)}',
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
  late final RateRepository _rateRepo;

  MetalRates? _rates;
  final List<_ItemRow> _items = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _rateRepo = context.read<RateRepository>();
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(firestoreUserMessage(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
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

class _DeliverCloseResult {
  const _DeliverCloseResult({
    required this.actualPaid,
    required this.discount,
    required this.paymentMode,
  });

  final double actualPaid;
  final double discount;
  final String paymentMode;
}

/// Full-page deliver & close — compact layout so fields fit without scrolling.
class _DeliverCloseScreen extends StatefulWidget {
  const _DeliverCloseScreen({required this.order});

  final StoreOrderModel order;

  @override
  State<_DeliverCloseScreen> createState() => _DeliverCloseScreenState();
}

class _DeliverCloseScreenState extends State<_DeliverCloseScreen> {
  static const _paymentModes = ['Cash', 'UPI', 'Card', 'Bank'];

  late final TextEditingController _paidCtrl;
  String _paymentMode = 'Cash';
  String? _error;

  StoreOrderModel get order => widget.order;
  double get _balanceDue => order.balanceBeforeClose;

  double get _paid {
    return double.tryParse(_paidCtrl.text.trim()) ?? 0;
  }

  double get _discount => (_balanceDue - _paid).clamp(0.0, double.infinity);

  @override
  void initState() {
    super.initState();
    final due = _balanceDue;
    _paidCtrl = TextEditingController(text: due == 0 ? '0' : due.toStringAsFixed(0));
    _paidCtrl.addListener(() {
      if (_error != null) {
        setState(() => _error = null);
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _paidCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final paid = double.tryParse(_paidCtrl.text.trim());
    if (paid == null || paid < 0) {
      setState(() => _error = 'Enter a valid amount paid');
      return;
    }
    if (paid > _balanceDue + 0.009) {
      setState(() => _error = 'Amount paid cannot exceed balance due');
      return;
    }
    Navigator.of(context).pop(
      _DeliverCloseResult(
        actualPaid: paid,
        discount: (_balanceDue - paid).clamp(0.0, double.infinity),
        paymentMode: _paymentMode,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;

    return AdminPageScaffold(
      title: 'Deliver & close',
      bottomNavigationBar: keyboardOpen
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                          foregroundColor: AppColors.charcoal,
                          side: BorderSide(color: AppColors.gold.withValues(alpha: 0.55)),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.deepGold,
                          minimumSize: const Size.fromHeight(46),
                        ),
                        icon: const Icon(Icons.check_circle_outline),
                        label: Text(
                          'Deliver & close',
                          style: GoogleFonts.cinzel(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, landscape ? 8 : 12, 16, keyboardOpen ? 8 : 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Customer header
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: landscape || keyboardOpen ? 10 : 14,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF7A6210), AppColors.deepGold, AppColors.richGold],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.gold.withValues(alpha: 0.28),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.person_outline, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            order.customerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.cinzel(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            order.mobileNumber,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: landscape || keyboardOpen ? 8 : 12),

              // Amount summary — one row, no scroll
              if (!keyboardOpen)
                Row(
                  children: [
                    Expanded(
                      child: _SummaryPill(
                        label: 'Total',
                        value: currency.format(order.totalAmount),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _SummaryPill(
                        label: 'Advance',
                        value: currency.format(order.advanceReceived),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _SummaryPill(
                        label: 'Balance',
                        value: currency.format(_balanceDue),
                        emphasize: true,
                      ),
                    ),
                  ],
                ),
              if (!keyboardOpen) SizedBox(height: landscape ? 10 : 14),

              // Entry fields
              Expanded(
                child: Container(
                  padding: EdgeInsets.all(landscape ? 12 : 14),
                  decoration: adminPanelDecoration(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Closing details',
                        style: GoogleFonts.cinzel(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: AppColors.deepGold,
                        ),
                      ),
                      SizedBox(height: landscape ? 8 : 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _paidCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              autofocus: true,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                              decoration: const InputDecoration(
                                labelText: 'Amount paid *',
                                prefixText: '₹ ',
                                isDense: true,
                                filled: true,
                                fillColor: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: InputDecorator(
                              decoration: const InputDecoration(
                                labelText: 'Discount',
                                prefixText: '₹ ',
                                isDense: true,
                                filled: true,
                                fillColor: AppColors.softGoldBg,
                              ),
                              child: Text(
                                _discount == 0 ? '0' : _discount.toStringAsFixed(0),
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                  color: _discount > 0 ? Colors.orange.shade800 : AppColors.charcoal,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Discount = balance − amount paid',
                        style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.45)),
                      ),
                      SizedBox(height: landscape ? 10 : 14),
                      Text(
                        'Payment mode',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.black.withValues(alpha: 0.55),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final mode in _paymentModes)
                            ChoiceChip(
                              label: Text(mode),
                              selected: _paymentMode == mode,
                              onSelected: (_) => setState(() => _paymentMode = mode),
                              selectedColor: AppColors.gold.withValues(alpha: 0.4),
                              backgroundColor: Colors.white,
                              side: BorderSide(color: AppColors.gold.withValues(alpha: 0.45)),
                              labelStyle: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                                color: _paymentMode == mode ? AppColors.charcoal : Colors.black54,
                              ),
                            ),
                        ],
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(_error!, style: TextStyle(color: Colors.red.shade700, fontSize: 12)),
                      ],
                      const Spacer(),
                      if (keyboardOpen)
                        FilledButton.icon(
                          onPressed: _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.deepGold,
                            minimumSize: const Size.fromHeight(44),
                          ),
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Deliver & close'),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: emphasize ? AppColors.champagne : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: emphasize
              ? AppColors.gold.withValues(alpha: 0.55)
              : AppColors.gold.withValues(alpha: 0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 9,
              letterSpacing: 0.5,
              fontWeight: FontWeight.w800,
              color: Colors.black.withValues(alpha: 0.45),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: emphasize ? AppColors.deepGold : AppColors.charcoal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}


import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/firestore/firestore_user_message.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/core/widgets/admin_print_preview_screen.dart';
import 'package:sj_app/core/widgets/product_image.dart';
import 'package:sj_app/data/models/cart_item.dart';
import 'package:sj_app/data/repositories/order_repository.dart';
import 'package:sj_app/data/services/pdf_service.dart';
import 'package:sj_app/features/admin/widgets/admin_show_deleted_bar.dart';

class AdminOrdersScreen extends StatefulWidget {
  const AdminOrdersScreen({super.key, this.history = false});

  /// When true, shows delivered/cancelled orders with search (history).
  final bool history;

  @override
  State<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends State<AdminOrdersScreen> {
  late final OrderRepository _repo;
  final _orderIdCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _customerCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _pincodeCtrl = TextEditingController();

  String _orderIdQ = '';
  String _usernameQ = '';
  String _mobileQ = '';
  String _customerQ = '';
  String _cityQ = '';
  String _pincodeQ = '';
  DateTime? _fromDate;
  DateTime? _toDate;
  bool _filtersVisible = false;
  bool _showDeleted = false;
  String? _statusFilter;

  bool get _isHistory => widget.history;

  List<String> get _statusChoices =>
      _isHistory ? OrderStatus.history : OrderStatus.current;

  bool get _hasActiveFilters =>
      _orderIdQ.trim().isNotEmpty ||
      _usernameQ.trim().isNotEmpty ||
      _mobileQ.trim().isNotEmpty ||
      _customerQ.trim().isNotEmpty ||
      _cityQ.trim().isNotEmpty ||
      _pincodeQ.trim().isNotEmpty ||
      _fromDate != null ||
      _toDate != null ||
      _statusFilter != null;

  @override
  void initState() {
    super.initState();
    _repo = context.read<OrderRepository>();
    if (_isHistory) _filtersVisible = true;
  }

  @override
  void dispose() {
    _orderIdCtrl.dispose();
    _usernameCtrl.dispose();
    _mobileCtrl.dispose();
    _customerCtrl.dispose();
    _cityCtrl.dispose();
    _pincodeCtrl.dispose();
    super.dispose();
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  List<OrderModel> _filtered(List<OrderModel> orders) {
    final orderIdQ = _orderIdQ.trim().toLowerCase();
    final usernameQ = _usernameQ.trim().toLowerCase();
    final mobileQ = _mobileQ.trim().toLowerCase();
    final mobileDigitsQ = mobileQ.replaceAll(RegExp(r'\D'), '');
    final customerQ = _customerQ.trim().toLowerCase();
    final cityQ = _cityQ.trim().toLowerCase();
    final pincodeQ = _pincodeQ.trim();
    final from = _fromDate == null ? null : _dateOnly(_fromDate!);
    final to = _toDate == null ? null : _dateOnly(_toDate!);

    return orders.where((o) {
      if (_isHistory) {
        if (!OrderStatus.isHistory(o.status)) return false;
      } else {
        if (!OrderStatus.isCurrent(o.status)) return false;
      }
      if (_statusFilter != null && o.status != _statusFilter) return false;
      if (orderIdQ.isNotEmpty && !o.id.toLowerCase().contains(orderIdQ)) {
        return false;
      }
      if (usernameQ.isNotEmpty && o.username.toLowerCase() != usernameQ) {
        return false;
      }
      if (mobileQ.isNotEmpty) {
        final contact = o.mobileNumber.toLowerCase();
        final digits = contact.replaceAll(RegExp(r'\D'), '');
        final exactText = contact == mobileQ;
        final exactDigits = mobileDigitsQ.isNotEmpty && digits == mobileDigitsQ;
        if (!exactText && !exactDigits) return false;
      }
      if (customerQ.isNotEmpty && !o.customerName.toLowerCase().contains(customerQ)) {
        return false;
      }
      if (cityQ.isNotEmpty && !o.city.toLowerCase().contains(cityQ)) {
        return false;
      }
      if (pincodeQ.isNotEmpty && o.pincode.trim() != pincodeQ) {
        return false;
      }
      if (from != null || to != null) {
        final placed = _dateOnly(o.placedAt);
        if (from != null && placed.isBefore(from)) return false;
        if (to != null && placed.isAfter(to)) return false;
      }
      return true;
    }).toList();
  }

  void _clearFilters() {
    setState(() {
      _orderIdCtrl.clear();
      _usernameCtrl.clear();
      _mobileCtrl.clear();
      _customerCtrl.clear();
      _cityCtrl.clear();
      _pincodeCtrl.clear();
      _orderIdQ = '';
      _usernameQ = '';
      _mobileQ = '';
      _customerQ = '';
      _cityQ = '';
      _pincodeQ = '';
      _fromDate = null;
      _toDate = null;
      _statusFilter = null;
    });
  }

  Future<void> _pickFrom() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _fromDate ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1),
    );
    if (picked == null) return;
    setState(() {
      _fromDate = picked;
      if (_toDate != null && _dateOnly(_toDate!).isBefore(_dateOnly(picked))) {
        _toDate = picked;
      }
    });
  }

  Future<void> _pickTo() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _toDate ?? _fromDate ?? now,
      firstDate: _fromDate ?? DateTime(2020),
      lastDate: DateTime(now.year + 1),
    );
    if (picked == null) return;
    setState(() => _toDate = picked);
  }

  String _fmtDay(DateTime? d) => d == null ? 'Any' : DateFormat('dd MMM yyyy').format(d);

  Future<void> _clearAllOrders() async {
    if (_showDeleted) {
      await _clearDeleted();
      return;
    }
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete all live orders'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Moves every live order to deleted (not permanent). '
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
    ctrl.dispose();
    if (ok != true || !mounted) return;

    try {
      final n = await _repo.clearAllOrders();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Moved $n order(s) to deleted')),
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
          'Permanently delete every soft-deleted online order? This cannot be undone.',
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

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

    return AdminPageScaffold(
      title: _isHistory ? 'Order history' : 'Orders',
      actions: [
        if (!_isHistory)
          IconButton(
            tooltip: 'Order history',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const AdminOrdersScreen(history: true),
                ),
              );
            },
            icon: const Icon(Icons.history),
          ),
        IconButton(
          tooltip: _showDeleted ? 'Clear deleted forever' : 'Move all live orders to deleted',
          onPressed: _clearAllOrders,
          icon: Icon(Icons.delete_sweep_outlined, color: Colors.red.shade700),
        ),
        IconButton(
          tooltip: _filtersVisible ? 'Hide filters' : 'Show filters',
          onPressed: () => setState(() => _filtersVisible = !_filtersVisible),
          icon: Badge(
            isLabelVisible: _hasActiveFilters,
            child: Icon(_filtersVisible ? Icons.filter_alt : Icons.filter_alt_outlined),
          ),
        ),
      ],
      body: StreamBuilder<List<OrderModel>>(
        stream: _repo.watchAllOrders(includeDeleted: _showDeleted),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Could not load orders.\n${snap.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.black54),
                ),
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
                    ? OrderStatus.isHistory(o.status)
                    : OrderStatus.isCurrent(o.status),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      ChoiceChip(
                        label: const Text('All', style: TextStyle(fontSize: 12)),
                        selected: _statusFilter == null,
                        onSelected: (_) => setState(() => _statusFilter = null),
                        selectedColor: AppColors.gold.withValues(alpha: 0.35),
                        backgroundColor: Colors.white,
                        side: BorderSide(color: AppColors.gold.withValues(alpha: 0.5)),
                      ),
                      for (final s in _statusChoices)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: ChoiceChip(
                            label: Text(OrderStatus.label(s), style: const TextStyle(fontSize: 12)),
                            selected: _statusFilter == s,
                            onSelected: (_) => setState(() => _statusFilter = s),
                            selectedColor: AppColors.gold.withValues(alpha: 0.35),
                            backgroundColor: Colors.white,
                            side: BorderSide(color: AppColors.gold.withValues(alpha: 0.5)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (_filtersVisible)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: adminPanelDecoration(),
                    child: Column(
                      children: [
                        TextField(
                          controller: _orderIdCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Order ID',
                            prefixIcon: Icon(Icons.tag),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _orderIdQ = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _usernameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Username (exact)',
                            prefixIcon: Icon(Icons.person_outline),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _usernameQ = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _mobileCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Mobile (exact)',
                            prefixIcon: Icon(Icons.phone_outlined),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _mobileQ = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _customerCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Customer name contains',
                            prefixIcon: Icon(Icons.badge_outlined),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _customerQ = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _cityCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'City contains',
                            prefixIcon: Icon(Icons.location_city_outlined),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _cityQ = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _pincodeCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Pincode (exact)',
                            prefixIcon: Icon(Icons.pin_outlined),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _pincodeQ = v),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _pickFrom,
                                icon: const Icon(Icons.calendar_today, size: 16),
                                label: Text('From: ${_fmtDay(_fromDate)}', overflow: TextOverflow.ellipsis),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _pickTo,
                                icon: const Icon(Icons.event, size: 16),
                                label: Text('To: ${_fmtDay(_toDate)}', overflow: TextOverflow.ellipsis),
                              ),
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
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${orders.length} of ${scoped.length} ${_isHistory ? 'history ' : ''}orders',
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
                              _isHistory ? Icons.history : Icons.receipt_long_outlined,
                              size: 56,
                              color: AppColors.gold.withValues(alpha: 0.7),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _isHistory ? 'No history orders yet' : 'No current orders',
                              style: GoogleFonts.cinzel(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: AppColors.deepGold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _isHistory
                                  ? 'Delivered and cancelled orders appear here.'
                                  : 'New online orders stay here until delivered or cancelled.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.black54),
                            ),
                          ],
                        ),
                      )
                    : orders.isEmpty
                        ? const Center(child: Text('No orders match these filters.'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: orders.length,
                            separatorBuilder: (_, i) => const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final order = orders[index];
                              return Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () => _openDetail(context, order, _repo),
                                  child: Ink(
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
                                                order.customerName.isEmpty ? order.username : order.customerName,
                                                style: GoogleFonts.cinzel(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 15,
                                                  color: AppColors.charcoal,
                                                ),
                                              ),
                                            ),
                                            _StatusChip(status: order.status),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'ID: ${order.id}',
                                          style: const TextStyle(fontSize: 11, color: Colors.black45),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          dateFmt.format(order.placedAt),
                                          style: const TextStyle(fontSize: 12, color: Colors.black54),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          '${order.items.length} item(s) · '
                                          '${order.totalWeightGrams.toStringAsFixed(1)}g · '
                                          '${order.paymentMethodLabel}',
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          order.paymentStatusLabel,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: order.paymentStatus == 'paid'
                                                ? Colors.green.shade700
                                                : Colors.orange.shade800,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            Text(
                                              currency.format(order.paidAmount),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 16,
                                                color: AppColors.deepGold,
                                              ),
                                            ),
                                            if (order.actualAmount > order.paidAmount + 0.5) ...[
                                              const SizedBox(width: 8),
                                              Text(
                                                currency.format(order.actualAmount),
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.black45,
                                                  decoration: TextDecoration.lineThrough,
                                                ),
                                              ),
                                            ],
                                            const Spacer(),
                                            const Icon(Icons.chevron_right, color: AppColors.deepGold),
                                          ],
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

  void _openDetail(BuildContext context, OrderModel order, OrderRepository repo) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _OrderDetailScreen(
          orderId: order.id,
          initial: order,
          repo: repo,
          showingDeletedList: _showDeleted,
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final label = OrderStatus.label(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.deepGold.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.6)),
      ),
      child: Text(
        label.toUpperCase(),
        style: GoogleFonts.cinzel(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: AppColors.deepGold,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _OrderDetailScreen extends StatelessWidget {
  const _OrderDetailScreen({
    required this.orderId,
    required this.initial,
    required this.repo,
    this.showingDeletedList = false,
  });

  final String orderId;
  final OrderModel initial;
  final OrderRepository repo;
  final bool showingDeletedList;

  Future<void> _printOrder(BuildContext context, OrderModel order) async {
    await AdminPrintPreviewScreen.open(
      context,
      title: 'Print order',
      fileName: 'saamy_order_${order.id}.pdf',
      onLayout: (_) => OrderReceiptPdf.build(order: order),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

    return StreamBuilder<List<OrderModel>>(
      stream: repo.watchAllOrders(includeDeleted: showingDeletedList || initial.isDeleted),
      builder: (context, snap) {
        final list = snap.data;
        OrderModel order = initial;
        if (list != null) {
          for (final o in list) {
            if (o.id == orderId) {
              order = o;
              break;
            }
          }
        }

        return Scaffold(
          backgroundColor: AppColors.cream,
          appBar: AppBar(
            title: Text('Order details', style: GoogleFonts.cinzel(fontWeight: FontWeight.w700)),
            flexibleSpace: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF7A6210), AppColors.deepGold, AppColors.richGold],
                ),
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Print order',
                onPressed: () => _printOrder(context, order),
                icon: const Icon(Icons.print_outlined),
              ),
              PopupMenuButton<String>(
                tooltip: 'Update payment',
                icon: const Icon(Icons.payments_outlined),
                onSelected: (value) async {
                  try {
                    await repo.updatePaymentStatus(order.id, value);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          value == 'paid' ? 'Marked as paid at store' : 'Payment set to pending',
                        ),
                      ),
                    );
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'paid', child: Text('Mark paid at store')),
                  PopupMenuItem(value: 'pending', child: Text('Mark payment pending')),
                ],
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (value) async {
                  try {
                    if (value.startsWith('status:')) {
                      final status = value.substring('status:'.length);
                      await repo.updateStatus(order.id, status);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Status set to $status')),
                      );
                    } else if (value == 'resend_email') {
                      await repo.resendOrderEmail(order);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Order email resent to shop inbox')),
                      );
                    } else if (value == 'delete') {
                      final forever = order.isDeleted || showingDeletedList;
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(forever ? 'Delete forever' : 'Delete order'),
                          content: Text(
                            forever
                                ? 'Permanently delete this order? This cannot be undone.'
                                : 'Move this order to deleted?',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.red.shade700,
                              ),
                              child: Text(forever ? 'Delete forever' : 'Delete'),
                            ),
                          ],
                        ),
                      );
                      if (ok != true) return;
                      if (forever) {
                        await repo.permanentlyDeleteOrder(order.id);
                      } else {
                        await repo.deleteOrder(order.id);
                      }
                      if (!context.mounted) return;
                      Navigator.of(context).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            forever
                                ? 'Order permanently deleted'
                                : 'Order moved to deleted',
                          ),
                        ),
                      );
                    } else if (value == 'restore') {
                      await repo.restoreOrder(order.id);
                      if (!context.mounted) return;
                      Navigator.of(context).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Order restored')),
                      );
                    }
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                  }
                },
                itemBuilder: (_) => [
                  if (!(order.isDeleted || showingDeletedList)) ...[
                    const PopupMenuItem(value: 'status:placed', child: Text('Placed')),
                    const PopupMenuItem(value: 'status:confirmed', child: Text('Confirmed')),
                    const PopupMenuItem(value: 'status:shipped', child: Text('Shipped')),
                    const PopupMenuItem(value: 'status:delivered', child: Text('Delivered')),
                    const PopupMenuItem(value: 'status:cancelled', child: Text('Cancelled')),
                    const PopupMenuDivider(),
                    const PopupMenuItem(value: 'resend_email', child: Text('Resend email to shop')),
                  ],
                  if (order.isDeleted || showingDeletedList)
                    const PopupMenuItem(value: 'restore', child: Text('Restore')),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      order.isDeleted || showingDeletedList
                          ? 'Delete forever'
                          : 'Delete',
                      style: TextStyle(color: Colors.red.shade700),
                    ),
                  ),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _InfoCard(
                children: [
                  _row('Order ID', order.id),
                  _row('Placed at', dateFmt.format(order.placedAt)),
                  _row('Status', order.status),
                  _row('Payment', order.paymentMethodLabel),
                  _row('Payment status', order.paymentStatusLabel),
                  _row('Email to shop', order.emailNotified ? 'Sent' : 'Not sent / failed'),
                  _row(
                    'Customer',
                    order.customerName.isEmpty
                        ? order.username
                        : '${order.customerName} (@${order.username})',
                  ),
                  _row('Mobile', order.mobileNumber.isEmpty ? '—' : order.mobileNumber),
                  _row('Delivery address', order.deliveryAddress.isEmpty ? '—' : order.deliveryAddress),
                  _row('City', order.city.isEmpty ? '—' : order.city),
                  _row('Pincode', order.pincode.isEmpty ? '—' : order.pincode),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Products',
                style: GoogleFonts.cinzel(fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.deepGold),
              ),
              const SizedBox(height: 10),
              ...order.items.map((item) => _ItemCard(item: item, currency: currency)),
              const SizedBox(height: 14),
              _InfoCard(
                children: [
                  _row('Total weight', '${order.totalWeightGrams.toStringAsFixed(2)} g'),
                  _row('Actual amount', currency.format(order.actualAmount)),
                  _row(
                    order.paymentStatus == 'paid' ? 'Amount paid' : 'Amount due (store)',
                    currency.format(order.paidAmount),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.charcoal),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Colors.white,
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.currency});

  final OrderItem item;
  final NumberFormat currency;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: Colors.white,
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 56,
              height: 56,
              child: ProductImage(imageUrl: item.imageUrl, emoji: item.imageEmoji, borderRadius: 10),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.productCode.isEmpty ? item.productId : item.productCode,
                  style: GoogleFonts.cinzel(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                if (item.description.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(item.description, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ],
                const SizedBox(height: 4),
                Text(
                  '${item.weightGrams.toStringAsFixed(2)} g × ${item.quantity}'
                  '${item.metal.isNotEmpty ? ' · ${item.metal}' : ''}'
                  '${item.carat.isNotEmpty ? ' ${item.carat}' : ''}'
                  '${item.purity.isNotEmpty ? ' ${item.purity}' : ''}',
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  'Actual ${currency.format(item.lineActualAmount)} · '
                  'Paid ${currency.format(item.linePaidAmount)}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.deepGold),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

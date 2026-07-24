import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/admin_page_scaffold.dart';
import 'package:sammy_jewellers/data/models/cart_item.dart';
import 'package:sammy_jewellers/data/models/enquiry_model.dart';
import 'package:sammy_jewellers/data/models/store_order_model.dart';
import 'package:sammy_jewellers/data/repositories/enquiry_repository.dart';
import 'package:sammy_jewellers/data/repositories/order_repository.dart';
import 'package:sammy_jewellers/data/repositories/store_order_repository.dart';

enum _PendingKind { enquiry, onlineOrder, storeOrder }

class _PendingEmailItem {
  const _PendingEmailItem({
    required this.kind,
    required this.id,
    required this.title,
    required this.subtitle,
    required this.when,
    required this.error,
    this.enquiry,
    this.order,
    this.storeOrder,
  });

  final _PendingKind kind;
  final String id;
  final String title;
  final String subtitle;
  final DateTime when;
  final String error;
  final EnquiryModel? enquiry;
  final OrderModel? order;
  final StoreOrderModel? storeOrder;

  String get kindLabel {
    switch (kind) {
      case _PendingKind.enquiry:
        return 'Enquiry';
      case _PendingKind.onlineOrder:
        return 'Online order';
      case _PendingKind.storeOrder:
        return 'Store order';
    }
  }
}

/// Admin list of saved enquiries/orders whose shop notify email has not succeeded.
class AdminPendingEmailsScreen extends StatefulWidget {
  const AdminPendingEmailsScreen({super.key});

  @override
  State<AdminPendingEmailsScreen> createState() => _AdminPendingEmailsScreenState();
}

class _AdminPendingEmailsScreenState extends State<AdminPendingEmailsScreen> {
  final _enquiryRepo = EnquiryRepository();
  final _orderRepo = OrderRepository();
  final _storeOrderRepo = StoreOrderRepository();
  final _dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

  final _retrying = <String>{};

  String _key(_PendingKind kind, String id) => '${kind.name}:$id';

  Future<void> _retry(_PendingEmailItem item) async {
    final key = _key(item.kind, item.id);
    setState(() => _retrying.add(key));
    try {
      switch (item.kind) {
        case _PendingKind.enquiry:
          await _enquiryRepo.resendEmail(item.enquiry!);
        case _PendingKind.onlineOrder:
          await _orderRepo.resendOrderEmail(item.order!);
        case _PendingKind.storeOrder:
          await _storeOrderRepo.resendEmail(item.storeOrder!);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${item.kindLabel} email sent')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          duration: const Duration(seconds: 6),
        ),
      );
    } finally {
      if (mounted) setState(() => _retrying.remove(key));
    }
  }

  List<_PendingEmailItem> _merge({
    required List<EnquiryModel> enquiries,
    required List<OrderModel> orders,
    required List<StoreOrderModel> storeOrders,
  }) {
    final items = <_PendingEmailItem>[
      ...enquiries.map(
        (e) => _PendingEmailItem(
          kind: _PendingKind.enquiry,
          id: e.id,
          title: e.customerName.isEmpty ? e.id : e.customerName,
          subtitle: '${e.mobileNumber} · ${e.productsLabel}',
          when: e.createdAt,
          error: e.emailError,
          enquiry: e,
        ),
      ),
      ...orders.map(
        (o) => _PendingEmailItem(
          kind: _PendingKind.onlineOrder,
          id: o.id,
          title: o.customerName.isEmpty ? o.username : o.customerName,
          subtitle: '${o.mobileNumber} · ₹${o.paidAmount.toStringAsFixed(0)}',
          when: o.placedAt,
          error: o.emailError,
          order: o,
        ),
      ),
      ...storeOrders.map(
        (o) => _PendingEmailItem(
          kind: _PendingKind.storeOrder,
          id: o.id,
          title: o.customerName,
          subtitle: '${o.mobileNumber} · ₹${o.totalAmount.toStringAsFixed(0)}',
          when: o.createdAt,
          error: o.emailError,
          storeOrder: o,
        ),
      ),
    ];
    items.sort((a, b) => b.when.compareTo(a.when));
    return items;
  }

  @override
  Widget build(BuildContext context) {
    return AdminPageScaffold(
      title: 'Pending emails',
      body: StreamBuilder<List<EnquiryModel>>(
        stream: _enquiryRepo.watchPendingEmail(),
        builder: (context, enquirySnap) {
          return StreamBuilder<List<OrderModel>>(
            stream: _orderRepo.watchPendingEmail(),
            builder: (context, orderSnap) {
              return StreamBuilder<List<StoreOrderModel>>(
                stream: _storeOrderRepo.watchPendingEmail(),
                builder: (context, storeSnap) {
                  if (enquirySnap.hasError || orderSnap.hasError || storeSnap.hasError) {
                    return Center(
                      child: Text(
                        'Failed to load: ${enquirySnap.error ?? orderSnap.error ?? storeSnap.error}',
                      ),
                    );
                  }
                  if (!enquirySnap.hasData || !orderSnap.hasData || !storeSnap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final items = _merge(
                    enquiries: enquirySnap.data!,
                    orders: orderSnap.data!,
                    storeOrders: storeSnap.data!,
                  );

                  if (items.isEmpty) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No pending emails.\nFailed or unsent shop notifications will appear here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.black54, height: 1.4),
                        ),
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final busy = _retrying.contains(_key(item.kind, item.id));
                      return Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                          title: Text(
                            '${item.kindLabel} · ${item.title}',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 4),
                              Text(item.subtitle, style: const TextStyle(fontSize: 12)),
                              Text(
                                _dateFmt.format(item.when),
                                style: const TextStyle(fontSize: 11, color: Colors.black45),
                              ),
                              if (item.error.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  item.error,
                                  style: TextStyle(fontSize: 11, color: Colors.red.shade700, height: 1.3),
                                ),
                              ] else ...[
                                const SizedBox(height: 6),
                                const Text(
                                  'Email not sent yet (still pending or in progress).',
                                  style: TextStyle(fontSize: 11, color: Colors.black54),
                                ),
                              ],
                            ],
                          ),
                          isThreeLine: true,
                          trailing: FilledButton(
                            onPressed: busy ? null : () => _retry(item),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.deepGold,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            child: busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Retry'),
                          ),
                        ),
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

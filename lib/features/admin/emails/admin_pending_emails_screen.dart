import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/data/models/cart_item.dart';
import 'package:sj_app/data/models/enquiry_model.dart';
import 'package:sj_app/data/models/pending_email_draft.dart';
import 'package:sj_app/data/models/store_order_model.dart';
import 'package:sj_app/data/repositories/enquiry_repository.dart';
import 'package:sj_app/data/repositories/order_repository.dart';
import 'package:sj_app/data/repositories/store_order_repository.dart';

enum _PendingKind { enquiry, onlineOrder, storeOrder }

class _PendingEmailItem {
  const _PendingEmailItem({
    required this.kind,
    required this.id,
    required this.title,
    required this.when,
    required this.error,
    required this.pendingEmail,
    this.enquiry,
    this.order,
    this.storeOrder,
  });

  final _PendingKind kind;
  final String id;
  final String title;
  final DateTime when;
  final String error;
  final PendingEmailDraft pendingEmail;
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
  late final EnquiryRepository _enquiryRepo;
  late final OrderRepository _orderRepo;
  late final StoreOrderRepository _storeOrderRepo;
  final _dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

  final _busy = <String>{};

  String _key(_PendingKind kind, String id) => '${kind.name}:$id';

  @override
  void initState() {
    super.initState();
    _enquiryRepo = context.read<EnquiryRepository>();
    _orderRepo = context.read<OrderRepository>();
    _storeOrderRepo = context.read<StoreOrderRepository>();
  }

  Future<void> _retry(_PendingEmailItem item) async {
    final key = _key(item.kind, item.id);
    setState(() => _busy.add(key));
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
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _markDone(_PendingEmailItem item) async {
    final key = _key(item.kind, item.id);
    setState(() => _busy.add(key));
    try {
      switch (item.kind) {
        case _PendingKind.enquiry:
          await _enquiryRepo.markEmailDone(item.id);
        case _PendingKind.onlineOrder:
          await _orderRepo.markEmailDone(item.id);
        case _PendingKind.storeOrder:
          await _storeOrderRepo.markEmailDone(item.id);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${item.kindLabel} marked done')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busy.remove(key));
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
          when: e.createdAt,
          error: e.emailError,
          pendingEmail: e.pendingEmail,
          enquiry: e,
        ),
      ),
      ...orders.map(
        (o) => _PendingEmailItem(
          kind: _PendingKind.onlineOrder,
          id: o.id,
          title: o.customerName.isEmpty ? o.username : o.customerName,
          when: o.placedAt,
          error: o.emailError,
          pendingEmail: o.pendingEmail,
          order: o,
        ),
      ),
      ...storeOrders.map(
        (o) => _PendingEmailItem(
          kind: _PendingKind.storeOrder,
          id: o.id,
          title: o.customerName,
          when: o.createdAt,
          error: o.emailError,
          pendingEmail: o.pendingEmail,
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
                      final busy = _busy.contains(_key(item.kind, item.id));
                      final draft = item.pendingEmail;
                      final to = draft.recipientsLabel.isEmpty ? '—' : draft.recipientsLabel;
                      final subject = draft.subject.trim().isEmpty ? '—' : draft.subject.trim();
                      final content = draft.content.trim().isEmpty ? '—' : draft.content.trim();

                      return Container(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '${item.kindLabel} · ${item.title}',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _dateFmt.format(item.when),
                              style: const TextStyle(fontSize: 11, color: Colors.black45),
                            ),
                            const SizedBox(height: 8),
                            Text('To: $to', style: const TextStyle(fontSize: 12)),
                            Text('Subject: $subject', style: const TextStyle(fontSize: 12)),
                            const SizedBox(height: 4),
                            Text(
                              content,
                              maxLines: 6,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: Colors.black87, height: 1.35),
                            ),
                            if (item.error.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                item.error,
                                style: TextStyle(fontSize: 11, color: Colors.red.shade700, height: 1.3),
                              ),
                            ] else ...[
                              const SizedBox(height: 8),
                              const Text(
                                'Email not sent yet (still pending or in progress).',
                                style: TextStyle(fontSize: 11, color: Colors.black54),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                FilledButton(
                                  onPressed: busy ? null : () => _retry(item),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.deepGold,
                                    padding: const EdgeInsets.symmetric(horizontal: 14),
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
                                OutlinedButton(
                                  onPressed: busy ? null : () => _markDone(item),
                                  child: const Text('Mark done'),
                                ),
                              ],
                            ),
                          ],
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

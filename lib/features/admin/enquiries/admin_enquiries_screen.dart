import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/firestore/firestore_user_message.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/data/models/enquiry_model.dart';
import 'package:sj_app/data/repositories/enquiry_repository.dart';
import 'package:sj_app/features/admin/widgets/admin_show_deleted_bar.dart';

class AdminEnquiriesScreen extends StatefulWidget {
  const AdminEnquiriesScreen({super.key});

  @override
  State<AdminEnquiriesScreen> createState() => _AdminEnquiriesScreenState();
}

class _AdminEnquiriesScreenState extends State<AdminEnquiriesScreen> {
  late final EnquiryRepository _repo;
  final _enquiryIdCtrl = TextEditingController();
  final _productCtrl = TextEditingController();
  final _customerCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String _enquiryIdQ = '';
  String _productQ = '';
  String _customerQ = '';
  String _mobileQ = '';
  String _emailQ = '';
  String _cityQ = '';
  String _notesQ = '';
  String _statusQ = 'all';
  DateTime? _fromDate;
  DateTime? _toDate;
  bool _filtersVisible = false;
  bool _showDeleted = false;

  bool get _hasActiveFilters =>
      _enquiryIdQ.trim().isNotEmpty ||
      _productQ.trim().isNotEmpty ||
      _customerQ.trim().isNotEmpty ||
      _mobileQ.trim().isNotEmpty ||
      _emailQ.trim().isNotEmpty ||
      _cityQ.trim().isNotEmpty ||
      _notesQ.trim().isNotEmpty ||
      _statusQ != 'all' ||
      _fromDate != null ||
      _toDate != null;

  @override
  void initState() {
    super.initState();
    _repo = context.read<EnquiryRepository>();
  }

  @override
  void dispose() {
    _enquiryIdCtrl.dispose();
    _productCtrl.dispose();
    _customerCtrl.dispose();
    _mobileCtrl.dispose();
    _emailCtrl.dispose();
    _cityCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  String _fmtDay(DateTime? d) => d == null ? 'Any' : DateFormat('dd MMM yyyy').format(d);

  List<EnquiryModel> _filtered(List<EnquiryModel> list) {
    final enquiryIdQ = _enquiryIdQ.trim().toLowerCase();
    final customerQ = _customerQ.trim().toLowerCase();
    final mobileQ = _mobileQ.trim().toLowerCase();
    final mobileDigitsQ = mobileQ.replaceAll(RegExp(r'\D'), '');
    final emailQ = _emailQ.trim().toLowerCase();
    final cityQ = _cityQ.trim().toLowerCase();
    final notesQ = _notesQ.trim().toLowerCase();
    final from = _fromDate == null ? null : _dateOnly(_fromDate!);
    final to = _toDate == null ? null : _dateOnly(_toDate!);

    return list.where((e) {
      if (enquiryIdQ.isNotEmpty && !e.id.toLowerCase().contains(enquiryIdQ)) {
        return false;
      }
      if (_productQ.trim().isNotEmpty && !e.matchesProductQuery(_productQ)) {
        return false;
      }
      if (customerQ.isNotEmpty && !e.customerName.toLowerCase().contains(customerQ)) {
        return false;
      }
      if (mobileQ.isNotEmpty) {
        final contact = e.mobileNumber.toLowerCase();
        final digits = contact.replaceAll(RegExp(r'\D'), '');
        final textMatch = contact.contains(mobileQ);
        final digitMatch = mobileDigitsQ.isNotEmpty && digits.contains(mobileDigitsQ);
        if (!textMatch && !digitMatch) return false;
      }
      if (emailQ.isNotEmpty && !e.email.toLowerCase().contains(emailQ)) {
        return false;
      }
      if (cityQ.isNotEmpty && !e.city.toLowerCase().contains(cityQ)) {
        return false;
      }
      if (notesQ.isNotEmpty && !e.notes.toLowerCase().contains(notesQ)) {
        return false;
      }
      if (_statusQ != 'all' && e.status != _statusQ) {
        return false;
      }
      if (from != null || to != null) {
        final day = _dateOnly(e.createdAt);
        if (from != null && day.isBefore(from)) return false;
        if (to != null && day.isAfter(to)) return false;
      }
      return true;
    }).toList();
  }

  void _clearFilters() {
    setState(() {
      _enquiryIdCtrl.clear();
      _productCtrl.clear();
      _customerCtrl.clear();
      _mobileCtrl.clear();
      _emailCtrl.clear();
      _cityCtrl.clear();
      _notesCtrl.clear();
      _enquiryIdQ = '';
      _productQ = '';
      _customerQ = '';
      _mobileQ = '';
      _emailQ = '';
      _cityQ = '';
      _notesQ = '';
      _statusQ = 'all';
      _fromDate = null;
      _toDate = null;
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

  Future<void> _setStatus(EnquiryModel enquiry, String status) async {
    try {
      await _repo.updateStatus(enquiry.id, status);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(firestoreUserMessage(e))));
    }
  }

  Future<void> _delete(EnquiryModel enquiry) async {
    final forever = enquiry.isDeleted || _showDeleted;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(forever ? 'Delete forever' : 'Delete enquiry'),
        content: Text(
          forever
              ? 'Permanently delete enquiry from ${enquiry.customerName}? This cannot be undone.'
              : 'Move enquiry from ${enquiry.customerName} to deleted? You can clear it later.',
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
        await _repo.permanentlyDeleteEnquiry(enquiry.id);
      } else {
        await _repo.deleteEnquiry(enquiry.id);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(forever ? 'Enquiry permanently deleted' : 'Enquiry moved to deleted'),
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
          'Permanently delete every soft-deleted enquiry? This cannot be undone.',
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
      final n = await _repo.clearDeletedEnquiries();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(content: Text('Permanently deleted $n enquiry(ies)')),
      );
    } catch (e) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(content: Text(firestoreUserMessage(e, action: 'Clear trash'))),
      );
    } finally {
      final ctx = dialogContext;
      if (ctx != null && ctx.mounted) {
        Navigator.of(ctx).pop();
      }
    }
  }

  Future<void> _restore(EnquiryModel enquiry) async {
    try {
      await _repo.restoreEnquiry(enquiry.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enquiry restored')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(firestoreUserMessage(e))));
    }
  }

  Future<void> _resendEmail(EnquiryModel enquiry) async {
    try {
      await _repo.resendEmail(enquiry);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enquiry email resent to shop inbox')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Email failed: ${e.toString().replaceFirst('Exception: ', '')}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

    return AdminPageScaffold(
      title: 'Enquiries',
      actions: [
        IconButton(
          tooltip: _filtersVisible ? 'Hide filters' : 'Show filters',
          onPressed: () => setState(() => _filtersVisible = !_filtersVisible),
          icon: Badge(
            isLabelVisible: _hasActiveFilters,
            child: Icon(_filtersVisible ? Icons.filter_alt : Icons.filter_alt_outlined),
          ),
        ),
      ],
      body: StreamBuilder<List<EnquiryModel>>(
        stream: _repo.watchAllEnquiries(includeDeleted: _showDeleted),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Could not load enquiries.\n${snap.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.black54),
                ),
              ),
            );
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final all = snap.data!;
          final enquiries = _filtered(all);

          return Column(
            children: [
              AdminShowDeletedBar(
                showDeleted: _showDeleted,
                onChanged: (v) => setState(() => _showDeleted = v),
                onClearDeleted: _clearDeleted,
                clearEnabled: all.isNotEmpty,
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
                          controller: _enquiryIdCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Enquiry ID',
                            prefixIcon: Icon(Icons.tag),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _enquiryIdQ = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _productCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Product ID / code',
                            prefixIcon: Icon(Icons.qr_code_2),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _productQ = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _customerCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Customer name',
                            prefixIcon: Icon(Icons.badge_outlined),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _customerQ = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _mobileCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Mobile number',
                            prefixIcon: Icon(Icons.phone_outlined),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _mobileQ = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            prefixIcon: Icon(Icons.email_outlined),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _emailQ = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _cityCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'City',
                            prefixIcon: Icon(Icons.location_city_outlined),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _cityQ = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _notesCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Notes contains',
                            prefixIcon: Icon(Icons.notes_outlined),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _notesQ = v),
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          initialValue: _statusQ,
                          decoration: const InputDecoration(
                            labelText: 'Status',
                            prefixIcon: Icon(Icons.flag_outlined),
                            isDense: true,
                          ),
                          items: const [
                            DropdownMenuItem(value: 'all', child: Text('All statuses')),
                            DropdownMenuItem(value: 'new', child: Text('New')),
                            DropdownMenuItem(value: 'contacted', child: Text('Contacted')),
                            DropdownMenuItem(value: 'closed', child: Text('Closed')),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            setState(() => _statusQ = v);
                          },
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
              if (_filtersVisible || _hasActiveFilters)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Showing ${enquiries.length} of ${all.length}',
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ),
                ),
              Expanded(
                child: enquiries.isEmpty
                    ? const Center(
                        child: Text('No enquiries found', style: TextStyle(color: Colors.black54)),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: enquiries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final e = enquiries[index];
                          return _EnquiryCard(
                            enquiry: e,
                            currency: currency,
                            dateFmt: dateFmt,
                            showDeleted: _showDeleted,
                            onStatus: (status) => _setStatus(e, status),
                            onDelete: () => _delete(e),
                            onRestore: () => _restore(e),
                            onResendEmail: () => _resendEmail(e),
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

class _EnquiryCard extends StatelessWidget {
  const _EnquiryCard({
    required this.enquiry,
    required this.currency,
    required this.dateFmt,
    required this.showDeleted,
    required this.onStatus,
    required this.onDelete,
    required this.onRestore,
    required this.onResendEmail,
  });

  final EnquiryModel enquiry;
  final NumberFormat currency;
  final DateFormat dateFmt;
  final bool showDeleted;
  final ValueChanged<String> onStatus;
  final VoidCallback onDelete;
  final VoidCallback onRestore;
  final VoidCallback onResendEmail;

  @override
  Widget build(BuildContext context) {
    final e = enquiry;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.gold.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    e.customerName.isEmpty ? '—' : e.customerName,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ),
                _StatusBadge(status: e.status),
                PopupMenuButton<String>(
                  tooltip: 'More',
                  onSelected: (value) {
                    if (value == 'resend') onResendEmail();
                    if (value == 'restore') onRestore();
                    if (value == 'delete') onDelete();
                  },
                  itemBuilder: (_) => [
                    if (!showDeleted)
                      const PopupMenuItem(value: 'resend', child: Text('Resend email to shop')),
                    if (showDeleted)
                      const PopupMenuItem(value: 'restore', child: Text('Restore')),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        showDeleted ? 'Delete forever' : 'Delete',
                        style: TextStyle(color: Colors.red.shade700),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            Text(dateFmt.format(e.createdAt), style: const TextStyle(fontSize: 11, color: Colors.black54)),
            const SizedBox(height: 8),
            Text('Mobile: ${e.mobileNumber}'),
            if (e.email.isNotEmpty) Text('Email: ${e.email}'),
            Text('City: ${e.city.isEmpty ? '—' : e.city}'),
            Text('Products: ${e.productsLabel.isEmpty ? '—' : e.productsLabel}'),
            Text('Approx: ${currency.format(e.approxTotal)}'),
            Text(
              e.emailNotified ? 'Shop email: sent' : 'Shop email: not sent',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: e.emailNotified ? Colors.green.shade700 : Colors.orange.shade800,
              ),
            ),
            if (!e.emailNotified && e.emailError.isNotEmpty)
              Text(e.emailError, style: TextStyle(fontSize: 11, color: Colors.red.shade700)),
            if (e.notes.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Notes: ${e.notes}', style: const TextStyle(fontSize: 12)),
            ],
            if (e.items.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...e.items.map((item) {
                final code = item.productCode.isEmpty ? item.productId : item.productCode;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '• $code'
                    '${item.description.isNotEmpty ? ' — ${item.description}' : ''}'
                    ' (${item.weightGrams.toStringAsFixed(2)} g × ${item.quantity})',
                    style: const TextStyle(fontSize: 12, color: Colors.black87),
                  ),
                );
              }),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: e.status == 'new' ? null : () => onStatus('new'),
                  child: const Text('Mark new'),
                ),
                OutlinedButton(
                  onPressed: e.status == 'contacted' ? null : () => onStatus('contacted'),
                  child: const Text('Contacted'),
                ),
                FilledButton(
                  onPressed: e.status == 'closed' ? null : () => onStatus('closed'),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
                  child: const Text('Close'),
                ),
                OutlinedButton.icon(
                  onPressed: onResendEmail,
                  icon: const Icon(Icons.mail_outline, size: 16),
                  label: const Text('Resend email'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    switch (status) {
      case 'contacted':
        bg = Colors.blue.shade50;
        fg = Colors.blue.shade800;
        break;
      case 'closed':
        bg = Colors.green.shade50;
        fg = Colors.green.shade800;
        break;
      default:
        bg = Colors.orange.shade50;
        fg = Colors.orange.shade800;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.4),
      ),
    );
  }
}

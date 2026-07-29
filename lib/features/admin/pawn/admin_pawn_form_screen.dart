import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/core/widgets/product_image.dart';
import 'package:sj_app/data/models/pawn_ticket.dart';
import 'package:sj_app/data/models/product_model.dart';
import 'package:sj_app/data/repositories/pawn_repository.dart';
import 'package:sj_app/features/admin/products/utils/image_upload_helper.dart';

class AdminPawnFormScreen extends StatefulWidget {
  const AdminPawnFormScreen({super.key, this.ticket});

  final PawnTicket? ticket;

  @override
  State<AdminPawnFormScreen> createState() => _AdminPawnFormScreenState();
}

class _ItemDraft {
  _ItemDraft({
    String itemType = '',
    String weight = '',
    this.purity = ProductPurity.hallmark916,
    String note = '',
  })  : itemCtrl = TextEditingController(text: itemType),
        weightCtrl = TextEditingController(text: weight),
        noteCtrl = TextEditingController(text: note);

  final TextEditingController itemCtrl;
  final TextEditingController weightCtrl;
  final TextEditingController noteCtrl;
  String purity;

  void dispose() {
    itemCtrl.dispose();
    weightCtrl.dispose();
    noteCtrl.dispose();
  }
}

class _AdminPawnFormScreenState extends State<AdminPawnFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final PawnRepository _repo;
  final _nameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _loanCtrl = TextEditingController();
  final _interestCtrl = TextEditingController(text: '2');
  final _notesCtrl = TextEditingController();
  final List<_ItemDraft> _items = [];

  DateTime _openDate = DateTime.now();
  DateTime? _nextReviewDate;
  String _status = PawnStatus.active;
  final List<String> _photos = [];
  bool _saving = false;

  bool get _isEdit => widget.ticket != null;

  static const _itemHints = [
    'Necklace',
    'Chain',
    'Ring',
    'Bangle',
    'Earring',
    'Bracelet',
    'Coin',
    'Other',
  ];

  static const _purityOptions = [
    ProductPurity.hallmark916,
    ProductPurity.pure24,
    ProductPurity.pure24And916,
  ];

  @override
  void initState() {
    super.initState();
    _repo = context.read<PawnRepository>();
    final t = widget.ticket;
    if (t != null) {
      _nameCtrl.text = t.customerName;
      _mobileCtrl.text = t.mobileNumber;
      _loanCtrl.text = t.loanAmount.toStringAsFixed(0);
      _interestCtrl.text = t.interestPercent.toString();
      _notesCtrl.text = t.notes;
      _openDate = t.openDate;
      _nextReviewDate = t.nextReviewDate;
      _status = t.status;
      _photos.addAll(t.photos);
      final source = t.effectiveItems;
      if (source.isEmpty) {
        _items.add(_ItemDraft());
      } else {
        for (final item in source) {
          _items.add(
            _ItemDraft(
              itemType: item.itemType,
              weight: item.weightGrams > 0 ? item.weightGrams.toString() : '',
              purity: _purityOptions.contains(item.purity)
                  ? item.purity
                  : ProductPurity.hallmark916,
              note: item.note,
            ),
          );
        }
      }
    } else {
      _items.add(_ItemDraft());
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _loanCtrl.dispose();
    _interestCtrl.dispose();
    _notesCtrl.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  void _addItem() {
    setState(() => _items.add(_ItemDraft()));
  }

  void _removeItem(int index) {
    if (_items.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ticket needs at least one item')),
      );
      return;
    }
    setState(() {
      _items.removeAt(index).dispose();
    });
  }

  Future<void> _pickOpenDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _openDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) setState(() => _openDate = picked);
  }

  Future<void> _pickReviewDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextReviewDate ?? DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (picked != null) setState(() => _nextReviewDate = picked);
  }

  Future<void> _addPhoto() async {
    if (_photos.length >= 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maximum 6 photos per ticket')),
      );
      return;
    }
    final bytes = await pickImageBytes(context);
    if (bytes == null) return;
    final compressed = await compressForFirestore(Uint8List.fromList(bytes));
    final url = await uploadPickedImage(bytes: compressed);
    if (url == null || url.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save photo')),
      );
      return;
    }
    setState(() => _photos.add(url));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final items = <PawnItem>[];
      for (final draft in _items) {
        items.add(
          PawnItem(
            itemType: draft.itemCtrl.text.trim(),
            weightGrams: double.parse(draft.weightCtrl.text.trim()),
            purity: draft.purity,
            note: draft.noteCtrl.text.trim(),
          ),
        );
      }

      final draft = PawnTicket(
        id: widget.ticket?.id ?? '',
        ticketNo: widget.ticket?.ticketNo ?? '',
        customerName: _nameCtrl.text.trim(),
        mobileNumber: _mobileCtrl.text.trim(),
        items: items,
        loanAmount: double.parse(_loanCtrl.text.trim()),
        interestPercent: double.parse(_interestCtrl.text.trim()),
        openDate: _openDate,
        status: _status,
        photos: List.of(_photos),
        notes: _notesCtrl.text.trim(),
        payments: widget.ticket?.payments ?? const [],
        nextReviewDate: _nextReviewDate,
        closedAt: widget.ticket?.closedAt,
        closingBalance: widget.ticket?.closingBalance,
        closingMonths: widget.ticket?.closingMonths,
        closingInterest: widget.ticket?.closingInterest,
        createdAt: widget.ticket?.createdAt ?? DateTime.now(),
      );

      if (_isEdit) {
        await _repo.updateTicket(draft);
      } else {
        await _repo.createTicket(draft);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_isEdit ? 'Ticket updated' : 'Pawn ticket created')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('dd MMM yyyy');
    return AdminPageScaffold(
      title: _isEdit ? 'Edit pawn ticket' : 'New pawn ticket',
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: adminPanelDecoration(),
                child: Text(
                  'One ticket can hold multiple items under a single loan. '
                  'Interest is charged per 30-day month.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: Colors.black.withValues(alpha: 0.7),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Customer name *'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _mobileCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Mobile *'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Items',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _addItem,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add item'),
                  ),
                ],
              ),
              for (var i = 0; i < _items.length; i++) ...[
                const SizedBox(height: 8),
                _ItemCard(
                  index: i,
                  draft: _items[i],
                  hints: _itemHints,
                  purityOptions: _purityOptions,
                  canRemove: _items.length > 1,
                  onRemove: () => _removeItem(i),
                  onPurityChanged: (v) => setState(() => _items[i].purity = v),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _loanCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration:
                          const InputDecoration(labelText: 'Loan amount (₹) *'),
                      validator: (v) {
                        final n = double.tryParse((v ?? '').trim());
                        if (n == null || n <= 0) return 'Enter amount';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _interestCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Interest % / mo *',
                        helperText: 'Per 30 days',
                      ),
                      validator: (v) {
                        final n = double.tryParse((v ?? '').trim());
                        if (n == null || n < 0) return 'Enter %';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Open date'),
                subtitle: Text(dateFmt.format(_openDate)),
                trailing: const Icon(Icons.calendar_today_outlined),
                onTap: _pickOpenDate,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Next review (optional)'),
                subtitle: Text(
                  _nextReviewDate == null
                      ? 'Not set'
                      : dateFmt.format(_nextReviewDate!),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_nextReviewDate != null)
                      IconButton(
                        tooltip: 'Clear',
                        onPressed: () => setState(() => _nextReviewDate = null),
                        icon: const Icon(Icons.clear),
                      ),
                    const Icon(Icons.event_outlined),
                  ],
                ),
                onTap: _pickReviewDate,
              ),
              if (_isEdit) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: PawnStatus.values.contains(_status)
                      ? _status
                      : PawnStatus.active,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: PawnStatus.values
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _status = v);
                  },
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Notes',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Photos (${_photos.length}/6)',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _photos.length; i++)
                    Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            width: 88,
                            height: 88,
                            child: AppStoredImage(
                              imageData: _photos[i],
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          top: 0,
                          child: IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                setState(() => _photos.removeAt(i)),
                            icon: const Icon(Icons.cancel, color: Colors.red),
                          ),
                        ),
                      ],
                    ),
                  if (_photos.length < 6)
                    OutlinedButton.icon(
                      onPressed: _addPhoto,
                      icon: const Icon(Icons.add_a_photo_outlined),
                      label: const Text('Add photo'),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.deepGold,
                  minimumSize: const Size.fromHeight(48),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_isEdit ? 'Update ticket' : 'Create ticket'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.index,
    required this.draft,
    required this.hints,
    required this.purityOptions,
    required this.canRemove,
    required this.onRemove,
    required this.onPurityChanged,
  });

  final int index;
  final _ItemDraft draft;
  final List<String> hints;
  final List<String> purityOptions;
  final bool canRemove;
  final VoidCallback onRemove;
  final ValueChanged<String> onPurityChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: adminPanelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Item ${index + 1}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (canRemove)
                IconButton(
                  tooltip: 'Remove item',
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                ),
            ],
          ),
          TextFormField(
            controller: draft.itemCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Item type *',
              isDense: true,
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Required' : null,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final hint in hints)
                ActionChip(
                  label: Text(hint, style: const TextStyle(fontSize: 12)),
                  onPressed: () => draft.itemCtrl.text = hint,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: draft.weightCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Weight (g) *',
                    isDense: true,
                  ),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim());
                    if (n == null || n <= 0) return 'Enter weight';
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: purityOptions.contains(draft.purity)
                      ? draft.purity
                      : ProductPurity.hallmark916,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Purity',
                    isDense: true,
                  ),
                  items: purityOptions
                      .map(
                        (p) => DropdownMenuItem(
                          value: p,
                          child: Text(
                            ProductPurity.shortLabel(p),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) onPurityChanged(v);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: draft.noteCtrl,
            decoration: const InputDecoration(
              labelText: 'Item note (optional)',
              isDense: true,
            ),
          ),
        ],
      ),
    );
  }
}

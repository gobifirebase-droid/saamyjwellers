import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/firestore/firestore_user_message.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/data/models/product_model.dart';
import 'package:sj_app/data/repositories/product_repository.dart';
import 'package:sj_app/data/repositories/rate_repository.dart';
import 'package:sj_app/data/repositories/banner_repository.dart';
import 'package:sj_app/features/admin/banners/banner_type_dropdown.dart';

class AdminProductBulkScreen extends StatefulWidget {
  const AdminProductBulkScreen({super.key});

  @override
  State<AdminProductBulkScreen> createState() => _AdminProductBulkScreenState();
}

class _AdminProductBulkScreenState extends State<AdminProductBulkScreen> {
  late final ProductRepository _productRepo;
  late final RateRepository _rateRepo;
  late final BannerRepository _bannerRepo;
  final _wastageCtrl = TextEditingController();
  final _makingCtrl = TextEditingController();
  final _discountCtrl = TextEditingController();

  String _filterCategory = 'All';
  String _filterBanner = 'All';
  String _filterAudience = 'All';
  String _editCategory = ProductCatalog.adminCategories.first;
  String _editBanner = ProductBannerType.normal;
  String _editAudience = ProductAudience.both.code;
  String _editPurity = ProductPurity.hallmark916;
  bool? _editInStock;

  List<String> _bannerFilterItems = const ['All', ...ProductBannerType.productChoices];
  List<String> _bannerEditItems = ProductBannerType.productChoices;

  bool _applyCategory = false;
  bool _applyBanner = false;
  bool _applyAudience = false;
  bool _applyPurity = false;
  bool _applyWastage = false;
  bool _applyMaking = false;
  bool _applyDiscount = false;
  bool _applyInStock = false;

  int? _matchCount;
  bool _counting = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _productRepo = context.read<ProductRepository>();
    _rateRepo = context.read<RateRepository>();
    _bannerRepo = context.read<BannerRepository>();
    _loadBannerTypes();
    _refreshCount();
  }

  Future<void> _loadBannerTypes() async {
    try {
      final live = await _bannerRepo.fetchDistinctTypes();
      if (!mounted) return;
      final merged = ProductBannerType.mergeChoices(
        liveTypes: live,
        includeNormal: true,
        ensureIncluded: _editBanner,
      );
      setState(() {
        _bannerEditItems = merged;
        _bannerFilterItems = ['All', ...merged];
        if (!_bannerFilterItems.contains(_filterBanner)) {
          _filterBanner = 'All';
        }
        if (!_bannerEditItems.contains(_editBanner)) {
          _editBanner = ProductBannerType.normal;
        }
      });
    } catch (_) {
      // Keep defaults.
    }
  }

  @override
  void dispose() {
    _wastageCtrl.dispose();
    _makingCtrl.dispose();
    _discountCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshCount() async {
    setState(() => _counting = true);
    final count = await _productRepo.countProductsMatching(
      category: _filterCategory,
      bannerType: _filterBanner,
      forAudience: _filterAudience,
    );
    if (!mounted) return;
    setState(() {
      _matchCount = count;
      _counting = false;
    });
  }

  Future<bool> _confirmDestructive({
    required String title,
    required String message,
    required String confirmWord,
  }) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(message),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              decoration: InputDecoration(labelText: 'Type $confirmWord to confirm', isDense: true),
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim() == confirmWord),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return ok == true;
  }

  Map<String, dynamic> _buildPatch() {
    final patch = <String, dynamic>{};
    if (_applyCategory) patch['category'] = _editCategory;
    if (_applyBanner) patch['bannerType'] = _editBanner;
    if (_applyAudience) patch['forAudience'] = _editAudience;
    if (_applyPurity) patch['purity'] = _editPurity;
    if (_applyWastage) {
      patch['wastagePercent'] = double.parse(_wastageCtrl.text.trim());
    }
    if (_applyMaking) {
      patch['makingCharges'] = double.parse(_makingCtrl.text.trim());
    }
    if (_applyDiscount) {
      patch['discountPercent'] = double.parse(_discountCtrl.text.trim());
    }
    if (_applyInStock && _editInStock != null) {
      patch['inStock'] = _editInStock!;
    }
    return patch;
  }

  Future<void> _bulkUpdate() async {
    final patch = _buildPatch();
    if (patch.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one field to update')),
      );
      return;
    }
    if (_applyWastage && double.tryParse(_wastageCtrl.text.trim()) == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter valid wastage %')));
      return;
    }
    if (_applyMaking && double.tryParse(_makingCtrl.text.trim()) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter valid making charges')),
      );
      return;
    }
    if (_applyDiscount && double.tryParse(_discountCtrl.text.trim()) == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter valid discount %')));
      return;
    }

    final count = _matchCount ?? 0;
    if (count == 0) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bulk update'),
        content: Text('Update $count matching product(s)?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Update')),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final rates = await _rateRepo.getRates();
      final updated = await _productRepo.bulkUpdateProductsMatching(
        category: _filterCategory,
        bannerType: _filterBanner,
        forAudience: _filterAudience,
        patch: patch,
        rates: rates,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Updated $updated product(s)')));
      await _refreshCount();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Update failed: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _bulkDelete() async {
    final count = _matchCount ?? 0;
    if (count == 0) return;

    final ok = await _confirmDestructive(
      title: 'Delete matching products',
      message: 'This will move $count product(s) matching the current filters to deleted (not permanent).',
      confirmWord: 'DELETE',
    );
    if (!ok || !mounted) return;

    setState(() => _busy = true);
    try {
      final deleted = await _productRepo.deleteProductsMatching(
        category: _filterCategory,
        bannerType: _filterBanner,
        forAudience: _filterAudience,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Deleted $deleted product(s)')));
      await _refreshCount();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteAllResetIds() async {
    final ok = await _confirmDestructive(
      title: 'Delete ALL products',
      message: 'This removes every product and resets product IDs so the next product will be SJ-000001.',
      confirmWord: 'DELETE ALL',
    );
    if (!ok || !mounted) return;

    setState(() => _busy = true);
    try {
      await _productRepo.clearAllProducts();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All products deleted — ID counter reset to 0')),
      );
      await _refreshCount();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(firestoreUserMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminPageScaffold(
      title: 'Bulk product tools',
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              _sectionTitle('Filter scope'),
              _card(
                child: Column(
                  children: [
                    _dropdown(
                      label: 'Category',
                      value: _filterCategory,
                      items: const ['All', ...ProductCatalog.adminCategories],
                      onChanged: (v) {
                        setState(() => _filterCategory = v!);
                        _refreshCount();
                      },
                    ),
                    const SizedBox(height: 8),
                    _dropdown(
                      label: 'Banner type',
                      value: _filterBanner,
                      items: _bannerFilterItems,
                      onChanged: (v) {
                        setState(() => _filterBanner = v!);
                        _refreshCount();
                      },
                    ),
                    const SizedBox(height: 8),
                    _dropdown(
                      label: 'For (audience)',
                      value: _filterAudience,
                      items: [
                        'All',
                        ...ProductAudience.values.map((a) => a.code),
                      ],
                      labels: {
                        'All': 'All',
                        for (final a in ProductAudience.values) a.code: a.label,
                      },
                      onChanged: (v) {
                        setState(() => _filterAudience = v!);
                        _refreshCount();
                      },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _counting ? 'Counting…' : '${_matchCount ?? 0} product(s) match',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.deepGold),
                    ),
                  ],
                ),
              ),
              _sectionTitle('Bulk edit (matching only)'),
              _card(
                child: Column(
                  children: [
                    _checkField(
                      'Change category',
                      _applyCategory,
                      (v) => setState(() => _applyCategory = v),
                      _dropdown(
                        label: 'New category',
                        value: _editCategory,
                        items: ProductCatalog.adminCategories,
                        onChanged: (v) => setState(() => _editCategory = v!),
                      ),
                    ),
                    _checkField(
                      'Change banner type',
                      _applyBanner,
                      (v) => setState(() => _applyBanner = v),
                      BannerTypeDropdownField(
                        value: _editBanner,
                        helperText: null,
                        onChanged: (v) => setState(() => _editBanner = v),
                      ),
                    ),
                    _checkField(
                      'Change audience (For)',
                      _applyAudience,
                      (v) => setState(() => _applyAudience = v),
                      _dropdown(
                        label: 'Audience',
                        value: _editAudience,
                        items: ProductAudience.values.map((a) => a.code).toList(),
                        labels: {for (final a in ProductAudience.values) a.code: a.label},
                        onChanged: (v) => setState(() => _editAudience = v!),
                      ),
                    ),
                    _checkField(
                      'Change purity',
                      _applyPurity,
                      (v) => setState(() => _applyPurity = v),
                      _dropdown(
                        label: 'Purity',
                        value: _editPurity,
                        items: const [
                          ProductPurity.hallmark916,
                          ProductPurity.pure24,
                          ProductPurity.pure24And916,
                        ],
                        onChanged: (v) => setState(() => _editPurity = v!),
                      ),
                    ),
                    _checkField(
                      'Change wastage %',
                      _applyWastage,
                      (v) => setState(() => _applyWastage = v),
                      TextField(
                        controller: _wastageCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Wastage %', isDense: true),
                      ),
                    ),
                    _checkField(
                      'Change making charges',
                      _applyMaking,
                      (v) => setState(() => _applyMaking = v),
                      TextField(
                        controller: _makingCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Making ₹', isDense: true),
                      ),
                    ),
                    _checkField(
                      'Change discount %',
                      _applyDiscount,
                      (v) => setState(() => _applyDiscount = v),
                      TextField(
                        controller: _discountCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Discount %', isDense: true),
                      ),
                    ),
                    _checkField(
                      'Change stock status',
                      _applyInStock,
                      (v) => setState(() => _applyInStock = v),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: true, label: Text('In stock')),
                          ButtonSegment(value: false, label: Text('Out of stock')),
                        ],
                        selected: {_editInStock ?? true},
                        onSelectionChanged: (s) => setState(() => _editInStock = s.first),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _bulkUpdate,
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Apply bulk update'),
                        style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
                      ),
                    ),
                  ],
                ),
              ),
              _sectionTitle('Delete'),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _busy || (_matchCount ?? 0) == 0 ? null : _bulkDelete,
                      icon: Icon(Icons.delete_outline, color: Colors.red.shade700),
                      label: Text(
                        'Delete matching (${_matchCount ?? 0})',
                        style: TextStyle(color: Colors.red.shade700),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: _busy ? null : _deleteAllResetIds,
                      icon: const Icon(Icons.warning_amber_rounded),
                      label: const Text('Delete ALL products & reset IDs'),
                      style: FilledButton.styleFrom(backgroundColor: Colors.red.shade800),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_busy)
            const ColoredBox(
              color: Color(0x44FFFFFF),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
      );

  Widget _card({required Widget child}) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(12),
        decoration: adminPanelDecoration(),
        child: child,
      );

  Widget _checkField(String label, bool checked, ValueChanged<bool> onCheck, Widget field) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(label, style: const TextStyle(fontSize: 13)),
            value: checked,
            onChanged: (v) => onCheck(v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
          ),
          if (checked) field,
        ],
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
    Map<String, String>? labels,
  }) {
    return InputDecorator(
      decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: items.contains(value) ? value : items.first,
          items: items.map((c) => DropdownMenuItem(value: c, child: Text(labels?[c] ?? c))).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

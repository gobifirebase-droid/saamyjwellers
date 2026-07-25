import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/admin_page_scaffold.dart';
import 'package:sammy_jewellers/core/widgets/product_image.dart';
import 'package:sammy_jewellers/data/models/product_model.dart';
import 'package:sammy_jewellers/data/repositories/product_repository.dart';
import 'package:sammy_jewellers/features/admin/products/admin_bulk_upload_screen.dart';
import 'package:sammy_jewellers/features/admin/products/admin_product_bulk_screen.dart';
import 'package:sammy_jewellers/features/admin/products/admin_product_form_screen.dart';
import 'package:sammy_jewellers/features/admin/products/utils/product_image_recompress.dart';
import 'package:sammy_jewellers/features/admin/products/utils/weight_presets.dart';
import 'package:sammy_jewellers/features/admin/widgets/admin_show_deleted_bar.dart';

class AdminProductsScreen extends StatefulWidget {
  const AdminProductsScreen({super.key});

  @override
  State<AdminProductsScreen> createState() => _AdminProductsScreenState();
}

class _AdminProductsScreenState extends State<AdminProductsScreen> {
  /// Space so sticky Apply / list content clear the extended FAB.
  static const _fabBottomClearance = 88.0;

  final _repo = ProductRepository();
  final _recompress = ProductImageRecompressService();
  final _productIdCtrl = TextEditingController();

  /// Draft filter values (edited before Apply).
  String _draftType = 'All';
  String? _draftWeightPreset;
  String? _draftAudience;
  String? _draftBannerType;

  /// Applied filter values (used after Apply).
  String _productIdQ = '';
  String _type = 'All';
  String? _weightPreset;
  String? _audienceFilter;
  String? _bannerTypeFilter;

  /// Products load only after the user taps Apply.
  bool _hasApplied = false;

  /// After Apply, filters collapse so the list starts at the top.
  bool _filtersExpanded = true;

  /// Multi-select mode for image recompress.
  bool _selectMode = false;
  final Set<String> _selectedIds = {};

  bool _showDeleted = false;

  Stream<List<ProductModel>> get _productsStream =>
      _repo.watchProducts(includeDeleted: _showDeleted);

  bool get _hasActiveFilters =>
      _productIdQ.trim().isNotEmpty ||
      _type != 'All' ||
      _weightPreset != null ||
      _audienceFilter != null ||
      _bannerTypeFilter != null;

  @override
  void dispose() {
    _productIdCtrl.dispose();
    super.dispose();
  }

  List<ProductModel> _filtered(List<ProductModel> products) {
    final idQ = _productIdQ.trim().toLowerCase();

    return products.where((p) {
      if (idQ.isNotEmpty) {
        final code = p.displayProductId.toLowerCase();
        final rawId = p.id.toLowerCase();
        if (code != idQ && rawId != idQ && !code.contains(idQ)) {
          return false;
        }
      }
      if (_type != 'All' && !ProductCatalog.categoriesMatch(p.category, _type)) {
        return false;
      }
      if (!WeightPresets.matches(p.weightGrams, _weightPreset)) {
        return false;
      }
      if (!matchesAudienceFilter(p, _audienceFilter)) {
        return false;
      }
      if (_bannerTypeFilter != null) {
        final wanted = ProductBannerType.normalize(_bannerTypeFilter);
        final actual = ProductBannerType.normalize(p.bannerType);
        if (wanted != actual) return false;
      }
      return true;
    }).toList();
  }

  void _applyFilters() {
    setState(() {
      _productIdQ = _productIdCtrl.text;
      _type = _draftType;
      _weightPreset = _draftWeightPreset;
      _audienceFilter = _draftAudience;
      _bannerTypeFilter = _draftBannerType;
      _hasApplied = true;
      _filtersExpanded = false;
      _selectedIds.clear();
    });
  }

  void _clearFilters() {
    setState(() {
      _productIdCtrl.clear();
      _draftType = 'All';
      _draftWeightPreset = null;
      _draftAudience = null;
      _draftBannerType = null;
      _productIdQ = '';
      _type = 'All';
      _weightPreset = null;
      _audienceFilter = null;
      _bannerTypeFilter = null;
      _hasApplied = false;
      _filtersExpanded = true;
      _selectMode = false;
      _selectedIds.clear();
    });
  }

  String get _appliedFilterSummary {
    final parts = <String>[];
    if (_productIdQ.trim().isNotEmpty) parts.add('ID: ${_productIdQ.trim()}');
    if (_type != 'All') parts.add(_type);
    if (_weightPreset != null) parts.add(_weightPreset!);
    if (_audienceFilter != null) parts.add(_audienceFilter!);
    if (_bannerTypeFilter != null) parts.add(_bannerTypeFilter!);
    if (parts.isEmpty) return 'All products';
    return parts.join(' · ');
  }

  void _toggleSelectMode() {
    setState(() {
      _selectMode = !_selectMode;
      if (!_selectMode) _selectedIds.clear();
    });
  }

  void _toggleSelected(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _selectAllFiltered(List<ProductModel> products) {
    setState(() {
      _selectedIds
        ..clear()
        ..addAll(products.map((p) => p.id));
    });
  }

  void _selectOversizedFiltered(List<ProductModel> products) {
    setState(() {
      _selectedIds
        ..clear()
        ..addAll(
          products.where(ProductImageRecompressService.looksOversized).map((p) => p.id),
        );
    });
  }

  Future<void> _compressSelected(List<ProductModel> allFiltered) async {
    final selected = allFiltered.where((p) => _selectedIds.contains(p.id)).toList();
    if (selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one product')),
      );
      return;
    }

    final choice = await showDialog<_CompressChoice>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Compress product images'),
        content: Text(
          'Recompress images for ${selected.length} selected product(s) to the '
          'current Firestore size budget (~70 KB catalog / ~90 KB full).\n\n'
          'This updates the product documents in place.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, _CompressChoice.oversizedOnly),
            child: const Text('Oversized only'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, _CompressChoice.forceAll),
            style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
            child: const Text('Compress all selected'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;

    var done = 0;
    var label = '';
    final progress = ValueNotifier<(int, int, String)>((0, selected.length, ''));

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: const Text('Compressing…'),
            content: ValueListenableBuilder<(int, int, String)>(
              valueListenable: progress,
              builder: (_, value, child) {
                final (d, t, name) = value;
                final fraction = t == 0 ? 0.0 : d / t;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LinearProgressIndicator(value: fraction),
                    const SizedBox(height: 12),
                    Text('$d of $t'),
                    if (name.isNotEmpty)
                      Text(name, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ],
                );
              },
            ),
          ),
        );
      },
    );

    ProductImageCompressBatchResult? result;
    Object? error;
    try {
      result = await _recompress.compressProducts(
        products: selected,
        force: choice == _CompressChoice.forceAll,
        oversizedOnly: choice == _CompressChoice.oversizedOnly,
        onProgress: (d, t, name) {
          done = d;
          label = name;
          progress.value = (d, t, name);
        },
      );
    } catch (e) {
      error = e;
    }

    progress.dispose();
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop(); // progress dialog

    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Compress failed: $error')),
      );
      return;
    }

    final batch = result!;
    setState(() {
      _selectedIds.clear();
      _selectMode = false;
    });

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Compress finished'),
        content: Text(
          'Compressed: ${batch.compressed}\n'
          'Skipped: ${batch.skipped}\n'
          'Failed: ${batch.failed}\n'
          'Stored text saved: ~${(batch.bytesSaved / 1024).toStringAsFixed(0)} KB\n\n'
          '${batch.failed > 0 ? 'Failed items:\n${batch.items.where((e) => e.status == ProductImageCompressStatus.failed).take(5).map((e) => '• ${e.displayId}: ${e.message}').join('\n')}' : 'Done $done · last: $label'}',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      onSelected: (_) => onTap(),
      selectedColor: AppColors.deepGold,
      backgroundColor: Colors.white,
      side: BorderSide(
        color: selected ? AppColors.deepGold : AppColors.gold.withValues(alpha: 0.45),
      ),
      labelStyle: TextStyle(
        color: selected ? Colors.white : AppColors.charcoal,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
    );
  }

  Widget _buildFilterFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _productIdCtrl,
          decoration: const InputDecoration(
            labelText: 'Product ID',
            hintText: 'e.g. SJ-1001 (optional)',
            prefixIcon: Icon(Icons.tag),
            isDense: true,
          ),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _applyFilters(),
        ),
        const SizedBox(height: 10),
        InputDecorator(
          decoration: const InputDecoration(
            labelText: 'Type (category)',
            prefixIcon: Icon(Icons.category_outlined),
            isDense: true,
            border: OutlineInputBorder(),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              isExpanded: true,
              isDense: true,
              value: ProductCatalog.categories.contains(_draftType) ? _draftType : 'All',
              items: ProductCatalog.categories
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (v) {
                if (v == null) return;
                setState(() => _draftType = v);
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        _sectionLabel('Weight'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _filterChip(
              label: 'All',
              selected: _draftWeightPreset == null,
              onTap: () => setState(() => _draftWeightPreset = null),
            ),
            for (final choice in WeightPresets.choices)
              _filterChip(
                label: choice.label,
                selected: _draftWeightPreset == choice.id,
                onTap: () => setState(() => _draftWeightPreset = choice.id),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('For'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _filterChip(
              label: 'All',
              selected: _draftAudience == null,
              onTap: () => setState(() => _draftAudience = null),
            ),
            for (final a in ProductAudience.values)
              _filterChip(
                label: a.label,
                selected: _draftAudience == a.code,
                onTap: () => setState(() => _draftAudience = a.code),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Banner type'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _filterChip(
              label: 'All',
              selected: _draftBannerType == null,
              onTap: () => setState(() => _draftBannerType = null),
            ),
            for (final type in ProductBannerType.productChoices)
              _filterChip(
                label: type,
                selected: _draftBannerType == type,
                onTap: () => setState(() => _draftBannerType = type),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildFilterActions() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: _clearFilters,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
            ),
            child: const Text('Clear'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: FilledButton.icon(
            onPressed: _applyFilters,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.deepGold,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(44),
            ),
            icon: const Icon(Icons.search),
            label: const Text('Apply filter'),
          ),
        ),
      ],
    );
  }

  /// Filter card with scrollable fields and sticky Clear / Apply at the bottom.
  /// Parent must give a bounded height (e.g. [Expanded] or [SizedBox]).
  Widget _buildFiltersPanel() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Container(
        decoration: adminPanelDecoration(),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                child: _buildFilterFields(),
              ),
            ),
            Material(
              color: Colors.white.withValues(alpha: 0.95),
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: _buildFilterActions(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectionBar(List<ProductModel> products) {
    final oversizedCount =
        products.where(ProductImageRecompressService.looksOversized).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: adminPanelDecoration(radius: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${_selectedIds.length} selected · $oversizedCount oversized in filter',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton(
                  onPressed: () => _selectAllFiltered(products),
                  child: const Text('Select all'),
                ),
                OutlinedButton(
                  onPressed: () => _selectOversizedFiltered(products),
                  child: const Text('Select oversized'),
                ),
                OutlinedButton(
                  onPressed: () => setState(() => _selectedIds.clear()),
                  child: const Text('Clear selection'),
                ),
                FilledButton.icon(
                  onPressed: _selectedIds.isEmpty ? null : () => _compressSelected(products),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.deepGold),
                  icon: const Icon(Icons.compress, size: 18),
                  label: const Text('Compress'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductList(List<ProductModel> allProducts, NumberFormat currency) {
    final products = _filtered(allProducts);

    return Column(
      children: [
        if (_selectMode) _buildSelectionBar(products),
        if (_hasActiveFilters || allProducts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${products.length} of ${allProducts.length} products',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ),
          ),
        Expanded(
          child: allProducts.isEmpty
              ? const Center(child: Text('No products yet. Add one.'))
              : products.isEmpty
                  ? const Center(child: Text('No products match these filters.'))
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                        12,
                        12,
                        12,
                        _selectMode ? 24 : _fabBottomClearance,
                      ),
                      itemCount: products.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final p = products[index];
                        final selected = _selectedIds.contains(p.id);
                        final oversized = ProductImageRecompressService.looksOversized(p);
                        return Container(
                          decoration: adminPanelDecoration(radius: 12).copyWith(
                            border: Border.all(
                              color: selected
                                  ? AppColors.deepGold
                                  : AppColors.gold.withValues(alpha: 0.5),
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            leading: SizedBox(
                              width: _selectMode ? 96 : 56,
                              child: Row(
                                children: [
                                  if (_selectMode)
                                    Checkbox(
                                      value: selected,
                                      activeColor: AppColors.deepGold,
                                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      visualDensity: VisualDensity.compact,
                                      onChanged: (_) => _toggleSelected(p.id),
                                    ),
                                  SizedBox(
                                    width: 56,
                                    height: 56,
                                    child: ProductImage(imageUrl: p.imageUrl, emoji: p.imageEmoji),
                                  ),
                                ],
                              ),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    p.displayProductId,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (oversized)
                                  Container(
                                    margin: const EdgeInsets.only(left: 6),
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.orange.shade50,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: Colors.orange.shade300),
                                    ),
                                    child: Text(
                                      'LARGE',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.orange.shade800,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            subtitle: Text(
                              '${p.bannerType} · ${p.category} · '
                              '${p.forLabel} · ${p.purityDisplay}\n'
                              '${p.weightGrams}g · Wastage ${p.wastagePercent}% · '
                              'Making ₹${p.makingCharges.toStringAsFixed(0)}\n'
                              'Disc ${p.discountPercent}% · '
                              '${currency.format(p.price)}',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                            isThreeLine: true,
                            trailing: _selectMode
                                ? null
                                : PopupMenuButton<String>(
                                    onSelected: (value) async {
                                      if (value == 'edit') {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => AdminProductFormScreen(product: p),
                                          ),
                                        );
                                      } else if (value == 'compress') {
                                        setState(() {
                                          _selectMode = true;
                                          _selectedIds
                                            ..clear()
                                            ..add(p.id);
                                        });
                                        await _compressSelected([p]);
                                      } else if (value == 'restore') {
                                        try {
                                          await _repo.restoreProduct(p.id);
                                          if (!mounted) return;
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(content: Text('Product restored')),
                                          );
                                        } catch (e) {
                                          if (!mounted) return;
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text('Failed: $e')),
                                          );
                                        }
                                      } else if (value == 'delete') {
                                        final forever = p.isDeleted || _showDeleted;
                                        final ok = forever
                                            ? await showDialog<bool>(
                                                  context: context,
                                                  builder: (ctx) => AlertDialog(
                                                    title: const Text('Delete forever'),
                                                    content: Text(
                                                      'Permanently delete ${p.displayProductId}? This cannot be undone.',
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
                                                        child: const Text('Delete forever'),
                                                      ),
                                                    ],
                                                  ),
                                                )
                                            : await confirmDeleteProductDialog(context, p);
                                        if (ok == true) {
                                          if (forever) {
                                            await _repo.permanentlyDeleteProduct(p.id);
                                          } else {
                                            await _repo.deleteProduct(p.id);
                                          }
                                        }
                                      }
                                    },
                                    itemBuilder: (context) => [
                                      if (!_showDeleted) ...[
                                        const PopupMenuItem(value: 'edit', child: Text('Edit')),
                                        const PopupMenuItem(
                                          value: 'compress',
                                          child: Text('Compress image'),
                                        ),
                                      ],
                                      if (_showDeleted)
                                        const PopupMenuItem(value: 'restore', child: Text('Restore')),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text(
                                          _showDeleted ? 'Delete forever' : 'Delete',
                                        ),
                                      ),
                                    ],
                                  ),
                            onTap: _selectMode
                                ? () => _toggleSelected(p.id)
                                : _showDeleted
                                    ? null
                                    : () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => AdminProductFormScreen(product: p),
                                      ),
                                    );
                                  },
                            onLongPress: _selectMode || _showDeleted
                                ? null
                                : () async {
                                    final ok = await confirmDeleteProductDialog(context, p);
                                    if (ok) {
                                      await _repo.deleteProduct(p.id);
                                    }
                                  },
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Future<void> _clearDeletedProducts() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear all deleted'),
        content: const Text(
          'Permanently delete every soft-deleted product? This cannot be undone.',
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
      final n = await _repo.clearDeletedProducts();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Permanently deleted $n product(s)')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

    return AdminPageScaffold(
      title: _selectMode ? 'Select to compress' : 'Manage Products',
      actions: [
        if (_hasApplied) ...[
          IconButton(
            tooltip: _filtersExpanded ? 'Hide filters' : 'Show filters',
            onPressed: () => setState(() => _filtersExpanded = !_filtersExpanded),
            icon: Icon(_filtersExpanded ? Icons.filter_alt_off : Icons.filter_alt),
          ),
          if (!_showDeleted)
            IconButton(
              tooltip: _selectMode ? 'Exit selection' : 'Compress images',
              onPressed: _toggleSelectMode,
              icon: Icon(_selectMode ? Icons.close : Icons.compress),
            ),
        ],
        if (!_showDeleted) ...[
          IconButton(
            tooltip: 'Bulk edit / delete',
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AdminProductBulkScreen()),
              );
            },
            icon: const Icon(Icons.playlist_add_check_circle_outlined),
          ),
          IconButton(
            tooltip: 'Bulk upload from folder',
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AdminBulkUploadScreen()),
              );
            },
            icon: const Icon(Icons.create_new_folder_outlined),
          ),
        ],
      ],
      floatingActionButton: _selectMode || _showDeleted
          ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AdminProductFormScreen()),
                );
                if (!mounted) return;
                _clearFilters();
              },
              backgroundColor: AppColors.deepGold,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Add product'),
            ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (!_hasApplied) {
            // Keep Clear / Apply above the Add product FAB.
            return Column(
              children: [
                AdminShowDeletedBar(
                  showDeleted: _showDeleted,
                  onChanged: (v) => setState(() {
                    _showDeleted = v;
                    if (v) {
                      _selectMode = false;
                      _selectedIds.clear();
                      _hasApplied = true;
                      _filtersExpanded = false;
                    }
                  }),
                  onClearDeleted: _clearDeletedProducts,
                  clearEnabled: false,
                ),
                Expanded(child: _buildFiltersPanel()),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    'Choose filters (or All) and tap Apply filter to load products.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black54, height: 1.35, fontSize: 13),
                  ),
                ),
                SizedBox(height: _selectMode ? 8 : _fabBottomClearance),
              ],
            );
          }

          final productList = Expanded(
            child: StreamBuilder<List<ProductModel>>(
              stream: _productsStream,
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Could not load products.\n${snap.error}',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return _buildProductList(snap.data!, currency);
              },
            ),
          );

          if (!_filtersExpanded) {
            return Column(
              children: [
                AdminShowDeletedBar(
                  showDeleted: _showDeleted,
                  onChanged: (v) => setState(() {
                    _showDeleted = v;
                    if (v) {
                      _selectMode = false;
                      _selectedIds.clear();
                    }
                  }),
                  onClearDeleted: _clearDeletedProducts,
                  clearEnabled: true,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                  child: Material(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: AppColors.gold.withValues(alpha: 0.45)),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _filtersExpanded = true),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Row(
                          children: [
                            const Icon(Icons.filter_alt, size: 20, color: AppColors.deepGold),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _showDeleted ? 'Deleted products' : _appliedFilterSummary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                            ),
                            TextButton(
                              onPressed: () => setState(() => _filtersExpanded = true),
                              child: const Text('Change'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                productList,
                SizedBox(height: _selectMode ? 8 : _fabBottomClearance),
              ],
            );
          }

          return Column(
            children: [
              AdminShowDeletedBar(
                showDeleted: _showDeleted,
                onChanged: (v) => setState(() {
                  _showDeleted = v;
                  if (v) {
                    _selectMode = false;
                    _selectedIds.clear();
                  }
                }),
                onClearDeleted: _clearDeletedProducts,
                clearEnabled: true,
              ),
              SizedBox(
                height: (constraints.maxHeight * 0.40).clamp(230.0, 340.0),
                child: _buildFiltersPanel(),
              ),
              productList,
              SizedBox(height: _selectMode ? 8 : _fabBottomClearance),
            ],
          );
        },
      ),
    );
  }
}

enum _CompressChoice { oversizedOnly, forceAll }

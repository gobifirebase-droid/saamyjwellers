import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/firestore/firestore_user_message.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/core/widgets/product_image.dart';
import 'package:sj_app/data/models/product_model.dart';
import 'package:sj_app/data/repositories/product_repository.dart';
import 'package:sj_app/data/repositories/banner_repository.dart';
import 'package:sj_app/features/admin/products/admin_bulk_upload_screen.dart';
import 'package:sj_app/features/admin/products/admin_product_bulk_screen.dart';
import 'package:sj_app/features/admin/products/admin_product_form_screen.dart';
import 'package:sj_app/features/admin/products/utils/product_image_recompress.dart';
import 'package:sj_app/features/admin/products/utils/weight_presets.dart';
import 'package:sj_app/features/admin/widgets/admin_show_deleted_bar.dart';

class AdminProductsScreen extends StatefulWidget {
  const AdminProductsScreen({super.key});

  @override
  State<AdminProductsScreen> createState() => _AdminProductsScreenState();
}

class _AdminProductsScreenState extends State<AdminProductsScreen> {
  /// Space so sticky Apply / list content clear the extended FAB.
  static const _fabBottomClearance = 88.0;

  late final ProductRepository _repo;
  late final BannerRepository _bannerRepo;
  final _recompress = ProductImageRecompressService();
  final _productIdCtrl = TextEditingController();
  final _idFromCtrl = TextEditingController();
  final _idToCtrl = TextEditingController();

  /// Draft filter values (edited before Apply).
  String _draftType = 'All';
  String? _draftWeightPreset;
  String? _draftAudience;
  String? _draftBannerType;
  /// null = all, true = buy when offline, false = enquire only
  bool? _draftBuyMode;
  _ProductSort _draftSort = _ProductSort.none;

  /// Applied filter values (used after Apply).
  String _productIdQ = '';
  int? _idFrom;
  int? _idTo;
  String _type = 'All';
  String? _weightPreset;
  String? _audienceFilter;
  String? _bannerTypeFilter;
  bool? _buyModeFilter;
  _ProductSort _sort = _ProductSort.none;

  /// Live banner types for filter chips.
  List<String> _bannerTypeChoices = ProductBannerType.productChoices;

  /// Products load only after the user taps Apply.
  bool _hasApplied = false;

  /// After Apply, filters collapse so the list starts at the top.
  bool _filtersExpanded = true;

  /// Keep the loading cover until the list has painted once after data arrives.
  /// Otherwise the spinner vanishes while ListView + images are still building.
  bool _catalogListReady = false;
  int _catalogLoadGen = 0;
  int? _catalogReadyScheduledGen;

  /// Multi-select mode for image recompress.
  bool _selectMode = false;
  final Set<String> _selectedIds = {};

  bool _showDeleted = false;

  /// Stable stream so StreamBuilder does not resubscribe (and re-parse all
  /// images) on every setState.
  Stream<List<ProductModel>>? _productsStream;
  bool? _streamIncludeDeleted;

  Stream<List<ProductModel>> get _cachedProductsStream {
    if (_productsStream == null || _streamIncludeDeleted != _showDeleted) {
      _streamIncludeDeleted = _showDeleted;
      _productsStream = _repo.watchProducts(includeDeleted: _showDeleted);
    }
    return _productsStream!;
  }

  void _beginCatalogLoad() {
    _catalogListReady = false;
    _catalogLoadGen++;
    _catalogReadyScheduledGen = null;
  }

  void _markCatalogReadyAfterPaint(int gen) {
    if (_catalogReadyScheduledGen == gen) return;
    _catalogReadyScheduledGen = gen;
    // Two frames: first lays out ListView; second lets first tiles paint.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || gen != _catalogLoadGen) return;
        setState(() => _catalogListReady = true);
      });
    });
  }

  Widget _catalogLoading() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text(
            'Loading products…',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: Colors.black54,
            ),
          ),
        ],
      ),
    );
  }

  bool get _hasActiveFilters =>
      _productIdQ.trim().isNotEmpty ||
      _idFrom != null ||
      _idTo != null ||
      _type != 'All' ||
      _weightPreset != null ||
      _audienceFilter != null ||
      _bannerTypeFilter != null ||
      _buyModeFilter != null ||
      _sort != _ProductSort.none;

  @override
  void initState() {
    super.initState();
    _repo = context.read<ProductRepository>();
    _bannerRepo = context.read<BannerRepository>();
    _loadBannerTypes();
  }

  Future<void> _loadBannerTypes() async {
    try {
      final live = await _bannerRepo.fetchDistinctTypes();
      if (!mounted) return;
      setState(() {
        _bannerTypeChoices = ProductBannerType.mergeChoices(
          liveTypes: live,
          includeNormal: true,
          ensureIncluded: _draftBannerType ?? _bannerTypeFilter,
        );
      });
    } catch (_) {
      // Keep built-in defaults.
    }
  }

  @override
  void dispose() {
    _productIdCtrl.dispose();
    _idFromCtrl.dispose();
    _idToCtrl.dispose();
    super.dispose();
  }

  /// Accepts `10`, `000010`, or `SJ-000010`.
  static int? _parseIdBound(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return null;
    final fromCode = ProductRepository.parseProductCodeNum(t);
    if (fromCode != null) return fromCode;
    return int.tryParse(t);
  }

  List<ProductModel> _filtered(List<ProductModel> products) {
    final idQ = _productIdQ.trim().toLowerCase();

    final list = products.where((p) {
      if (idQ.isNotEmpty) {
        final code = p.displayProductId.toLowerCase();
        final rawId = p.id.toLowerCase();
        if (code != idQ && rawId != idQ && !code.contains(idQ)) {
          return false;
        }
      }
      if (_idFrom != null || _idTo != null) {
        final codeNum = ProductRepository.parseProductCodeNum(p.productCode);
        if (codeNum == null) return false;
        if (_idFrom != null && codeNum < _idFrom!) return false;
        if (_idTo != null && codeNum > _idTo!) return false;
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
      if (_buyModeFilter != null &&
          p.allowBuyWhenOffline != _buyModeFilter) {
        return false;
      }
      return true;
    }).toList();

    if (_sort != _ProductSort.none) {
      list.sort((a, b) {
        switch (_sort) {
          case _ProductSort.none:
            return 0;
          case _ProductSort.idAsc:
          case _ProductSort.idDesc:
            final an = ProductRepository.parseProductCodeNum(a.productCode) ?? 0;
            final bn = ProductRepository.parseProductCodeNum(b.productCode) ?? 0;
            final c = an.compareTo(bn);
            return _sort == _ProductSort.idAsc ? c : -c;
          case _ProductSort.weightAsc:
          case _ProductSort.weightDesc:
            final c = a.weightGrams.compareTo(b.weightGrams);
            if (c != 0) {
              return _sort == _ProductSort.weightAsc ? c : -c;
            }
            final an = ProductRepository.parseProductCodeNum(a.productCode) ?? 0;
            final bn = ProductRepository.parseProductCodeNum(b.productCode) ?? 0;
            return an.compareTo(bn);
        }
      });
    }
    return list;
  }

  void _applyFilters() {
    setState(() {
      _productIdQ = _productIdCtrl.text;
      _idFrom = _parseIdBound(_idFromCtrl.text);
      _idTo = _parseIdBound(_idToCtrl.text);
      // Swap if user entered range backwards.
      if (_idFrom != null && _idTo != null && _idFrom! > _idTo!) {
        final tmp = _idFrom;
        _idFrom = _idTo;
        _idTo = tmp;
        _idFromCtrl.text = '$_idFrom';
        _idToCtrl.text = '$_idTo';
      }
      _type = _draftType;
      _weightPreset = _draftWeightPreset;
      _audienceFilter = _draftAudience;
      _bannerTypeFilter = _draftBannerType;
      _buyModeFilter = _draftBuyMode;
      _sort = _draftSort;
      _hasApplied = true;
      _filtersExpanded = false;
      _selectedIds.clear();
      _beginCatalogLoad();
    });
  }

  void _clearFilters() {
    setState(() {
      _productIdCtrl.clear();
      _idFromCtrl.clear();
      _idToCtrl.clear();
      _draftType = 'All';
      _draftWeightPreset = null;
      _draftAudience = null;
      _draftBannerType = null;
      _draftBuyMode = null;
      _draftSort = _ProductSort.none;
      _productIdQ = '';
      _idFrom = null;
      _idTo = null;
      _type = 'All';
      _weightPreset = null;
      _audienceFilter = null;
      _bannerTypeFilter = null;
      _buyModeFilter = null;
      _sort = _ProductSort.none;
      _hasApplied = false;
      _filtersExpanded = true;
      _selectMode = false;
      _selectedIds.clear();
    });
  }

  String get _appliedFilterSummary {
    final parts = <String>[];
    if (_productIdQ.trim().isNotEmpty) parts.add('ID: ${_productIdQ.trim()}');
    if (_idFrom != null || _idTo != null) {
      final from = _idFrom?.toString() ?? '…';
      final to = _idTo?.toString() ?? '…';
      parts.add('ID $from–$to');
    }
    if (_type != 'All') parts.add(_type);
    if (_weightPreset != null) parts.add(_weightPreset!);
    if (_audienceFilter != null) parts.add(_audienceFilter!);
    if (_bannerTypeFilter != null) parts.add(_bannerTypeFilter!);
    if (_buyModeFilter == true) parts.add('Buy');
    if (_buyModeFilter == false) parts.add('Enquire');
    if (_sort != _ProductSort.none) parts.add(_sort.label);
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
            hintText: 'e.g. SJ-000230 (optional)',
            prefixIcon: Icon(Icons.tag),
            isDense: true,
          ),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _applyFilters(),
        ),
        const SizedBox(height: 10),
        _sectionLabel('Product ID range'),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _idFromCtrl,
                decoration: const InputDecoration(
                  labelText: 'From',
                  hintText: '10',
                  isDense: true,
                ),
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text('to'),
            ),
            Expanded(
              child: TextField(
                controller: _idToCtrl,
                decoration: const InputDecoration(
                  labelText: 'To',
                  hintText: '20',
                  isDense: true,
                ),
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _applyFilters(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Use numbers (10–20) or full codes (SJ-000010). Leave blank for no range.',
          style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.5)),
        ),
        const SizedBox(height: 12),
        _sectionLabel('Sort by (optional)'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final sort in _ProductSort.values)
              _filterChip(
                label: sort.label,
                selected: _draftSort == sort,
                onTap: () => setState(() => _draftSort = sort),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Default is no sort (Firestore order). Pick a sort only when you need it.',
          style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.5)),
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
            for (final type in _bannerTypeChoices)
              _filterChip(
                label: type,
                selected: _draftBannerType == type,
                onTap: () => setState(() => _draftBannerType = type),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Buy / Enquire (when store offline)'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _filterChip(
              label: 'All',
              selected: _draftBuyMode == null,
              onTap: () => setState(() => _draftBuyMode = null),
            ),
            _filterChip(
              label: 'Buy',
              selected: _draftBuyMode == true,
              onTap: () => setState(() => _draftBuyMode = true),
            ),
            _filterChip(
              label: 'Enquire',
              selected: _draftBuyMode == false,
              onTap: () => setState(() => _draftBuyMode = false),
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
                                if (p.allowBuyWhenOffline)
                                  Container(
                                    margin: const EdgeInsets.only(left: 6),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.green.shade50,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: Colors.green.shade300,
                                      ),
                                    ),
                                    child: Text(
                                      'BUY',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.green.shade800,
                                      ),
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
                                            SnackBar(content: Text(firestoreUserMessage(e))),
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

    final progress = ValueNotifier<int>(0);
    BuildContext? dialogContext;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        useRootNavigator: true,
        builder: (ctx) {
          dialogContext = ctx;
          return PopScope(
            canPop: false,
            child: AlertDialog(
              content: ValueListenableBuilder<int>(
                valueListenable: progress,
                builder: (_, count, _) {
                  return Row(
                    children: [
                      const SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          count == 0
                              ? 'Deleting permanently…'
                              : 'Deleting in progress…\nDeleted $count so far',
                          style: const TextStyle(height: 1.35),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
    await Future<void>.delayed(Duration.zero);

    try {
      final n = await _repo.clearDeletedProducts(
        onProgress: (count) {
          progress.value = count;
        },
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(content: Text('Permanently deleted $n product(s)')),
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
      progress.dispose();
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
                      _beginCatalogLoad();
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
              stream: _cachedProductsStream,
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
                if (!snap.hasData ||
                    snap.connectionState == ConnectionState.waiting) {
                  return _catalogLoading();
                }

                if (!_catalogListReady) {
                  _markCatalogReadyAfterPaint(_catalogLoadGen);
                }

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildProductList(snap.data!, currency),
                    if (!_catalogListReady)
                      ColoredBox(
                        color: AppColors.cream,
                        child: _catalogLoading(),
                      ),
                  ],
                );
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
                    _beginCatalogLoad();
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
                  _beginCatalogLoad();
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

enum _ProductSort {
  none,
  idAsc,
  idDesc,
  weightAsc,
  weightDesc;

  String get label => switch (this) {
        none => 'No sort',
        idAsc => 'ID ↑',
        idDesc => 'ID ↓',
        weightAsc => 'Weight ↑',
        weightDesc => 'Weight ↓',
      };
}

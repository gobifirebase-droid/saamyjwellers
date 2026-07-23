import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/product_model.dart';
import '../../services/product_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/catalog_product_filters.dart';
import '../../widgets/admin_page_scaffold.dart';
import '../../widgets/product_image.dart';
import 'admin_bulk_upload_screen.dart';
import 'admin_product_bulk_screen.dart';
import 'admin_product_form_screen.dart';

class AdminProductsScreen extends StatefulWidget {
  const AdminProductsScreen({super.key});

  @override
  State<AdminProductsScreen> createState() => _AdminProductsScreenState();
}

class _AdminProductsScreenState extends State<AdminProductsScreen> {
  final _service = ProductService();
  final _productIdCtrl = TextEditingController();
  // Cached once so filter/UI setStates don't tear down and restart the
  // underlying poll/REST-fallback loop before it can finish (see
  // ProductService.watchProducts / CatalogScreen for the full explanation).
  late final Stream<List<ProductModel>> _productsStream =
      _service.watchProducts();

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
      if (_type != 'All' &&
          !ProductService.categoriesMatch(p.category, _type)) {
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
    });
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
      onSelected: (_) => onTap(),
      selectedColor: AppColors.deepGold,
      backgroundColor: Colors.white,
      side: BorderSide(
        color: selected
            ? AppColors.deepGold
            : AppColors.gold.withValues(alpha: 0.45),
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
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildFiltersPanel() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: adminPanelDecoration(),
        child: Column(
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
            const SizedBox(height: 12),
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
                  value: ProductService.categories.contains(_draftType)
                      ? _draftType
                      : 'All',
                  items: ProductService.categories
                      .map(
                        (c) => DropdownMenuItem(
                          value: c,
                          child: Text(c),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _draftType = v);
                  },
                ),
              ),
            ),
            const SizedBox(height: 14),
            _sectionLabel('Weight'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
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
                    onTap: () =>
                        setState(() => _draftWeightPreset = choice.id),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            _sectionLabel('For'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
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
            const SizedBox(height: 14),
            _sectionLabel('Banner type'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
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
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _clearFilters,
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
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductList(
    List<ProductModel> allProducts,
    NumberFormat currency,
  ) {
    final products = _filtered(allProducts);

    return Column(
      children: [
        if (_hasActiveFilters || allProducts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${products.length} of ${allProducts.length} products',
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.black54,
                ),
              ),
            ),
          ),
        Expanded(
          child: allProducts.isEmpty
              ? const Center(child: Text('No products yet. Add one.'))
              : products.isEmpty
                  ? const Center(
                      child: Text('No products match these filters.'),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
                      itemCount: products.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final p = products[index];
                        return Container(
                          decoration: adminPanelDecoration(radius: 12),
                          child: ListTile(
                            leading: SizedBox(
                              width: 56,
                              height: 56,
                              child: ProductImage(
                                imageUrl: p.imageUrl,
                                emoji: p.imageEmoji,
                              ),
                            ),
                            title: Text(
                              p.displayProductId,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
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
                            trailing: PopupMenuButton<String>(
                              onSelected: (value) async {
                                if (value == 'edit') {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => AdminProductFormScreen(
                                        product: p,
                                      ),
                                    ),
                                  );
                                } else if (value == 'delete') {
                                  final ok = await confirmDeleteProductDialog(
                                    context,
                                    p,
                                  );
                                  if (ok) {
                                    await _service.deleteProduct(p.id);
                                  }
                                }
                              },
                              itemBuilder: (context) => const [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Edit'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete'),
                                ),
                              ],
                            ),
                            onLongPress: () async {
                              final ok = await confirmDeleteProductDialog(
                                context,
                                p,
                              );
                              if (ok) {
                                await _service.deleteProduct(p.id);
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

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

    return AdminPageScaffold(
      title: 'Manage Products',
      actions: [
        IconButton(
          tooltip: 'Bulk edit / delete',
          onPressed: () async {
            await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const AdminProductBulkScreen(),
              ),
            );
          },
          icon: const Icon(Icons.playlist_add_check_circle_outlined),
        ),
        IconButton(
          tooltip: 'Bulk upload from folder',
          onPressed: () async {
            await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const AdminBulkUploadScreen(),
              ),
            );
          },
          icon: const Icon(Icons.create_new_folder_outlined),
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const AdminProductFormScreen(),
            ),
          );
          if (!mounted) return;
          _clearFilters();
        },
        backgroundColor: AppColors.deepGold,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add product'),
      ),
      body: Column(
        children: [
          Flexible(
            flex: _hasApplied ? 2 : 3,
            child: SingleChildScrollView(
              child: _buildFiltersPanel(),
            ),
          ),
          Expanded(
            flex: _hasApplied ? 3 : 2,
            child: !_hasApplied
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Choose filters (or All) and tap Apply filter to load products.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black54, height: 1.4),
                      ),
                    ),
                  )
                : StreamBuilder<List<ProductModel>>(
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
          ),
        ],
      ),
    );
  }
}

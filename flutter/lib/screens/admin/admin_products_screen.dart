import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/product_model.dart';
import '../../services/product_service.dart';
import '../../theme/app_theme.dart';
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
  final _weightCtrl = TextEditingController();

  String _productIdQ = '';
  String _weightQ = '';
  String _type = 'All';
  bool _filtersVisible = false;

  bool get _hasActiveFilters =>
      _productIdQ.trim().isNotEmpty ||
      _weightQ.trim().isNotEmpty ||
      _type != 'All';

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _productIdCtrl.dispose();
    _weightCtrl.dispose();
    super.dispose();
  }

  List<ProductModel> _filtered(List<ProductModel> products) {
    final idQ = _productIdQ.trim().toLowerCase();
    final weightTarget = double.tryParse(_weightQ.trim());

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
      if (weightTarget != null) {
        if ((p.weightGrams - weightTarget).abs() > 0.001) {
          return false;
        }
      } else if (_weightQ.trim().isNotEmpty) {
        return false;
      }
      return true;
    }).toList();
  }

  void _clearFilters() {
    setState(() {
      _productIdCtrl.clear();
      _weightCtrl.clear();
      _productIdQ = '';
      _weightQ = '';
      _type = 'All';
    });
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
        IconButton(
          tooltip: _filtersVisible ? 'Hide filters' : 'Show filters',
          onPressed: () => setState(() => _filtersVisible = !_filtersVisible),
          icon: Badge(
            isLabelVisible: _hasActiveFilters,
            child: Icon(
              _filtersVisible ? Icons.filter_alt : Icons.filter_alt_outlined,
            ),
          ),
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
          // Ensure new products are visible (filters may hide them).
          _clearFilters();
        },
        backgroundColor: AppColors.deepGold,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add product'),
      ),
      body: StreamBuilder<List<ProductModel>>(
        stream: _service.watchProducts(),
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
          final allProducts = snap.data!;
          final products = _filtered(allProducts);

          return Column(
            children: [
              if (_filtersVisible)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: adminPanelDecoration(),
                    child: Column(
                      children: [
                        TextField(
                          controller: _productIdCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Product ID',
                            hintText: 'e.g. SJ-1001',
                            prefixIcon: Icon(Icons.tag),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _productIdQ = v),
                        ),
                        const SizedBox(height: 8),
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
                              value: _type,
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
                                setState(() => _type = v);
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _weightCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Weight (grams, exact)',
                            hintText: 'e.g. 8.5',
                            prefixIcon: Icon(Icons.scale_outlined),
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _weightQ = v),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _clearFilters,
                            child: const Text('Clear filters'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_filtersVisible || _hasActiveFilters)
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
                                  title: Text(p.displayProductId),
                                  subtitle: Text(
                                    '${p.bannerType} · ${p.category} · ${p.purityDisplay}\n'
                                    '${p.weightGrams}g · Wastage ${p.wastagePercent}% · '
                                    'Making ₹${p.makingCharges.toStringAsFixed(0)}\n'
                                    'Disc ${p.discountPercent}% · '
                                    '${currency.format(p.price)}',
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  isThreeLine: true,
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: 'Edit',
                                        icon: const Icon(Icons.edit_outlined),
                                        onPressed: () {
                                          Navigator.of(context).push(
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  AdminProductFormScreen(
                                                product: p,
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                      IconButton(
                                        tooltip: 'Delete',
                                        icon: Icon(
                                          Icons.delete_outline,
                                          color: Colors.red.shade700,
                                        ),
                                        onPressed: () async {
                                          final ok =
                                              await confirmDeleteProductDialog(
                                            context,
                                            p,
                                          );
                                          if (ok) {
                                            await _service.deleteProduct(p.id);
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                  onLongPress: () async {
                                    final ok =
                                        await confirmDeleteProductDialog(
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
        },
      ),
    );
  }
}

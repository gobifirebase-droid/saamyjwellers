import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/product_model.dart';
import '../../services/product_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/bulk_folder_images.dart';
import '../../utils/image_picker_helper.dart';
import '../../widgets/admin_page_scaffold.dart';

/// Admin: upload many products from one folder (shared details per image).
class AdminBulkUploadScreen extends StatefulWidget {
  const AdminBulkUploadScreen({super.key});

  @override
  State<AdminBulkUploadScreen> createState() => _AdminBulkUploadScreenState();
}

class _AdminBulkUploadScreenState extends State<AdminBulkUploadScreen> {
  final _formKey = GlobalKey<FormState>();
  final _service = ProductService();
  final _weightCtrl = TextEditingController(text: '80');
  final _wastageCtrl = TextEditingController(text: '9');
  final _discountCtrl = TextEditingController(text: '0');
  final _makingCtrl = TextEditingController(text: '1000');
  final _descPrefixCtrl = TextEditingController();

  String _category = ProductService.adminCategories.first;
  String _forAudience = ProductAudience.both.code;
  String _bannerType = ProductBannerType.normal;
  final String _metal = 'Gold';
  String _purity = ProductPurity.hallmark916;

  List<BulkFolderImage> _images = const [];
  String? _folderLabel;
  bool _picking = false;
  bool _uploading = false;
  int _uploadIndex = 0;
  int _uploadOk = 0;
  int _uploadFail = 0;
  String _uploadStatus = '';

  @override
  void initState() {
    super.initState();
    _applyCategoryDefaults(_category);
  }

  @override
  void dispose() {
    _weightCtrl.dispose();
    _wastageCtrl.dispose();
    _discountCtrl.dispose();
    _makingCtrl.dispose();
    _descPrefixCtrl.dispose();
    super.dispose();
  }

  String get _caratFromPurity => ProductPurity.caratFor(_purity);

  void _applyCategoryDefaults(String category) {
    if (ProductService.categoriesMatch(category, 'Coins')) {
      _purity = ProductPurity.pure24And916;
      _forAudience = ProductAudience.both.code;
      _wastageCtrl.text = '0';
      _makingCtrl.text = '1000';
    } else if (ProductService.categoriesMatch(category, 'Rings')) {
      _purity = ProductPurity.hallmark916;
      _forAudience = ProductAudience.kids.code;
      _wastageCtrl.text = '12';
      _makingCtrl.text = '1000';
    } else if (ProductService.categoriesMatch(category, 'Antique Haram')) {
      _purity = ProductPurity.hallmark916;
      _forAudience = ProductAudience.women.code;
      _wastageCtrl.text = '9';
      _makingCtrl.text = '1000';
      _weightCtrl.text = '80';
    }
    _syncDescPrefix();
  }

  void _syncDescPrefix() {
    final w = _weightCtrl.text.trim();
    final cat = _category;
    if (w.isNotEmpty) {
      _descPrefixCtrl.text = '${w}g $cat';
    } else {
      _descPrefixCtrl.text = cat;
    }
  }

  String _emojiForCategory(String category) {
    if (ProductService.categoriesMatch(category, 'Coins')) return '🪙';
    if (ProductService.categoriesMatch(category, 'Rings')) return '💍';
    if (ProductService.categoriesMatch(category, 'Antique Haram')) return '📿';
    if (ProductService.categoriesMatch(category, 'Necklaces') ||
        ProductService.categoriesMatch(category, 'Chains')) {
      return '📿';
    }
    return '💎';
  }

  Future<void> _pickFolder() async {
    setState(() => _picking = true);
    try {
      final images = await pickBulkProductImages();
      if (!mounted) return;
      setState(() {
        _images = images;
        _folderLabel = images.isEmpty
            ? null
            : '${images.length} image(s) selected';
      });
      if (images.isEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No images found')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _uploadAll() async {
    if (_images.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick a folder with images first')),
      );
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final weight = double.parse(_weightCtrl.text);
    final wastage = double.parse(_wastageCtrl.text);
    final discount = double.parse(_discountCtrl.text);
    final making = double.parse(_makingCtrl.text);
    final prefix = _descPrefixCtrl.text.trim();
    final category = ProductService.normalizeCategory(_category);
    final emoji = _emojiForCategory(category);

    setState(() {
      _uploading = true;
      _uploadIndex = 0;
      _uploadOk = 0;
      _uploadFail = 0;
      _uploadStatus = 'Starting…';
    });

    for (var i = 0; i < _images.length; i++) {
      final img = _images[i];
      if (!mounted) break;
      setState(() {
        _uploadIndex = i + 1;
        _uploadStatus = img.name;
      });

      try {
        final raw = await img.readBytes();
        final compressed = await compressForFirestore(raw);
        final imageUrl = await uploadPickedImage(
          bytes: compressed,
          folder: 'products',
        );
        if (imageUrl == null || imageUrl.isEmpty) {
          throw Exception('Image upload failed');
        }

        final description = bulkProductDescription(
          fileName: img.name,
          prefix: prefix,
        );
        final seedKey = img.name.toLowerCase();

        final id = await _service.createProduct(
          ProductModel(
            id: '',
            description: description,
            category: category,
            forAudience: _forAudience,
            price: 0,
            weightGrams: weight,
            wastagePercent: wastage,
            discountPercent: discount,
            makingCharges: making,
            metal: _metal,
            purity: _purity,
            carat: _caratFromPurity,
            imageUrl: imageUrl,
            fullImageUrl: imageUrl,
            imageEmoji: emoji,
            bannerType: _bannerType,
          ),
        );
        await _service.setProductSeedKey(id, seedKey);
        _uploadOk++;
      } catch (e) {
        _uploadFail++;
        assert(() {
          // ignore: avoid_print
          print('Bulk upload failed for ${img.name}: $e');
          return true;
        }());
      }
    }

    if (!mounted) return;
    setState(() {
      _uploading = false;
      _uploadStatus = '';
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Uploaded $_uploadOk of ${_images.length}'
          '${_uploadFail > 0 ? ' ($_uploadFail failed)' : ''}',
        ),
      ),
    );

    if (_uploadOk > 0 && _uploadFail == 0) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminPageScaffold(
      title: 'Bulk upload',
      body: Stack(
        children: [
          Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              children: [
                Text(
                  'Pick a folder of product images, set shared details once, '
                  'then create one catalog item per image.',
                  style: TextStyle(
                    color: Colors.black.withValues(alpha: 0.6),
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _picking || _uploading ? null : _pickFolder,
                  icon: _picking
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.folder_open_outlined),
                  label: Text(
                    _folderLabel ?? 'Select image folder',
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: AppColors.deepGold,
                    side: const BorderSide(color: AppColors.deepGold),
                  ),
                ),
                if (_images.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${_images.length} images — descriptions use prefix + file name',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.deepGold,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 88,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _images.length,
                      separatorBuilder: (_, i) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final img = _images[index];
                        return _BulkThumbTile(image: img);
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                const Text(
                  'Shared product details',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: ProductService.adminCategories.contains(_category)
                      ? _category
                      : ProductService.adminCategories.first,
                  decoration: const InputDecoration(labelText: 'Category *'),
                  items: ProductService.adminCategories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: _uploading
                      ? null
                      : (v) {
                          if (v == null) return;
                          setState(() {
                            _category = v;
                            _applyCategoryDefaults(v);
                          });
                        },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: ProductAudience.values
                          .map((a) => a.code)
                          .contains(_forAudience)
                      ? _forAudience
                      : ProductAudience.both.code,
                  decoration: const InputDecoration(
                    labelText: 'For',
                    helperText: 'M / W / B / K',
                  ),
                  items: ProductAudience.values
                      .map(
                        (a) => DropdownMenuItem(
                          value: a.code,
                          child: Text(a.label),
                        ),
                      )
                      .toList(),
                  onChanged: _uploading
                      ? null
                      : (v) {
                          if (v == null) return;
                          setState(() => _forAudience = v);
                        },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _weightCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Weight (g) *',
                        ),
                        validator: (v) {
                          final n = double.tryParse(v ?? '');
                          if (n == null || n <= 0) return 'Enter weight';
                          return null;
                        },
                        onChanged: (_) => _syncDescPrefix(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _wastageCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Wastage % *',
                        ),
                        validator: (v) {
                          final n = double.tryParse(v ?? '');
                          if (n == null || n < 0) return 'Enter wastage';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _makingCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Making charges *',
                        ),
                        validator: (v) {
                          final n = double.tryParse(v ?? '');
                          if (n == null || n < 0) return 'Enter making';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _discountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Discount %',
                        ),
                        validator: (v) {
                          final n = double.tryParse(v ?? '');
                          if (n == null || n < 0) return 'Enter discount';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: ProductService.purityOptions.contains(_purity)
                      ? _purity
                      : ProductPurity.hallmark916,
                  decoration: const InputDecoration(labelText: 'Purity *'),
                  items: ProductService.purityOptions
                      .map(
                        (p) => DropdownMenuItem(
                          value: p,
                          child: Text(
                            ProductPurity.displayLabel(p),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _uploading
                      ? null
                      : (v) {
                          if (v == null) return;
                          setState(() => _purity = v);
                        },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: ProductBannerType.productChoices.contains(_bannerType)
                      ? _bannerType
                      : ProductBannerType.normal,
                  decoration: const InputDecoration(labelText: 'Banner type'),
                  items: ProductBannerType.productChoices
                      .map(
                        (b) => DropdownMenuItem(value: b, child: Text(b)),
                      )
                      .toList(),
                  onChanged: _uploading
                      ? null
                      : (v) {
                          if (v == null) return;
                          setState(() => _bannerType = v);
                        },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descPrefixCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Description prefix',
                    helperText:
                        'Each product: prefix + name from file (e.g. rich floral)',
                  ),
                ),
                if (_images.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Preview descriptions',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  ..._images.take(5).map(
                        (img) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '• ${bulkProductDescription(fileName: img.name, prefix: _descPrefixCtrl.text)}',
                            style: const TextStyle(fontSize: 11),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                  if (_images.length > 5)
                    Text(
                      '… and ${_images.length - 5} more',
                      style: const TextStyle(fontSize: 11, color: Colors.black54),
                    ),
                ],
              ],
            ),
          ),
          if (_uploading)
            ColoredBox(
              color: Colors.black.withValues(alpha: 0.45),
              child: Center(
                child: Card(
                  margin: const EdgeInsets.all(24),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Uploading $_uploadIndex / ${_images.length}',
                          style: GoogleFonts.cinzel(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 12),
                        LinearProgressIndicator(
                          value: _images.isEmpty
                              ? null
                              : _uploadIndex / _images.length,
                          color: AppColors.deepGold,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _uploadStatus,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _uploading || _images.isEmpty ? null : _uploadAll,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.deepGold,
              minimumSize: const Size.fromHeight(50),
            ),
            child: Text(
              _uploading
                  ? 'Uploading…'
                  : 'Upload ${_images.length} product(s)',
              style: GoogleFonts.cinzel(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }
}

class _BulkThumbTile extends StatefulWidget {
  const _BulkThumbTile({required this.image});

  final BulkFolderImage image;

  @override
  State<_BulkThumbTile> createState() => _BulkThumbTileState();
}

class _BulkThumbTileState extends State<_BulkThumbTile> {
  Uint8List? _bytes;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await widget.image.readBytes();
      if (!mounted) return;
      setState(() => _bytes = b);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 72,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: _bytes != null
          ? Image.memory(_bytes!, fit: BoxFit.cover, width: 72, height: 88)
          : Center(
              child: _error != null
                  ? const Icon(Icons.broken_image_outlined, size: 20)
                  : const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
            ),
    );
  }
}

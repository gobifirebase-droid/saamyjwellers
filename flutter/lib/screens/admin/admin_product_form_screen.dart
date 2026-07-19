import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/product_model.dart';
import '../../services/product_service.dart';
import '../../utils/image_picker_helper.dart';
import '../../widgets/product_image.dart';

class AdminProductFormScreen extends StatefulWidget {
  const AdminProductFormScreen({super.key, this.product});

  final ProductModel? product;

  @override
  State<AdminProductFormScreen> createState() => _AdminProductFormScreenState();
}

class _AdminProductFormScreenState extends State<AdminProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();
  final _wastageCtrl = TextEditingController();
  final _discountCtrl = TextEditingController();
  final _makingCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _service = ProductService();

  String _category = ProductService.adminCategories.first;
  String _forAudience = ProductAudience.both.code;
  String _metal = 'Gold';
  String _purity = '22K';
  String _imageUrl = '';
  Uint8List? _pendingBytes;
  bool _saving = false;
  bool _autoPrice = true;

  bool get _isEdit => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    if (p != null) {
      _codeCtrl.text = p.productCode;
      _descCtrl.text = p.description;
      _weightCtrl.text = p.weightGrams.toString();
      _wastageCtrl.text = p.wastagePercent.toString();
      _discountCtrl.text = p.discountPercent.toString();
      _makingCtrl.text = p.makingCharges.toStringAsFixed(0);
      _priceCtrl.text = p.price.toStringAsFixed(0);
      _category = p.category;
      _forAudience = ProductAudience.fromCode(p.forAudience).code;
      _metal = p.metal;
      _purity = p.purity;
      _imageUrl = p.imageUrl;
      _autoPrice = false;
    } else {
      _wastageCtrl.text = '8';
      _discountCtrl.text = '0';
      _makingCtrl.text = '500';
      _codeCtrl.text =
          'SJ-${DateTime.now().millisecondsSinceEpoch % 100000}';
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _descCtrl.dispose();
    _weightCtrl.dispose();
    _wastageCtrl.dispose();
    _discountCtrl.dispose();
    _makingCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final bytes = await pickImageBytes(context);
    if (bytes == null) return;
    setState(() => _pendingBytes = bytes);
  }

  Future<void> _recalcPrice() async {
    if (!_autoPrice) return;
    final weight = double.tryParse(_weightCtrl.text) ?? 0;
    final wastage = double.tryParse(_wastageCtrl.text) ?? 0;
    final making = double.tryParse(_makingCtrl.text) ?? 0;
    final rates = await _service.getRates();
    final price = rates.estimatePrice(
      weightGrams: weight,
      wastagePercent: wastage,
      metal: _metal,
      purity: _purity,
      makingCharges: making,
    );
    if (!mounted) return;
    setState(() => _priceCtrl.text = price.toStringAsFixed(0));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    try {
      var imageUrl = _imageUrl;
      if (_pendingBytes != null) {
        imageUrl = await uploadPickedImage(
              bytes: _pendingBytes!,
              folder: 'products',
            ) ??
            imageUrl;
      }

      final product = ProductModel(
        id: widget.product?.id ?? '',
        productCode: _codeCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        category: _category,
        forAudience: _forAudience,
        price: double.parse(_priceCtrl.text),
        weightGrams: double.parse(_weightCtrl.text),
        wastagePercent: double.parse(_wastageCtrl.text),
        discountPercent: double.parse(_discountCtrl.text),
        makingCharges: double.parse(_makingCtrl.text),
        metal: _metal,
        purity: _purity,
        imageUrl: imageUrl,
        imageEmoji: widget.product?.imageEmoji ?? '💎',
      );

      if (_isEdit) {
        await _service.updateProduct(product);
      } else {
        await _service.createProduct(product);
      }

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEdit ? 'Product updated' : 'Product added'),
        ),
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

  Future<void> _delete() async {
    final id = widget.product?.id;
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete product?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _service.deleteProduct(id);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit product' : 'Add product'),
        actions: [
          if (_isEdit)
            IconButton(
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              AspectRatio(
                aspectRatio: 16 / 10,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: _pendingBytes != null
                      ? Image.memory(_pendingBytes!, fit: BoxFit.cover)
                      : ProductImage(imageUrl: _imageUrl),
                ),
              ),
              const SizedBox(height: 12),
              if (isMobileDevice)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickImage,
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Gallery'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _pickImage,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('Add image'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                      ),
                    ),
                  ],
                )
              else
                ElevatedButton.icon(
                  onPressed: _pickImage,
                  icon: const Icon(Icons.folder_open_outlined),
                  label: const Text('Choose image from folders'),
                ),
              const SizedBox(height: 6),
              Text(
                isMobileDevice
                    ? 'On phone: pick from gallery or camera'
                    : 'On laptop: browse folders and select an image file',
                style: const TextStyle(color: Colors.black54, fontSize: 12),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _codeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Product ID',
                  hintText: 'e.g. SJ-1001',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: ProductService.adminCategories
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _forAudience,
                decoration: const InputDecoration(
                  labelText: 'For',
                  helperText: 'M = Men, W = Women, B = Both',
                ),
                items: ProductAudience.values
                    .map(
                      (a) => DropdownMenuItem(
                        value: a.code,
                        child: Text('${a.label} (${a.code})'),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _forAudience = v);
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
                        labelText: 'Weight (grams)',
                      ),
                      onChanged: (_) => _recalcPrice(),
                      validator: (v) {
                        final n = double.tryParse(v ?? '');
                        if (n == null || n <= 0) return 'Enter weight';
                        return null;
                      },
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
                        labelText: 'Wastage %',
                      ),
                      onChanged: (_) => _recalcPrice(),
                      validator: (v) {
                        final n = double.tryParse(v ?? '');
                        if (n == null || n < 0) return 'Enter wastage %';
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
                      controller: _discountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Discount %',
                      ),
                      validator: (v) {
                        final n = double.tryParse(v ?? '');
                        if (n == null || n < 0 || n > 100) {
                          return 'Enter 0–100';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _makingCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Making charges (₹)',
                      ),
                      onChanged: (_) => _recalcPrice(),
                      validator: (v) {
                        final n = double.tryParse(v ?? '');
                        if (n == null || n < 0) return 'Enter making charges';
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
                    child: DropdownButtonFormField<String>(
                      initialValue: _metal,
                      decoration: const InputDecoration(labelText: 'Metal'),
                      items: const [
                        DropdownMenuItem(value: 'Gold', child: Text('Gold')),
                        DropdownMenuItem(
                          value: 'Silver',
                          child: Text('Silver'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => _metal = v);
                        _recalcPrice();
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _purity,
                      decoration: const InputDecoration(labelText: 'Purity'),
                      items: const [
                        DropdownMenuItem(value: '22K', child: Text('22K')),
                        DropdownMenuItem(value: '18K', child: Text('18K')),
                        DropdownMenuItem(value: '925', child: Text('925')),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => _purity = v);
                        _recalcPrice();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto price from live rate formula'),
                subtitle: const Text(
                  '(rate × wt) + wastage% of (rate × wt) + making',
                ),
                value: _autoPrice,
                onChanged: (v) {
                  setState(() => _autoPrice = v);
                  if (v) _recalcPrice();
                },
              ),
              TextFormField(
                controller: _priceCtrl,
                enabled: !_autoPrice,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Price (${currency.currencySymbol})',
                ),
                validator: (v) {
                  final n = double.tryParse(v ?? '');
                  if (n == null || n <= 0) return 'Enter price';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_isEdit ? 'Update product' : 'Save product'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

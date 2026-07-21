import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/banner_model.dart';
import '../../models/product_model.dart';
import '../../services/banner_service.dart';
import '../../utils/image_picker_helper.dart';
import '../../widgets/admin_page_scaffold.dart';
import '../../widgets/product_image.dart';

class AdminBannerFormScreen extends StatefulWidget {
  const AdminBannerFormScreen({super.key, this.banner});

  final BannerModel? banner;

  @override
  State<AdminBannerFormScreen> createState() => _AdminBannerFormScreenState();
}

class _AdminBannerFormScreenState extends State<AdminBannerFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _subtitleCtrl = TextEditingController();
  final _emojiCtrl = TextEditingController();
  final _sortCtrl = TextEditingController();
  final _service = BannerService();

  String _bannerType = ProductBannerType.bestSellers;
  String _colorHex = '#6B1E2A';
  String _imageUrl = '';
  bool _active = true;
  Uint8List? _pendingBytes;
  bool _saving = false;

  bool get _isEdit => widget.banner != null;

  static const _colors = {
    'Burgundy': '#6B1E2A',
    'Deep Wine': '#4A1219',
    'Brown Gold': '#8B4513',
    'Festive Red': '#9B1B30',
    'Royal Blue': '#1E3A5F',
  };

  @override
  void initState() {
    super.initState();
    final b = widget.banner;
    if (b != null) {
      _titleCtrl.text = b.title;
      _subtitleCtrl.text = b.subtitle;
      _bannerType = ProductBannerType.normalize(
        b.type,
        fallback: ProductBannerType.bestSellers,
      );
      if (!ProductBannerType.bannerChoices.contains(_bannerType)) {
        _bannerType = ProductBannerType.bestSellers;
      }
      _emojiCtrl.text = b.emoji;
      _sortCtrl.text = b.sortOrder.toString();
      _colorHex = b.colorHex;
      _imageUrl = b.imageUrl;
      _active = b.active;
    } else {
      _emojiCtrl.text = '✨';
      _sortCtrl.text = '1';
      _bannerType = ProductBannerType.bestSellers;
      _titleCtrl.text = ProductBannerType.bestSellers;
      _subtitleCtrl.text = 'Customer favourites from Saamy Jewellers';
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _emojiCtrl.dispose();
    _sortCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final bytes = await pickImageBytes(context);
    if (bytes == null) return;
    setState(() => _pendingBytes = bytes);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      var imageUrl = _imageUrl;
      if (_pendingBytes != null) {
        imageUrl = await uploadPickedImage(
              bytes: _pendingBytes!,
              folder: 'banners',
            ) ??
            imageUrl;
      }

      final banner = BannerModel(
        id: widget.banner?.id ?? '',
        title: _titleCtrl.text.trim(),
        subtitle: _subtitleCtrl.text.trim(),
        type: _bannerType,
        imageUrl: imageUrl,
        emoji: _emojiCtrl.text.trim().isEmpty ? '✨' : _emojiCtrl.text.trim(),
        colorHex: _colorHex,
        sortOrder: int.tryParse(_sortCtrl.text) ?? 0,
        active: _active,
      );

      if (_isEdit) {
        await _service.updateBanner(banner);
      } else {
        await _service.createBanner(banner);
      }

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_isEdit ? 'Banner updated' : 'Banner added')),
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
    final id = widget.banner?.id;
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete banner?'),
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
    await _service.deleteBanner(id);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AdminPageScaffold(
      title: _isEdit ? 'Edit banner' : 'Add banner',
      actions: [
        if (_isEdit)
          IconButton(
            onPressed: _delete,
            icon: const Icon(Icons.delete_outline),
          ),
      ],
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              AspectRatio(
                aspectRatio: 16 / 7,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: _pendingBytes != null
                      ? Image.memory(_pendingBytes!, fit: BoxFit.cover)
                      : _imageUrl.isNotEmpty
                          ? AppStoredImage(
                              imageData: _imageUrl,
                              fit: BoxFit.cover,
                            )
                          : ColoredBox(
                              color: Color(ColorValue.parse(_colorHex).value),
                              child: Center(
                                child: Text(
                                  _emojiCtrl.text.isEmpty
                                      ? '✨'
                                      : _emojiCtrl.text,
                                  style: const TextStyle(fontSize: 40),
                                ),
                              ),
                            ),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _pickImage,
                icon: Icon(
                  isMobileDevice
                      ? Icons.photo_library_outlined
                      : Icons.folder_open_outlined,
                ),
                label: Text(
                  isMobileDevice
                      ? 'Add image from gallery'
                      : 'Choose image from folders',
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: ValueKey('banner-type-$_bannerType'),
                initialValue: ProductBannerType.bannerChoices.contains(_bannerType)
                    ? _bannerType
                    : ProductBannerType.bestSellers,
                decoration: const InputDecoration(
                  labelText: 'Banner type',
                  helperText:
                      'Must match product Banner type to show related products',
                ),
                items: ProductBannerType.bannerChoices
                    .map(
                      (t) => DropdownMenuItem(value: t, child: Text(t)),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _bannerType = v;
                    if (_titleCtrl.text.trim().isEmpty ||
                        ProductBannerType.bannerChoices
                            .contains(_titleCtrl.text.trim())) {
                      _titleCtrl.text = v;
                    }
                  });
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'Title'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _subtitleCtrl,
                decoration: const InputDecoration(labelText: 'Subtitle'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _emojiCtrl,
                      decoration: const InputDecoration(labelText: 'Emoji'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _sortCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Sort order'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _colorHex,
                decoration: const InputDecoration(labelText: 'Banner color'),
                items: _colors.entries
                    .map(
                      (e) => DropdownMenuItem(
                        value: e.value,
                        child: Text(e.key),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _colorHex = v);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active on home page'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_isEdit ? 'Update banner' : 'Save banner'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

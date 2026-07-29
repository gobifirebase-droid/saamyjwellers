import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/core/widgets/product_image.dart';
import 'package:sj_app/data/models/banner_model.dart';
import 'package:sj_app/data/models/product_model.dart';
import 'package:sj_app/data/repositories/banner_repository.dart';
import 'package:sj_app/features/admin/products/utils/image_upload_helper.dart';

class AdminBannerFormScreen extends StatefulWidget {
  const AdminBannerFormScreen({super.key, this.banner});

  final BannerModel? banner;

  @override
  State<AdminBannerFormScreen> createState() => _AdminBannerFormScreenState();
}

class _AdminBannerFormScreenState extends State<AdminBannerFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _typeCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _subtitleCtrl = TextEditingController();
  final _emojiCtrl = TextEditingController();
  final _sortCtrl = TextEditingController();
  late final BannerRepository _repo;

  String _colorHex = '#6B1E2A';
  String _imageUrl = '';
  bool _active = true;
  Uint8List? _pendingBytes;
  bool _saving = false;
  List<String> _knownTypes = ProductBannerType.bannerChoices;
  String? _lastSyncedTitleFromType;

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
    _repo = context.read<BannerRepository>();
    final b = widget.banner;
    if (b != null) {
      final type = ProductBannerType.normalize(
        b.type,
        fallback: ProductBannerType.bestSellers,
      );
      _typeCtrl.text = type;
      _titleCtrl.text = b.title;
      _subtitleCtrl.text = b.subtitle;
      _emojiCtrl.text = b.emoji;
      _sortCtrl.text = b.sortOrder.toString();
      _colorHex = b.colorHex;
      _imageUrl = b.imageUrl;
      _active = b.active;
      _lastSyncedTitleFromType = type;
    } else {
      _emojiCtrl.text = '✨';
      _sortCtrl.text = '1';
      _typeCtrl.text = '';
    }
    _loadKnownTypes();
  }

  Future<void> _loadKnownTypes() async {
    try {
      final live = await _repo.fetchDistinctTypes();
      if (!mounted) return;
      setState(() {
        _knownTypes = ProductBannerType.mergeChoices(
          liveTypes: live,
          includeNormal: false,
        );
      });
    } catch (_) {
      // Keep built-in defaults.
    }
  }

  @override
  void dispose() {
    _typeCtrl.dispose();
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

  void _maybeSyncTitleFromType(String type) {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty ||
        title == _lastSyncedTitleFromType ||
        _knownTypes.any((t) => ProductBannerType.typeKey(t) == ProductBannerType.typeKey(title))) {
      _titleCtrl.text = type;
      _lastSyncedTitleFromType = type;
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final type = ProductBannerType.normalize(_typeCtrl.text.trim(), fallback: '');
    if (type.isEmpty || ProductBannerType.isNormal(type)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a banner type (not Normal)')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final taken = await _repo.isTypeTaken(
        type,
        excludingBannerId: widget.banner?.id,
      );
      if (taken) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Banner type "$type" already exists. Use a different type.',
            ),
          ),
        );
        return;
      }

      var imageUrl = _imageUrl;
      if (_pendingBytes != null) {
        // Firestore docs ~1MB; raw PNGs are often 2MB+. Compress first.
        final compressed = await compressForFirestore(
          _pendingBytes!,
          maxBytes: 100 * 1024,
          maxSide: 960,
        );
        imageUrl = await uploadPickedImage(bytes: compressed) ?? imageUrl;
      }

      final banner = BannerModel(
        id: widget.banner?.id ?? '',
        title: _titleCtrl.text.trim(),
        subtitle: _subtitleCtrl.text.trim(),
        type: type,
        imageUrl: imageUrl,
        emoji: _emojiCtrl.text.trim().isEmpty ? '✨' : _emojiCtrl.text.trim(),
        colorHex: _colorHex,
        sortOrder: int.tryParse(_sortCtrl.text) ?? 0,
        active: _active,
      );

      if (_isEdit) {
        await _repo.updateBanner(banner);
      } else {
        await _repo.createBanner(banner);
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
        content: const Text(
          'Products tagged with this type keep their tag. '
          'They stay in the catalog but won’t open from a home banner until you add this type again.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await _repo.deleteBanner(id);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AdminPageScaffold(
      title: _isEdit ? 'Edit banner' : 'Add banner',
      actions: [
        if (_isEdit) IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline)),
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
                          ? AppStoredImage(imageData: _imageUrl, fit: BoxFit.cover)
                          : ColoredBox(
                              color: Color(ColorValue.parse(_colorHex).value),
                              child: Center(
                                child: Text(
                                  _emojiCtrl.text.isEmpty ? '✨' : _emojiCtrl.text,
                                  style: const TextStyle(fontSize: 40),
                                ),
                              ),
                            ),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _pickImage,
                icon: Icon(isMobileDevice ? Icons.photo_library_outlined : Icons.folder_open_outlined),
                label: Text(isMobileDevice ? 'Add image from gallery' : 'Choose image from folders'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _typeCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Banner type *',
                  helperText:
                      'Free text (e.g. Men Collection). Must be unique. Tag products with the same type.',
                ),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.isEmpty) return 'Required';
                  if (ProductBannerType.isNormal(t)) {
                    return 'Use a collection name, not Normal';
                  }
                  return null;
                },
                onChanged: (v) {
                  final trimmed = v.trim();
                  if (trimmed.isNotEmpty) {
                    _maybeSyncTitleFromType(
                      ProductBannerType.normalize(trimmed, fallback: trimmed),
                    );
                  }
                },
              ),
              if (_knownTypes.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Type suggestions (each type can only have one banner)',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final t in _knownTypes)
                      ActionChip(
                        label: Text(t, style: const TextStyle(fontSize: 12)),
                        onPressed: () {
                          setState(() {
                            _typeCtrl.text = t;
                            _maybeSyncTitleFromType(t);
                          });
                        },
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'Title'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _subtitleCtrl,
                decoration: const InputDecoration(labelText: 'Subtitle'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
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
                initialValue: _colors.values.contains(_colorHex) ? _colorHex : _colors.values.first,
                decoration: const InputDecoration(labelText: 'Banner color'),
                items: _colors.entries
                    .map((e) => DropdownMenuItem(value: e.value, child: Text(e.key)))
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

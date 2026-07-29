import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/admin_page_scaffold.dart';
import 'package:sj_app/core/widgets/product_image.dart';
import 'package:sj_app/data/models/product_model.dart';
import 'package:sj_app/data/repositories/product_repository.dart';
import 'package:sj_app/data/repositories/rate_repository.dart';
import 'package:sj_app/features/admin/banners/banner_type_dropdown.dart';
import 'package:sj_app/features/admin/products/product_image_crop_screen.dart';
import 'package:sj_app/features/admin/products/utils/image_upload_helper.dart';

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
  late final ProductRepository _productRepo;
  late final RateRepository _rateRepo;

  String _category = ProductCatalog.adminCategories.first;
  String _forAudience = ProductAudience.both.code;
  String _bannerType = ProductBannerType.normal;
  String _metal = 'Gold';
  String _purity = ProductPurity.hallmark916;
  String _imageUrl = '';
  bool _allowBuyWhenOffline = false;
  String _fullImageUrl = '';
  Uint8List? _pendingBytes;
  Uint8List? _fullImageBytes;
  ImageUploadMode? _imageMode;
  bool _processingImage = false;
  String _processingLabel = 'Preparing photo…';
  bool _saving = false;
  String _progressTitle = '';
  bool _progressDialogOpen = false;
  Future<void>? _progressDialogFuture;
  final ValueNotifier<String> _progressTitleNotifier = ValueNotifier<String>('');
  final ValueNotifier<String> _progressSubtitleNotifier = ValueNotifier<String>('');
  bool _autoPrice = true;
  double _liveRatePerGram = 0;
  MetalRates? _lastRates;
  bool _enhanceCancelled = false;

  bool get _isEdit => widget.product != null;

  bool get _isCoinCategory => ProductCatalog.categoriesMatch(_category, 'Coins');

  String get _caratFromPurity => ProductPurity.caratFor(_purity);

  @override
  void initState() {
    super.initState();
    _productRepo = context.read<ProductRepository>();
    _rateRepo = context.read<RateRepository>();
    final p = widget.product;
    if (p != null) {
      _codeCtrl.text = p.productCode;
      _descCtrl.text = p.description;
      _weightCtrl.text = p.weightGrams.toString();
      _wastageCtrl.text = p.wastagePercent.toString();
      _discountCtrl.text = p.discountPercent.toString();
      _makingCtrl.text = p.makingCharges.toStringAsFixed(0);
      _priceCtrl.text = p.price.toStringAsFixed(0);
      _category = ProductModel.normalizeCategory(p.category);
      _forAudience = ProductAudience.fromCode(p.forAudience).code;
      _bannerType = ProductBannerType.normalize(p.bannerType);
      _metal = p.metal;
      _allowBuyWhenOffline = p.allowBuyWhenOffline;
      _purity = ProductPurity.normalize(p.purity, fallbackCarat: p.carat);
      _imageUrl = p.imageUrl;
      _fullImageUrl = p.fullImageUrl;
    } else {
      _wastageCtrl.text = '12';
      _discountCtrl.text = '0';
      _makingCtrl.text = '1000';
      _purity = ProductPurity.hallmark916;
      _codeCtrl.text = 'Generating…';
      _loadUniqueProductCode();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _recalcPrice());
  }

  Future<void> _loadUniqueProductCode() async {
    try {
      final code = await _productRepo.peekNextProductCode();
      if (!mounted || _isEdit) return;
      setState(() => _codeCtrl.text = code);
    } catch (_) {
      if (!mounted || _isEdit) return;
      setState(() => _codeCtrl.text = ProductRepository.formatProductCode(1));
    }
  }

  @override
  void dispose() {
    // Avoid disposing notifiers while the progress dialog still holds listeners.
    if (!_progressDialogOpen) {
      _progressTitleNotifier.dispose();
      _progressSubtitleNotifier.dispose();
    }
    _codeCtrl.dispose();
    _descCtrl.dispose();
    _weightCtrl.dispose();
    _wastageCtrl.dispose();
    _discountCtrl.dispose();
    _makingCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  Future<void> _yieldForUi() async {
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 16));
  }

  void _showProgress({
    required String title,
    required String subtitle,
    bool allowCancel = false,
  }) {
    _progressTitle = title;
    _progressTitleNotifier.value = title;
    _progressSubtitleNotifier.value = subtitle;
    if (_progressDialogOpen) return;
    _progressDialogOpen = true;
    _progressDialogFuture = showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (ctx) {
        return PopScope(
          canPop: false,
          child: AlertDialog(
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                const CircularProgressIndicator(),
                const SizedBox(height: 20),
                ValueListenableBuilder<String>(
                  valueListenable: _progressTitleNotifier,
                  builder: (_, title, child) => Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
                const SizedBox(height: 8),
                ValueListenableBuilder<String>(
                  valueListenable: _progressSubtitleNotifier,
                  builder: (_, subtitle, child) => Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black.withValues(alpha: 0.55), fontSize: 13),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
            actions: allowCancel
                ? [
                    TextButton(
                      onPressed: () {
                        _enhanceCancelled = true;
                        Navigator.of(ctx).pop();
                        if (!mounted) return;
                        setState(() => _processingImage = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Enhance cancelled')),
                        );
                      },
                      child: const Text('Cancel'),
                    ),
                  ]
                : null,
          ),
        );
      },
    ).whenComplete(() {
      _progressDialogOpen = false;
      _progressDialogFuture = null;
    });
  }

  void _updateProgress({String? title, String? subtitle}) {
    if (title != null) {
      _progressTitle = title;
      _progressTitleNotifier.value = title;
    }
    if (subtitle != null) {
      _progressSubtitleNotifier.value = subtitle;
    }
  }

  Future<void> _dismissProgress() async {
    if (!_progressDialogOpen && _progressDialogFuture == null) return;

    // Let a just-scheduled showDialog push its route before we pop.
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 16));

    if (mounted && _progressDialogOpen) {
      final nav = Navigator.of(context, rootNavigator: true);
      if (nav.canPop()) {
        nav.pop();
      }
    }

    final pending = _progressDialogFuture;
    if (pending != null) {
      try {
        await pending.timeout(const Duration(seconds: 2));
      } catch (_) {
        // Dialog already gone or stuck; continue so the form can close.
      }
    }
  }

  Future<void> _pickImage() async {
    try {
      final raw = await pickImageBytes(context);
      if (raw == null || !mounted) return;

      final mode = await chooseImageUploadMode(context);
      if (mode == null || !mounted) return;

      final isEnhance = mode == ImageUploadMode.enhance;
      _enhanceCancelled = false;
      setState(() {
        _processingImage = true;
        _processingLabel = isEnhance ? 'Enhance in progress…' : 'Normal mode in progress…';
      });

      await _yieldForUi();
      if (!mounted || _enhanceCancelled) return;

      _showProgress(
        title: isEnhance ? 'Enhance in progress…' : 'Normal mode in progress…',
        subtitle: isEnhance
            ? 'Resizing jewel to fit the product box (no trimming). Compress only if needed…'
            : 'Resizing and compressing your photo. Please wait.',
        allowCancel: isEnhance,
      );
      await _yieldForUi();
      if (!mounted || _enhanceCancelled) return;

      final processed = await processProductImage(
        raw,
        mode,
        fullLength: ProductCatalog.isFullLengthCategory(_category),
      );
      await _dismissProgress();
      if (!mounted || _enhanceCancelled) {
        if (mounted) setState(() => _processingImage = false);
        return;
      }
      setState(() {
        _pendingBytes = processed;
        _fullImageBytes = null;
        _imageMode = mode;
        _processingImage = false;
      });

      await _openCropper();
    } on EnhanceCancelledException {
      if (!mounted) return;
      await _dismissProgress();
      if (!mounted) return;
      setState(() => _processingImage = false);
    } on UnsupportedImageFormatException catch (e) {
      if (!mounted) return;
      await _dismissProgress();
      if (!mounted) return;
      setState(() => _processingImage = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: Colors.red.shade700),
      );
    } catch (e) {
      if (!mounted) return;
      await _dismissProgress();
      if (!mounted) return;
      setState(() => _processingImage = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Future<void> _openCropper() async {
    final source = _pendingBytes;
    if (source == null || !mounted) return;

    final fullBeforeCrop = Uint8List.fromList(source);

    final cropped = await openProductImageCropper(
      context,
      imageBytes: source,
      aspectRatio: ProductCatalog.imageBoxAspectRatio(_category),
    );
    if (!mounted || cropped == null) return;

    setState(() {
      _processingImage = true;
      _processingLabel = 'Preparing catalog photo…';
    });
    _showProgress(
      title: 'Preparing images…',
      subtitle: 'Compressing catalog photo for upload.',
    );
    await _yieldForUi();

    try {
      final ready = await compressForFirestore(cropped);
      if (!mounted) return;
      _updateProgress(
        title: 'Preparing full photo…',
        subtitle: 'Compressing hover / full-view image.',
      );
      await _yieldForUi();
      final fullReady = await compressFullPreviewForFirestore(fullBeforeCrop);
      if (!mounted) return;
      await _dismissProgress();
      if (!mounted) return;
      setState(() {
        _pendingBytes = ready;
        _fullImageBytes = fullReady;
        _processingImage = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Image ready for save')),
      );
    } catch (e) {
      await _dismissProgress();
      if (!mounted) return;
      setState(() {
        _fullImageBytes = fullBeforeCrop;
        _pendingBytes = cropped;
        _processingImage = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Future<void> _recalcPrice() async {
    final weight = double.tryParse(_weightCtrl.text) ?? 0;
    final wastage = double.tryParse(_wastageCtrl.text) ?? 0;
    final making = double.tryParse(_makingCtrl.text) ?? 0;
    try {
      final rates = await _rateRepo.getRates();
      final rate = rates.rateFor(metal: _metal, carat: _caratFromPurity, purity: _purity);
      final price = rates.estimatePrice(
        weightGrams: weight,
        wastagePercent: wastage,
        metal: _metal,
        carat: _caratFromPurity,
        purity: _purity,
        makingCharges: making,
      );
      if (!mounted) return;
      setState(() {
        _lastRates = rates;
        _liveRatePerGram = rate;
        if (_autoPrice) {
          _priceCtrl.text = price.toStringAsFixed(0);
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _lastRates = null;
        _liveRatePerGram = 0;
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    final hasNewCatalog = _pendingBytes != null;
    final hasNewFull = _fullImageBytes != null;
    final imagesChanging = hasNewCatalog || hasNewFull;
    // Text-only edits are fast; a progress dialog often races and sticks.
    final useProgress = imagesChanging || !_isEdit;

    if (useProgress) {
      _showProgress(title: 'Saving product…', subtitle: 'Preparing product details.');
      await _yieldForUi();
    }

    try {
      var imageUrl = _imageUrl;
      var fullImageUrl = _fullImageUrl;

      if (hasNewCatalog) {
        _updateProgress(
          title: 'Uploading catalog image…',
          subtitle: 'Encoding and storing the product card photo.',
        );
        await _yieldForUi();
        final bytes = await compressForFirestore(_pendingBytes!);
        _updateProgress(title: 'Uploading catalog image…', subtitle: 'Writing catalog photo…');
        await _yieldForUi();
        imageUrl = await uploadPickedImage(bytes: bytes) ?? imageUrl;
      }

      // New catalog with no full image yet → reuse catalog as full preview.
      final seedFullFromCatalog =
          hasNewCatalog && !hasNewFull && fullImageUrl.trim().isEmpty;
      if (hasNewFull) {
        _updateProgress(
          title: 'Uploading full image…',
          subtitle: 'Encoding and storing the hover / full photo.',
        );
        await _yieldForUi();
        final fullBytes = await compressFullPreviewForFirestore(_fullImageBytes!);
        _updateProgress(title: 'Uploading full image…', subtitle: 'Writing full photo…');
        await _yieldForUi();
        fullImageUrl = await uploadPickedImage(bytes: fullBytes) ?? fullImageUrl;
      } else if (seedFullFromCatalog) {
        fullImageUrl = imageUrl;
      }

      if (useProgress) {
        _updateProgress(
          title: _isEdit ? 'Updating product…' : 'Saving product…',
          subtitle: imagesChanging || seedFullFromCatalog
              ? 'Writing product to the catalog.'
              : 'Saving details (photos unchanged).',
        );
        await _yieldForUi();
      }

      MetalRates rates;
      if (_lastRates != null) {
        rates = _lastRates!;
      } else {
        try {
          rates = await _rateRepo.getRates();
        } catch (_) {
          await _dismissProgress();
          if (!mounted) return;
          setState(() => _saving = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not load metal rates. Set rates first.')),
          );
          return;
        }
      }
      final weight = double.parse(_weightCtrl.text);
      final wastage = double.parse(_wastageCtrl.text);
      final making = double.parse(_makingCtrl.text);
      final computedPrice = rates.estimatePrice(
        weightGrams: weight,
        wastagePercent: wastage,
        metal: _metal,
        carat: _caratFromPurity,
        purity: _purity,
        makingCharges: making,
      );

      final product = ProductModel(
        id: widget.product?.id ?? '',
        productCode: _codeCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        category: ProductModel.normalizeCategory(_category),
        forAudience: _forAudience,
        price: computedPrice,
        weightGrams: weight,
        wastagePercent: wastage,
        discountPercent: double.parse(_discountCtrl.text),
        makingCharges: making,
        metal: _metal,
        purity: _purity,
        carat: _caratFromPurity,
        imageUrl: imageUrl,
        fullImageUrl: fullImageUrl,
        imageEmoji: widget.product?.imageEmoji ?? '💎',
        bannerType: _bannerType,
        hoverLikePreview: widget.product?.hoverLikePreview ?? false,
        allowBuyWhenOffline: _allowBuyWhenOffline,
      );

      // Text-only edit: leave the form immediately so a products-list rebuild
      // cannot freeze the saving spinner on screen.
      if (_isEdit && !imagesChanging && !seedFullFromCatalog) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop(true);
        try {
          await _productRepo.updateProduct(
            product,
            includeCatalogImage: false,
            includeFullImage: false,
            onlyChangedFrom: widget.product,
          );
          messenger.showSnackBar(const SnackBar(content: Text('Product updated')));
        } catch (e) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(e.toString().replaceFirst('Exception: ', '')),
              backgroundColor: Colors.red.shade700,
            ),
          );
        }
        return;
      }

      if (_isEdit) {
        await _productRepo.updateProduct(
          product,
          includeCatalogImage: hasNewCatalog,
          includeFullImage: hasNewFull || seedFullFromCatalog,
          onlyChangedFrom: widget.product,
        );
      } else {
        await _productRepo.createProduct(product, rates);
      }

      await _dismissProgress();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final message = _isEdit ? 'Product updated' : 'Product added';
      Navigator.of(context).pop(true);
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      await _dismissProgress();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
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
        content: const Text(
          'Move this product to deleted? It leaves the catalog but can be cleared later.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await _productRepo.deleteProduct(id);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

    return AdminPageScaffold(
      title: _isEdit ? 'Edit product' : 'Add product',
      actions: [
        if (_isEdit) IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline)),
      ],
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Category first — drives catalog image box size (necklace/chain = tall).
              DropdownButtonFormField<String>(
                key: ValueKey('category-$_category'),
                initialValue: ProductCatalog.adminCategories.contains(_category)
                    ? _category
                    : ProductCatalog.adminCategories.first,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  helperText:
                      'Necklaces, Chains, Antique Haram & Bridal Sets use a tall catalog image box',
                ),
                items: ProductCatalog.adminCategories
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _category = v;
                    if (ProductCatalog.categoriesMatch(v, 'Coins')) {
                      _purity = ProductPurity.pure24And916;
                      _forAudience = ProductAudience.both.code;
                      _wastageCtrl.text = '0';
                      _makingCtrl.text = '1000';
                    } else if (ProductCatalog.categoriesMatch(v, 'Rings')) {
                      _purity = ProductPurity.hallmark916;
                    } else if (ProductCatalog.categoriesMatch(v, 'Antique Haram')) {
                      _purity = ProductPurity.hallmark916;
                      _forAudience = ProductAudience.women.code;
                      _wastageCtrl.text = '9';
                      _makingCtrl.text = '1000';
                      _weightCtrl.text = '80';
                    }
                  });
                  _recalcPrice();
                },
              ),
              const SizedBox(height: 16),
              const Text(
                'Product image (catalog preview)',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              const SizedBox(height: 6),
              Text(
                ProductCatalog.isFullLengthCategory(_category)
                    ? 'Tall box — same as Necklaces / Chains / Antique Haram / Bridal Sets in the shop catalog'
                    : 'Wide box — same as Rings, Earrings, etc. in the shop catalog',
                style: const TextStyle(color: Colors.black54, fontSize: 12),
              ),
              const SizedBox(height: 8),
              // Explicit layout choice on the upload section
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Standard'),
                    selected: !ProductCatalog.isFullLengthCategory(_category),
                    onSelected: (_) {
                      if (ProductCatalog.isFullLengthCategory(_category)) {
                        setState(() => _category = 'Rings');
                      }
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Necklace'),
                    selected: ProductCatalog.categoriesMatch(_category, 'Necklaces'),
                    onSelected: (_) {
                      setState(() => _category = 'Necklaces');
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Chain'),
                    selected: ProductCatalog.categoriesMatch(_category, 'Chains'),
                    onSelected: (_) {
                      setState(() => _category = 'Chains');
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Matches catalog product card image frame
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: AspectRatio(
                    aspectRatio: ProductCatalog.imageBoxAspectRatio(_category),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Colors.white, AppColors.champagne.withValues(alpha: 0.65)],
                        ),
                        border: Border.all(color: AppColors.gold, width: 1.3),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.gold.withValues(alpha: 0.28),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(
                              color: AppColors.softGoldBg.withValues(alpha: 0.55),
                              child: _pendingBytes != null
                                  ? Image.memory(
                                      _pendingBytes!,
                                      fit: ProductCatalog.isFullLengthCategory(_category)
                                          ? BoxFit.contain
                                          : BoxFit.cover,
                                    )
                                  : ProductImage(
                                      imageUrl: _imageUrl,
                                      fit: ProductCatalog.isFullLengthCategory(_category)
                                          ? BoxFit.contain
                                          : BoxFit.cover,
                                      borderRadius: 0,
                                    ),
                            ),
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              child: Container(
                                height: 4,
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      AppColors.deepGold,
                                      AppColors.lightGold,
                                      AppColors.deepGold,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 10,
                              left: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [AppColors.deepGold, AppColors.richGold],
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  _category,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            if (_processingImage)
                              ColoredBox(
                                color: Colors.black54,
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const CircularProgressIndicator(color: Colors.white),
                                      const SizedBox(height: 12),
                                      Text(
                                        _processingLabel,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Colors.white.withValues(alpha: 0.95),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (!_processingImage &&
                                (_pendingBytes != null || _imageUrl.trim().isNotEmpty))
                              Positioned(
                                right: 8,
                                bottom: 8,
                                child: Material(
                                  color: Colors.black.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(20),
                                  child: InkWell(
                                    onTap: _pendingBytes == null ? null : _openCropper,
                                    borderRadius: BorderRadius.circular(20),
                                    child: const Padding(
                                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.crop_free, size: 16, color: Colors.white),
                                          SizedBox(width: 6),
                                          Text(
                                            'Crop / Move',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (_imageMode != null && _pendingBytes != null) ...[
                const SizedBox(height: 8),
                Text(
                  _imageMode == ImageUploadMode.enhance
                      ? (ProductCatalog.isFullLengthCategory(_category)
                          ? 'Enhance mode — tall fit for necklace/chain, compressed if needed'
                          : 'Enhance mode — sharper, square fit, compressed if needed')
                      : 'Normal upload — original look, light compress',
                  style: const TextStyle(color: Colors.black54, fontSize: 12),
                ),
              ],
              if (_pendingBytes != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _processingImage ? null : _openCropper,
                  icon: const Icon(Icons.crop),
                  label: Text(
                    ProductCatalog.isFullLengthCategory(_category)
                        ? 'Adjust crop to match tall catalog box'
                        : 'Adjust crop / move image in box',
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (isMobileDevice)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _processingImage ? null : _pickImage,
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Gallery'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _processingImage ? null : _pickImage,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('Add image'),
                        style: ElevatedButton.styleFrom(minimumSize: const Size(0, 48)),
                      ),
                    ),
                  ],
                )
              else
                ElevatedButton.icon(
                  onPressed: _processingImage ? null : _pickImage,
                  icon: const Icon(Icons.folder_open_outlined),
                  label: const Text('Choose image from folders'),
                ),
              const SizedBox(height: 6),
              Text(
                ProductCatalog.isFullLengthCategory(_category)
                    ? 'Select Necklace or Chain above, then upload — preview matches the catalog card'
                    : 'Upload a photo — preview matches how it appears in the shop catalog',
                style: const TextStyle(color: Colors.black54, fontSize: 12),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _codeCtrl,
                readOnly: true,
                enableInteractiveSelection: true,
                decoration: InputDecoration(
                  labelText: 'Product ID',
                  helperText: _isEdit
                      ? 'Unique ID — cannot be changed'
                      : 'Auto-generated on save (SJ-000001 … SJ-999999)',
                  filled: true,
                  fillColor: Colors.black.withValues(alpha: 0.04),
                  suffixIcon: const Icon(Icons.lock_outline, size: 18),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty || v.trim() == 'Generating…') {
                    return 'Product ID not ready';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              if (!_isCoinCategory) ...[
                DropdownButtonFormField<String>(
                  key: ValueKey('for-$_forAudience'),
                  initialValue: ProductAudience.values.map((a) => a.code).contains(_forAudience)
                      ? _forAudience
                      : ProductAudience.both.code,
                  decoration: const InputDecoration(
                    labelText: 'For (optional)',
                    helperText: 'M = Men, W = Women, B = Both, K = Kids',
                  ),
                  items: ProductAudience.values
                      .map((a) => DropdownMenuItem(value: a.code, child: Text('${a.label} (${a.code})')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _forAudience = v);
                  },
                ),
                const SizedBox(height: 12),
              ],
              BannerTypeDropdownField(
                value: _bannerType,
                onChanged: (v) => setState(() => _bannerType = v),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _weightCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Weight (grams)'),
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
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Wastage %'),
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
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Discount %'),
                      validator: (v) {
                        final n = double.tryParse(v ?? '');
                        if (n == null || n < 0 || n > 100) return 'Enter 0–100';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _makingCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Making charges (₹)'),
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
              DropdownButtonFormField<String>(
                key: ValueKey('metal-$_metal'),
                isExpanded: true,
                initialValue: (_metal == 'Gold' || _metal == 'Silver') ? _metal : 'Gold',
                decoration: const InputDecoration(labelText: 'Metal'),
                items: const [
                  DropdownMenuItem(value: 'Gold', child: Text('Gold')),
                  DropdownMenuItem(value: 'Silver', child: Text('Silver')),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _metal = v);
                  _recalcPrice();
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('purity-$_purity'),
                isExpanded: true,
                initialValue: ProductCatalog.purityOptions.contains(_purity)
                    ? _purity
                    : ProductPurity.hallmark916,
                decoration: const InputDecoration(
                  labelText: 'Purity',
                  helperMaxLines: 2,
                  helperText: 'Coins → both · Rings → 916 22ct Hallmark',
                ),
                selectedItemBuilder: (context) {
                  return ProductCatalog.purityOptions
                      .map(
                        (p) => Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            ProductPurity.displayLabel(p),
                            maxLines: 2,
                            softWrap: true,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, height: 1.25),
                          ),
                        ),
                      )
                      .toList();
                },
                items: ProductCatalog.purityOptions
                    .map(
                      (p) => DropdownMenuItem(
                        value: p,
                        child: Text(
                          ProductPurity.displayLabel(p),
                          softWrap: true,
                          style: const TextStyle(fontSize: 13, height: 1.3),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _purity = v);
                  _recalcPrice();
                },
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.softGoldBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Live rate for ${ProductPurity.shortLabel(_purity)}'
                      '${_metal.toLowerCase() == 'silver' ? ' (silver)' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.deepGold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _liveRatePerGram > 0
                          ? '₹ ${_liveRatePerGram.toStringAsFixed(0)} / gram'
                          : 'Loading rate…',
                      style: const TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Total uses: (rate × weight) + wastage% + making',
                      style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.55)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Material(
                color: Colors.transparent,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow buy (product flag)'),
                  subtitle: const Text(
                    'Used when Store control → “Apply product Buy / Enquire override” is ON. '
                    'ON = Buy, OFF = Enquire. Ignored when override is OFF '
                    '(then the store online/offline switch applies to every product).',
                  ),
                  value: _allowBuyWhenOffline,
                  onChanged: (v) => setState(() => _allowBuyWhenOffline = v),
                ),
              ),
              Material(
                color: Colors.transparent,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto price from live rate + purity'),
                  subtitle: const Text('(rate × wt) + wastage% of (rate × wt) + making'),
                  value: _autoPrice,
                  onChanged: (v) {
                    setState(() => _autoPrice = v);
                    if (v) _recalcPrice();
                  },
                ),
              ),
              TextFormField(
                controller: _priceCtrl,
                enabled: !_autoPrice,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'Total price (${currency.currencySymbol})'),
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
                onPressed: _saving || _processingImage ? null : _save,
                child: _saving
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              _progressTitle.isEmpty ? 'Saving…' : _progressTitle,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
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

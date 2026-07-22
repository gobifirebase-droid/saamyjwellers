import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/product_model.dart';
import '../theme/app_theme.dart';

/// LRU-style cache for decoded base64 product images (avoids re-decode on scroll).
class _DecodedImageCache {
  static const _maxEntries = 80;
  static final _cache = <String, Uint8List>{};

  static String keyFor(String data) {
    final v = data.trim();
    if (v.length <= 200) return v;
    return '${v.length}_${v.hashCode}_${v.substring(0, 64)}';
  }

  static Uint8List? get(String key) => _cache[key];

  static void put(String key, Uint8List bytes) {
    if (_cache.containsKey(key)) {
      _cache.remove(key);
    } else if (_cache.length >= _maxEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = bytes;
  }
}

class ProductImage extends StatelessWidget {
  const ProductImage({
    super.key,
    required this.imageUrl,
    this.emoji = '💎',
    this.height,
    this.width,
    this.borderRadius = 10,
    this.fit = BoxFit.cover,
  });

  final String imageUrl;
  final String emoji;
  final double? height;
  final double? width;
  final double borderRadius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl.trim().isNotEmpty;

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        height: height,
        width: width ?? double.infinity,
        color: AppColors.burgundy.withValues(alpha: 0.08),
        child: hasImage
            ? AppStoredImage(
                imageData: imageUrl,
                fit: fit,
                errorWidget: _EmojiFallback(emoji: emoji),
              )
            : _EmojiFallback(emoji: emoji),
      ),
    );
  }
}

/// Renders http(s) URLs or Firestore data-URL / base64 images.
class AppStoredImage extends StatelessWidget {
  const AppStoredImage({
    super.key,
    required this.imageData,
    this.fit = BoxFit.cover,
    this.errorWidget,
  });

  final String imageData;
  final BoxFit fit;
  final Widget? errorWidget;

  @override
  Widget build(BuildContext context) {
    final value = imageData.trim();
    final fallback = errorWidget ??
        const Center(child: Icon(Icons.broken_image_outlined));

    return LayoutBuilder(
      builder: (context, constraints) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final cacheW = w.isFinite && w > 0
            ? (w * dpr).round().clamp(48, 1200)
            : null;
        final cacheH = h.isFinite && h > 0
            ? (h * dpr).round().clamp(48, 1200)
            : null;

        if (value.startsWith('http://') || value.startsWith('https://')) {
          return Image.network(
            value,
            fit: fit,
            cacheWidth: cacheW,
            cacheHeight: cacheH,
            errorBuilder: (context, error, stackTrace) => fallback,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              );
            },
          );
        }

        final cacheKey = _DecodedImageCache.keyFor(value);
        final cached = _DecodedImageCache.get(cacheKey);
        if (cached != null) {
          return Image.memory(
            cached,
            fit: fit,
            gaplessPlayback: true,
            cacheWidth: cacheW,
            cacheHeight: cacheH,
            errorBuilder: (context, error, stackTrace) => fallback,
          );
        }

        try {
          final bytes = _decodeImageBytes(value);
          _DecodedImageCache.put(cacheKey, bytes);
          return Image.memory(
            bytes,
            fit: fit,
            gaplessPlayback: true,
            cacheWidth: cacheW,
            cacheHeight: cacheH,
            errorBuilder: (context, error, stackTrace) => fallback,
          );
        } catch (_) {
          return fallback;
        }
      },
    );
  }

  static Uint8List _decodeImageBytes(String value) {
    var raw = value;
    if (raw.startsWith('data:')) {
      final comma = raw.indexOf(',');
      if (comma == -1) throw FormatException('Invalid data URL');
      raw = raw.substring(comma + 1);
    }
    return Uint8List.fromList(base64Decode(raw));
  }
}

class _EmojiFallback extends StatelessWidget {
  const _EmojiFallback({required this.emoji});

  final String emoji;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(emoji, style: const TextStyle(fontSize: 42)),
    );
  }
}

/// Catalog card image: cropped preview by default; hover/tap can show full or preview framing.
class ProductCatalogImage extends StatefulWidget {
  const ProductCatalogImage({
    super.key,
    required this.imageUrl,
    this.fullImageUrl = '',
    this.emoji = '💎',
    this.previewFit = BoxFit.cover,
    this.borderRadius = 0,
    this.productLabel,
    this.hoverLikePreview = false,
  });

  final String imageUrl;
  final String fullImageUrl;
  final String emoji;
  final BoxFit previewFit;
  final double borderRadius;
  final String? productLabel;
  /// When true, hover keeps the admin-preview framing (same BoxFit / look).
  final bool hoverLikePreview;

  @override
  State<ProductCatalogImage> createState() => _ProductCatalogImageState();
}

class _ProductCatalogImageState extends State<ProductCatalogImage> {
  bool _hovering = false;

  String get _previewUrl => widget.imageUrl.trim();
  String get _fullUrl {
    final full = widget.fullImageUrl.trim();
    return full.isNotEmpty ? full : _previewUrl;
  }

  bool get _hasImage => _previewUrl.isNotEmpty;

  void _openFullView() {
    if (!_hasImage) return;
    showProductFullImageDialog(
      context,
      imageData: _fullUrl,
      title: widget.productLabel,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasImage) {
      return ProductImage(
        imageUrl: widget.imageUrl,
        emoji: widget.emoji,
        borderRadius: widget.borderRadius,
        fit: widget.previewFit,
      );
    }

    final showHover = _hovering;
    // AI / same-as-preview: hover shows the preview image with preview BoxFit.
    // Legacy: hover shows full upload with contain.
    final String displayUrl;
    final BoxFit displayFit;
    if (showHover && widget.hoverLikePreview) {
      displayUrl = _fullUrl;
      displayFit = widget.previewFit;
    } else if (showHover) {
      displayUrl = _fullUrl;
      displayFit = BoxFit.contain;
    } else {
      displayUrl = _previewUrl;
      displayFit = widget.previewFit;
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      cursor: SystemMouseCursors.zoomIn,
      child: GestureDetector(
        onTap: _openFullView,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: ColoredBox(
                  key: ValueKey('$showHover-$displayUrl-$displayFit'),
                  color: showHover && !widget.hoverLikePreview
                      ? Colors.white
                      : AppColors.burgundy.withValues(alpha: 0.08),
                  child: AppStoredImage(
                    imageData: displayUrl,
                    fit: displayFit,
                    errorWidget: _EmojiFallback(emoji: widget.emoji),
                  ),
                ),
              ),
              if (showHover)
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      widget.hoverLikePreview
                          ? 'Preview view · Click to enlarge'
                          : 'Full image · Click to enlarge',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showProductFullImageDialog(
  BuildContext context, {
  required String imageData,
  String? title,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(20),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 880),
        child: Material(
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          color: Colors.white,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title ?? 'Product photo',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: AppColors.deepGold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                    child: AppStoredImage(
                      imageData: imageData,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<bool> confirmDeleteProductDialog(
  BuildContext context,
  ProductModel product,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete product?'),
      content: Text(
        'Remove ${product.displayProductId} from the catalog? '
        'This cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok == true;
}

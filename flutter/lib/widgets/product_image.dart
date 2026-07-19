import 'dart:convert';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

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

    if (value.startsWith('http://') || value.startsWith('https://')) {
      return Image.network(
        value,
        fit: fit,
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

    try {
      final bytes = _decodeImageBytes(value);
      return Image.memory(
        bytes,
        fit: fit,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    } catch (_) {
      return fallback;
    }
  }

  static dynamic _decodeImageBytes(String value) {
    var raw = value;
    if (raw.startsWith('data:')) {
      final comma = raw.indexOf(',');
      if (comma == -1) throw FormatException('Invalid data URL');
      raw = raw.substring(comma + 1);
    }
    return base64Decode(raw);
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

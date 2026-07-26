import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sammy_jewellers/data/models/product_model.dart';
import 'package:sammy_jewellers/data/repositories/product_repository.dart';
import 'package:sammy_jewellers/data/services/image_service.dart';
import 'package:sammy_jewellers/features/admin/products/utils/image_upload_helper.dart';

/// Outcome for one product during a bulk image recompress run.
class ProductImageCompressItemResult {
  const ProductImageCompressItemResult({
    required this.productId,
    required this.displayId,
    required this.status,
    this.message = '',
    this.bytesSaved = 0,
  });

  final String productId;
  final String displayId;
  final ProductImageCompressStatus status;
  final String message;
  final int bytesSaved;
}

enum ProductImageCompressStatus { compressed, skipped, failed }

/// Aggregate result for a multi-product compress job.
class ProductImageCompressBatchResult {
  const ProductImageCompressBatchResult({required this.items});

  final List<ProductImageCompressItemResult> items;

  int get compressed =>
      items.where((e) => e.status == ProductImageCompressStatus.compressed).length;
  int get skipped =>
      items.where((e) => e.status == ProductImageCompressStatus.skipped).length;
  int get failed =>
      items.where((e) => e.status == ProductImageCompressStatus.failed).length;
  int get bytesSaved => items.fold(0, (sum, e) => sum + e.bytesSaved);
}

/// Recompresses existing Firestore base64 product images using the same
/// budgets as new uploads (`compressForFirestore` / `compressFullPreviewForFirestore`).
class ProductImageRecompressService {
  ProductImageRecompressService({
    ProductRepository? productRepository,
    ImageService? imageService,
  })  : _products = productRepository ?? ProductRepository(),
        _images = imageService ?? ImageService();

  final ProductRepository _products;
  final ImageService _images;

  /// Catalog thumb budget (matches [compressForFirestore] default).
  static const catalogMaxBytes = 70 * 1024;

  /// Full-preview budget (matches [compressFullPreviewForFirestore] default).
  static const fullMaxBytes = 90 * 1024;

  /// Stored string size (data-URL) above which we treat the image as oversized
  /// even before decoding — used for optional "oversized only" filtering.
  static bool looksOversized(ProductModel product) {
    final catalog = product.imageUrl.trim();
    final full = product.fullImageUrl.trim();
    if (_isHttp(catalog) || _isHttp(full)) return false;
    // base64 ≈ 4/3 of raw bytes; leave headroom for the data-URL prefix.
    final catalogLimit = (catalogMaxBytes * 4 / 3) + 64;
    final fullLimit = (fullMaxBytes * 4 / 3) + 64;
    if (catalog.isNotEmpty && catalog.length > catalogLimit) return true;
    if (full.isNotEmpty && full.length > fullLimit && full != catalog) return true;
    return false;
  }

  Future<ProductImageCompressBatchResult> compressProducts({
    required List<ProductModel> products,
    bool force = false,
    bool oversizedOnly = false,
    void Function(int done, int total, String label)? onProgress,
  }) async {
    final items = <ProductImageCompressItemResult>[];
    final total = products.length;

    for (var i = 0; i < products.length; i++) {
      final product = products[i];
      onProgress?.call(i, total, product.displayProductId);

      if (oversizedOnly && !force && !looksOversized(product)) {
        items.add(
          ProductImageCompressItemResult(
            productId: product.id,
            displayId: product.displayProductId,
            status: ProductImageCompressStatus.skipped,
            message: 'Already within size budget',
          ),
        );
        continue;
      }

      try {
        final result = await _compressOne(product, force: force);
        items.add(result);
      } catch (e) {
        items.add(
          ProductImageCompressItemResult(
            productId: product.id,
            displayId: product.displayProductId,
            status: ProductImageCompressStatus.failed,
            message: e.toString().replaceFirst('Exception: ', ''),
          ),
        );
      }

      // Yield so the progress dialog can paint between products.
      await Future<void>.delayed(Duration.zero);
    }

    onProgress?.call(total, total, 'Done');
    return ProductImageCompressBatchResult(items: items);
  }

  Future<ProductImageCompressItemResult> _compressOne(
    ProductModel product, {
    required bool force,
  }) async {
    final catalogRaw = product.imageUrl.trim();
    final fullRaw = product.fullImageUrl.trim();

    if (catalogRaw.isEmpty && fullRaw.isEmpty) {
      return ProductImageCompressItemResult(
        productId: product.id,
        displayId: product.displayProductId,
        status: ProductImageCompressStatus.skipped,
        message: 'No image',
      );
    }

    if (_isHttp(catalogRaw) || _isHttp(fullRaw)) {
      return ProductImageCompressItemResult(
        productId: product.id,
        displayId: product.displayProductId,
        status: ProductImageCompressStatus.skipped,
        message: 'Network image URL — compress not supported (Storage URL)',
      );
    }

    final beforeChars = catalogRaw.length +
        (fullRaw.isNotEmpty && fullRaw != catalogRaw ? fullRaw.length : 0);

    String? nextCatalog = catalogRaw.isEmpty ? null : catalogRaw;
    String? nextFull = fullRaw.isEmpty ? null : fullRaw;
    var changed = false;

    if (catalogRaw.isNotEmpty) {
      final bytes = _decodeStoredImage(catalogRaw);
      if (!force && bytes.lengthInBytes <= catalogMaxBytes) {
        // Keep catalog as-is unless force.
      } else {
        final compressed = await compressForFirestore(bytes, force: true);
        final encoded = await _images.encodeImage(
          bytes: compressed,
          contentType: 'image/jpeg',
        );
        if (encoded != catalogRaw) {
          nextCatalog = encoded;
          changed = true;
        }
      }
    }

    final fullSource = fullRaw.isNotEmpty ? fullRaw : catalogRaw;
    if (fullSource.isNotEmpty) {
      // If full was identical to catalog and we already compressed catalog,
      // reuse that encoding when appropriate; otherwise compress for full budget.
      final sameAsCatalog = fullRaw.isEmpty || fullRaw == catalogRaw;
      if (sameAsCatalog && nextCatalog != null && changed) {
        nextFull = nextCatalog;
      } else if (fullRaw.isNotEmpty) {
        final bytes = _decodeStoredImage(fullRaw);
        if (!force && bytes.lengthInBytes <= fullMaxBytes) {
          // keep
        } else {
          final compressed = await compressFullPreviewForFirestore(bytes, force: true);
          final encoded = await _images.encodeImage(
            bytes: compressed,
            contentType: 'image/jpeg',
          );
          if (encoded != fullRaw) {
            nextFull = encoded;
            changed = true;
          }
        }
      } else if (nextCatalog != null) {
        nextFull = nextCatalog;
      }
    }

    if (!changed) {
      return ProductImageCompressItemResult(
        productId: product.id,
        displayId: product.displayProductId,
        status: ProductImageCompressStatus.skipped,
        message: force ? 'No further reduction' : 'Already within size budget',
      );
    }

    final updated = product.copyWith(
      imageUrl: nextCatalog ?? product.imageUrl,
      fullImageUrl: nextFull ?? product.fullImageUrl,
    );
    await _products.updateProduct(
      updated,
      includeCatalogImage: nextCatalog != null,
      includeFullImage: nextFull != null,
    );

    final afterChars = (nextCatalog?.length ?? 0) +
        ((nextFull != null && nextFull != nextCatalog) ? nextFull.length : 0);
    final saved = beforeChars > afterChars ? beforeChars - afterChars : 0;

    return ProductImageCompressItemResult(
      productId: product.id,
      displayId: product.displayProductId,
      status: ProductImageCompressStatus.compressed,
      message: 'Saved ~${(saved / 1024).toStringAsFixed(0)} KB of stored text',
      bytesSaved: saved,
    );
  }

  static bool _isHttp(String value) =>
      value.startsWith('http://') || value.startsWith('https://');

  static Uint8List _decodeStoredImage(String value) {
    var raw = value.trim();
    if (raw.startsWith('data:')) {
      final comma = raw.indexOf(',');
      if (comma == -1) throw const FormatException('Invalid data URL');
      raw = raw.substring(comma + 1);
    }
    return Uint8List.fromList(base64Decode(raw));
  }
}

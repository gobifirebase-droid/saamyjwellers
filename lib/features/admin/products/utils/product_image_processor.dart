import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Thrown when the selected file is not a supported image format.
class UnsupportedImageFormatException implements Exception {
  UnsupportedImageFormatException([
    this.message =
        'Unsupported format. Please upload an image (JPG, JPEG, PNG, WEBP, GIF, BMP).',
  ]);

  final String message;

  @override
  String toString() => message;
}

enum ImageUploadMode {
  normal,
  enhance,
}

/// Thrown when the user cancels enhance processing.
class EnhanceCancelledException implements Exception {
  @override
  String toString() => 'Enhance cancelled';
}

/// Processes product photo for catalog upload.
///
/// - [ImageUploadMode.normal]: light resize + compress
/// - [ImageUploadMode.enhance]: resize whole jewel to fit picture box (no trim);
///   compress JPEG only when still over the size budget
Future<Uint8List> processProductImage(
  Uint8List bytes,
  ImageUploadMode mode, {
  bool fullLength = false,
}) async {
  // Re-check before processing (catches renamed non-image files).
  if (bytes.length < 12 || !_canDecodeAsImage(bytes)) {
    throw UnsupportedImageFormatException(
      'Unsupported format. This file is not a valid image. '
      'Please upload JPG, JPEG, PNG, WEBP, GIF, or BMP.',
    );
  }

  final args = <Object>[bytes, mode.index, fullLength];
  // Web workers + image codec can be flaky; process on the main isolate there.
  if (kIsWeb) {
    return _processInIsolate(args);
  }
  return compute(_processInIsolate, args);
}

bool _canDecodeAsImage(Uint8List bytes) {
  // Magic-byte quick check first (cheap).
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return true;
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return true;
  }
  if (bytes.length >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46) {
    return true;
  }
  if (bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) return true;
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return true;
  }
  // Fallback decode for less common formats
  return img.decodeImage(bytes) != null;
}

Uint8List _processInIsolate(List<Object> args) {
  final bytes = args[0] as Uint8List;
  final mode = ImageUploadMode.values[args[1] as int];
  final fullLength = args.length > 2 && args[2] == true;
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw UnsupportedImageFormatException(
      'Unsupported format. This file is not a valid image. '
      'Please upload JPG, JPEG, PNG, WEBP, GIF, or BMP.',
    );
  }

  var image = img.bakeOrientation(decoded);

  if (mode == ImageUploadMode.normal) {
    // Resize only when larger than catalog max; compress only if over budget.
    final maxSide = fullLength ? 1200 : 1000;
    if (image.width > maxSide || image.height > maxSide) {
      image = _fitWithin(image, maxSide: maxSide);
    }
    return _compressOnlyIfNeeded(
      image,
      maxBytes: 220 * 1024,
      startQuality: 85,
    );
  }

  // Enhance:
  // - Resize jewel so the WHOLE ornament fits the picture box (no trim/crop).
  // - Example: box H=10, photo H=15 → scale photo down to fit height 10.
  // - Compress only if the JPEG is still too large for Firestore.
  final boxW = fullLength ? 720 : 900;
  final boxH = fullLength ? 960 : 562; // 3:4 tall · 16:10 standard
  // Guard huge camera files for speed (still keeps full ornament via next step).
  if (image.width > 2400 || image.height > 2400) {
    image = _fitWithin(image, maxSide: 2400);
  }
  image = _fitWholeIntoBox(image, boxW: boxW, boxH: boxH);
  return _compressOnlyIfNeeded(
    image,
    maxBytes: 220 * 1024,
    startQuality: 85,
  );
}

/// Places the full source image inside [boxW]×[boxH] without cropping.
///
/// If the photo is larger than the box, scales it down so the whole jewel
/// fits (contain). Never trims ornament edges. Does not upscale small photos.
img.Image _fitWholeIntoBox(
  img.Image src, {
  required int boxW,
  required int boxH,
}) {
  final scaleW = boxW / src.width;
  final scaleH = boxH / src.height;
  // Use the smaller scale so both width and height fit inside the box.
  var scale = scaleW < scaleH ? scaleW : scaleH;
  // Only shrink when needed — never enlarge (avoids blur + extra work).
  if (scale > 1.0) scale = 1.0;

  final w = (src.width * scale).round().clamp(1, boxW);
  final h = (src.height * scale).round().clamp(1, boxH);

  final resized = (w == src.width && h == src.height)
      ? src
      : img.copyResize(
          src,
          width: w,
          height: h,
          interpolation: img.Interpolation.average,
        );

  final canvas = img.Image(width: boxW, height: boxH);
  // Soft cream close to catalog product-box background.
  img.fill(canvas, color: img.ColorRgb8(252, 246, 232));
  final x = (boxW - w) ~/ 2;
  final y = (boxH - h) ~/ 2;
  img.compositeImage(canvas, resized, dstX: x, dstY: y);
  return canvas;
}

/// Re-compress so Firestore accepts the document.
///
/// Skips work when [bytes] are already under the size budget (JPEG).
///
/// Kept deliberately small: this is the catalog-grid thumbnail, downloaded
/// for *every* product on every catalog load (no Firebase Storage on the
/// free Spark plan, so the image lives inline in the Firestore document).
/// A tight budget here is what keeps a 500+ product catalog fast and safe
/// on low-RAM phones.
Future<Uint8List> compressForFirestore(
  Uint8List bytes, {
  bool force = false,
  int maxBytes = 70 * 1024,
  int maxSide = 640,
}) async {
  if (!force && bytes.lengthInBytes <= maxBytes && _looksLikeJpeg(bytes)) {
    return bytes;
  }

  final args = <Object>[bytes, maxBytes, maxSide];
  if (kIsWeb) {
    // Yield so progress UI can paint before heavy work on the main isolate.
    await Future<void>.delayed(Duration.zero);
    return _compressBytesWithOptions(args);
  }
  return compute(_compressBytesWithOptions, args);
}

/// Lighter encode for hover / full-view image (smaller & faster than catalog).
Future<Uint8List> compressFullPreviewForFirestore(
  Uint8List bytes, {
  bool force = false,
}) {
  return compressForFirestore(
    bytes,
    force: force,
    maxBytes: 90 * 1024,
    maxSide: 600,
  );
}

bool _looksLikeJpeg(Uint8List bytes) {
  return bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF;
}

Uint8List _compressBytesWithOptions(List<Object> args) {
  final bytes = args[0] as Uint8List;
  final maxBytes = args[1] as int;
  final maxSide = args[2] as int;
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return bytes;
  var image = img.bakeOrientation(decoded);
  if (image.width > maxSide || image.height > maxSide) {
    image = _fitWithin(image, maxSide: maxSide);
  }
  return _compressOnlyIfNeeded(
    image,
    maxBytes: maxBytes,
    startQuality: 85,
  );
}

/// Encodes JPEG once; only lowers quality / size when over [maxBytes].
Uint8List _compressOnlyIfNeeded(
  img.Image image, {
  required int maxBytes,
  int startQuality = 85,
  int minQuality = 50,
}) {
  var working = image;
  var quality = startQuality;
  var out = Uint8List.fromList(img.encodeJpg(working, quality: quality));

  // Already small enough — no further compression.
  if (out.lengthInBytes <= maxBytes) return out;

  while (out.lengthInBytes > maxBytes && quality > minQuality) {
    quality -= 8;
    if (quality < minQuality) quality = minQuality;
    out = Uint8List.fromList(img.encodeJpg(working, quality: quality));
  }

  // Still too big → shrink dimensions (whole image, no crop) and recompress.
  var maxSide = working.width > working.height ? working.width : working.height;
  while (out.lengthInBytes > maxBytes && maxSide > 480) {
    maxSide = (maxSide * 0.82).round().clamp(480, maxSide);
    working = _fitWithin(working, maxSide: maxSide);
    quality = (quality - 5).clamp(minQuality, startQuality);
    out = Uint8List.fromList(img.encodeJpg(working, quality: quality));
  }

  return out;
}

img.Image _fitWithin(img.Image src, {required int maxSide}) {
  if (src.width <= maxSide && src.height <= maxSide) return src;
  if (src.width >= src.height) {
    return img.copyResize(
      src,
      width: maxSide,
      interpolation: img.Interpolation.average,
    );
  }
  return img.copyResize(
    src,
    height: maxSide,
    interpolation: img.Interpolation.average,
  );
}

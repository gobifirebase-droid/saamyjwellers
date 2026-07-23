import 'dart:convert';
import 'dart:typed_data';

/// Encodes product/banner photos as compressed data-URLs stored directly on
/// the Firestore document — no Firebase Storage / Blaze plan required.
class ImageService {
  /// Max data-URL length (Firestore documents cap at ~1MB; this leaves room
  /// for the product's other fields).
  static const maxDataUrlLength = 700000;

  Future<String> encodeImage({
    required Uint8List bytes,
    String contentType = 'image/jpeg',
  }) async {
    // Yield so UI progress can update before encoding a large payload.
    await Future<void>.delayed(Duration.zero);
    final b64 = base64Encode(bytes);
    final dataUrl = 'data:$contentType;base64,$b64';

    if (dataUrl.length > maxDataUrlLength) {
      throw Exception(
        'Image is too large for free Firestore storage. Choose a smaller / clearer photo and try again.',
      );
    }
    return dataUrl;
  }
}

import 'dart:convert';
import 'dart:typed_data';

/// Saves images as compressed data-URLs in Firestore.
/// No Firebase Storage / Blaze plan required.
class StorageService {
  /// Max data-URL length (~Firestore 1MB doc limit, leave room for other fields).
  /// Catalog + full preview should stay well under this after compression.
  static const maxDataUrlLength = 700000;

  Future<String> uploadImage({
    required Uint8List bytes,
    required String folder,
    String contentType = 'image/jpeg',
  }) async {
    // Yield so UI progress can update before encoding large payloads.
    await Future<void>.delayed(Duration.zero);
    final b64 = base64Encode(bytes);
    final dataUrl = 'data:$contentType;base64,$b64';

    if (dataUrl.length > maxDataUrlLength) {
      throw Exception(
        'Image is too large for free Firestore storage. '
        'Choose a smaller / clearer photo and try again.',
      );
    }
    return dataUrl;
  }
}

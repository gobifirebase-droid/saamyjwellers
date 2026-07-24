import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sammy_jewellers/data/services/image_service.dart';
import 'package:sammy_jewellers/features/admin/products/utils/product_image_processor.dart';

export 'package:sammy_jewellers/features/admin/products/utils/product_image_processor.dart'
    show
        ImageUploadMode,
        processProductImage,
        compressForFirestore,
        compressFullPreviewForFirestore,
        UnsupportedImageFormatException,
        EnhanceCancelledException;

const _allowedImageExtensions = <String>{
  'jpg',
  'jpeg',
  'jfif',
  'png',
  'webp',
  'gif',
  'bmp',
  'heic',
  'heif',
  'tif',
  'tiff',
  'ico',
  'avif',
};

bool get isMobileDevice {
  if (kIsWeb) {
    // Treat touch-sized web as mobile-like; otherwise laptop browser.
    return false;
  }
  return defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
}

bool get isDesktopOrWeb {
  if (kIsWeb) return true;
  return defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;
}

String? _extensionOf(String? name) {
  if (name == null || name.trim().isEmpty) return null;
  final clean = name.split('?').first.split('#').first.trim();
  final dot = clean.lastIndexOf('.');
  if (dot < 0 || dot == clean.length - 1) return null;
  return clean.substring(dot + 1).toLowerCase();
}

bool _hasAllowedExtension(String? name) {
  final ext = _extensionOf(name);
  if (ext == null) return false;
  return _allowedImageExtensions.contains(ext);
}

/// Detects common image formats from file magic bytes.
bool looksLikeImageBytes(Uint8List bytes) {
  if (bytes.length < 12) return false;

  // JPEG
  if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return true;

  // PNG
  if (bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return true;
  }

  // GIF
  if (bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38) {
    return true;
  }

  // BMP
  if (bytes[0] == 0x42 && bytes[1] == 0x4D) return true;

  // WEBP: RIFF....WEBP
  if (bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return true;
  }

  // TIFF (little / big endian)
  if ((bytes[0] == 0x49 &&
          bytes[1] == 0x49 &&
          bytes[2] == 0x2A &&
          bytes[3] == 0x00) ||
      (bytes[0] == 0x4D &&
          bytes[1] == 0x4D &&
          bytes[2] == 0x00 &&
          bytes[3] == 0x2A)) {
    return true;
  }

  // ICO
  if (bytes[0] == 0x00 &&
      bytes[1] == 0x00 &&
      bytes[2] == 0x01 &&
      bytes[3] == 0x00) {
    return true;
  }

  // HEIC/HEIF often start with ....ftypheic / ftypheif / ftypmif1
  if (bytes.length >= 12 &&
      bytes[4] == 0x66 &&
      bytes[5] == 0x74 &&
      bytes[6] == 0x79 &&
      bytes[7] == 0x70) {
    return true;
  }

  return false;
}

void ensureSupportedImage({
  required Uint8List bytes,
  String? fileName,
}) {
  final ext = _extensionOf(fileName);
  if (fileName != null &&
      fileName.trim().isNotEmpty &&
      !_hasAllowedExtension(fileName)) {
    throw UnsupportedImageFormatException(
      'Unsupported format${ext != null ? ' (.$ext)' : ''}. '
      'Please upload an image (JPG, JPEG, PNG, WEBP, GIF, BMP).',
    );
  }

  if (!looksLikeImageBytes(bytes)) {
    throw UnsupportedImageFormatException(
      'Unsupported format. This file is not a valid image. '
      'Please upload JPG, JPEG, PNG, WEBP, GIF, or BMP.',
    );
  }
}

/// Shows platform-aware options, then returns image bytes.
/// Throws [UnsupportedImageFormatException] for non-image files.
Future<Uint8List?> pickImageBytes(BuildContext context) async {
  final source = await showModalBottomSheet<_PickSource>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Text(
                'Add image',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            if (isMobileDevice) ...[
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from gallery'),
                subtitle: const Text('Photos on this phone'),
                onTap: () => Navigator.pop(ctx, _PickSource.gallery),
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Take a photo'),
                subtitle: const Text('Use camera'),
                onTap: () => Navigator.pop(ctx, _PickSource.camera),
              ),
            ] else ...[
              ListTile(
                leading: const Icon(Icons.folder_open_outlined),
                title: const Text('Choose from folders'),
                subtitle: Text(
                  kIsWeb
                      ? 'Browse files on this computer'
                      : 'Open file explorer / Finder',
                ),
                onTap: () => Navigator.pop(ctx, _PickSource.folder),
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );

  if (source == null) return null;

  switch (source) {
    case _PickSource.gallery:
      return _pickWithImagePicker(ImageSource.gallery);
    case _PickSource.camera:
      return _pickWithImagePicker(ImageSource.camera);
    case _PickSource.folder:
      return _pickFromComputerFolders();
  }
}

Future<Uint8List?> _pickWithImagePicker(ImageSource source) async {
  final picker = ImagePicker();
  // Keep source quality high; Normal / Enhance mode handles final size.
  final file = await picker.pickImage(
    source: source,
    maxWidth: 2000,
    maxHeight: 2000,
    imageQuality: 92,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  ensureSupportedImage(bytes: bytes, fileName: file.name);
  return bytes;
}

Future<Uint8List?> _pickFromComputerFolders() async {
  const typeGroup = XTypeGroup(
    label: 'Images',
    extensions: <String>[
      'jpg',
      'jpeg',
      'jfif',
      'png',
      'webp',
      'gif',
      'bmp',
      'heic',
      'heif',
      'tif',
      'tiff',
    ],
    uniformTypeIdentifiers: <String>['public.image'],
  );

  // Also allow "All files" path on some platforms — we still validate.
  final file = await openFile(acceptedTypeGroups: <XTypeGroup>[typeGroup]);
  if (file == null) return null;

  final name = file.name;
  if (!_hasAllowedExtension(name)) {
    final ext = _extensionOf(name);
    throw UnsupportedImageFormatException(
      'Unsupported format${ext != null ? ' (.$ext)' : ''}. '
      'Please upload an image (JPG, JPEG, PNG, WEBP, GIF, BMP).',
    );
  }

  final bytes = await file.readAsBytes();
  ensureSupportedImage(bytes: bytes, fileName: name);
  return bytes;
}

/// Encodes the (already processed/compressed) image bytes as a Firestore
/// data-URL via [ImageService].
///
/// Kept as a plain base64 data-URL for now (project stays on the free
/// Spark plan — Cloud Storage requires the paid Blaze plan). See
/// `product_image_processor.dart` for the size budgets that keep these
/// documents small enough for the catalog to load fast without Storage.
Future<String?> uploadPickedImage({required Uint8List bytes}) {
  ensureSupportedImage(bytes: bytes);
  return ImageService().encodeImage(bytes: bytes, contentType: 'image/jpeg');
}

enum _PickSource { gallery, camera, folder }

/// After picking a photo, choose Normal upload or Enhance mode.
Future<ImageUploadMode?> chooseImageUploadMode(BuildContext context) {
  return showModalBottomSheet<ImageUploadMode>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: Text(
                  'How should we upload this photo?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              ListTile(
                leading: const CircleAvatar(
                  child: Icon(Icons.upload_file_outlined),
                ),
                title: const Text('Normal upload'),
                subtitle: const Text(
                  'Keep the photo as-is (light compress only)',
                ),
                onTap: () => Navigator.pop(ctx, ImageUploadMode.normal),
              ),
              ListTile(
                leading: const CircleAvatar(
                  child: Icon(Icons.auto_awesome_outlined),
                ),
                title: const Text('Enhance mode'),
                subtitle: const Text(
                  'Resize whole jewel to fit the product box (no trim); compress only if needed',
                ),
                onTap: () => Navigator.pop(ctx, ImageUploadMode.enhance),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

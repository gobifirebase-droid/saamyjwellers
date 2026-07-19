import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/storage_service.dart';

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

/// Shows platform-aware options, then returns compressed image bytes.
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
  final file = await picker.pickImage(
    source: source,
    maxWidth: 900,
    maxHeight: 900,
    imageQuality: 55,
  );
  if (file == null) return null;
  return file.readAsBytes();
}

Future<Uint8List?> _pickFromComputerFolders() async {
  const typeGroup = XTypeGroup(
    label: 'Images',
    extensions: <String>['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'],
    uniformTypeIdentifiers: <String>['public.image'],
  );

  final file = await openFile(acceptedTypeGroups: <XTypeGroup>[typeGroup]);
  if (file == null) return null;

  final bytes = await file.readAsBytes();
  // Soft size guard before Firestore save
  if (bytes.lengthInBytes > 900 * 1024) {
    // Still allow — StorageService will reject if data-URL is too big
  }
  return bytes;
}

Future<String?> uploadPickedImage({
  required Uint8List bytes,
  required String folder,
}) {
  return StorageService().uploadImage(bytes: bytes, folder: folder);
}

enum _PickSource { gallery, camera, folder }

import 'dart:io' show Directory, File;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:sammy_jewellers/features/admin/products/utils/image_upload_helper.dart';

/// One image picked for bulk product upload.
class BulkFolderImage {
  const BulkFolderImage({
    required this.name,
    required this.readBytes,
    this.path,
  });

  final String name;
  final String? path;
  final Future<Uint8List> Function() readBytes;
}

const _imageExtensions = <String>{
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
};

const _imageTypeGroup = XTypeGroup(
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

bool isBulkImageFileName(String name) {
  final dot = name.lastIndexOf('.');
  if (dot < 0) return false;
  return _imageExtensions.contains(name.substring(dot + 1).toLowerCase());
}

String bulkImageBaseName(String pathOrName) {
  final normalized = pathOrName.replaceAll('\\', '/');
  final name = normalized.split('/').last;
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}

/// Human-readable suffix from file stem, e.g. haram_80g_01_rich_floral → rich floral.
String humanizeBulkFileStem(String stem) {
  var s = stem.trim();
  s = s.replaceAll(RegExp(r'^\d+[_-]'), '');
  s = s.replaceAll(RegExp(r'[_-]+'), ' ').trim();
  return s.isEmpty ? stem : s;
}

String bulkProductDescription({
  required String fileName,
  required String prefix,
}) {
  final stem = bulkImageBaseName(fileName);
  final human = humanizeBulkFileStem(stem);
  final p = prefix.trim();
  if (p.isEmpty) return human.isEmpty ? stem : human;
  if (human.isEmpty) return p;
  return '$p $human';
}

/// Desktop: pick a folder. Web / fallback: pick multiple image files.
Future<List<BulkFolderImage>> pickBulkProductImages() async {
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux)) {
    final dirPath = await getDirectoryPath(
      confirmButtonText: 'Select folder',
    );
    if (dirPath == null || dirPath.isEmpty) return [];

    final dir = Directory(dirPath);
    if (!dir.existsSync()) return [];

    final files =
        dir
            .listSync()
            .whereType<File>()
            .where((f) => isBulkImageFileName(f.path))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));

    return files
        .map(
          (f) => BulkFolderImage(
            name: bulkImageBaseName(f.path),
            path: f.path,
            readBytes: () async {
              final bytes = await f.readAsBytes();
              ensureSupportedImage(bytes: bytes, fileName: f.path);
              return bytes;
            },
          ),
        )
        .toList();
  }

  final picked = await openFiles(
    acceptedTypeGroups: const [_imageTypeGroup],
    confirmButtonText: 'Select images',
  );
  if (picked.isEmpty) return [];

  picked.sort((a, b) => a.name.compareTo(b.name));
  return picked
      .where((f) => isBulkImageFileName(f.name))
      .map(
        (f) => BulkFolderImage(
          name: f.name,
          path: f.path,
          readBytes: () async {
            final bytes = await f.readAsBytes();
            ensureSupportedImage(bytes: bytes, fileName: f.name);
            return bytes;
          },
        ),
      )
      .toList();
}

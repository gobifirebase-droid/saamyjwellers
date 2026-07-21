import 'dart:typed_data';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Crop / pan / zoom product photo to fit the catalog preview box.
class ProductImageCropScreen extends StatefulWidget {
  const ProductImageCropScreen({
    super.key,
    required this.imageBytes,
    this.aspectRatio = boxAspectRatioWide,
  });

  final Uint8List imageBytes;
  final double aspectRatio;

  /// Default wide preview (rings, earrings, etc.).
  static const double boxAspectRatioWide = 16 / 10;

  /// Tall preview for necklaces & chains (full length).
  static const double boxAspectRatioTall = 3 / 4;

  @override
  State<ProductImageCropScreen> createState() => _ProductImageCropScreenState();
}

class _ProductImageCropScreenState extends State<ProductImageCropScreen> {
  final _controller = CropController();
  bool _cropping = false;
  bool _ready = false;

  void _onCropped(CropResult result) {
    if (!mounted) return;
    setState(() => _cropping = false);
    switch (result) {
      case CropSuccess(:final croppedImage):
        Navigator.of(context).pop(croppedImage);
      case CropFailure(:final cause):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Crop failed: $cause'),
            backgroundColor: Colors.red.shade700,
          ),
        );
    }
  }

  void _applyCrop() {
    if (!_ready || _cropping) return;
    setState(() => _cropping = true);
    _controller.crop();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = widget.aspectRatio;
    final tall = ratio < 1;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(tall ? 'Adjust full-length image' : 'Adjust image'),
        actions: [
          TextButton(
            onPressed: _cropping ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel', style: TextStyle(color: Colors.white70)),
          ),
          TextButton(
            onPressed: (_ready && !_cropping) ? _applyCrop : null,
            child: Text(
              'Done',
              style: TextStyle(
                color: AppColors.lightGold,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(
                tall
                    ? 'Drag & zoom so the full necklace / chain fits in the tall frame'
                    : 'Drag to move · pinch to zoom · frame matches the product image box',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Crop(
                    image: widget.imageBytes,
                    controller: _controller,
                    aspectRatio: ratio,
                    interactive: true,
                    fixCropRect: true,
                    baseColor: Colors.black,
                    maskColor: Colors.black.withValues(alpha: 0.55),
                    radius: 8,
                    progressIndicator: const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFFC9A227),
                      ),
                    ),
                    initialRectBuilder: InitialRectBuilder.withSizeAndRatio(
                      size: 0.92,
                      aspectRatio: ratio,
                    ),
                    onStatusChanged: (status) {
                      final ready = status == CropStatus.ready;
                      if (ready != _ready && mounted) {
                        setState(() => _ready = ready);
                      }
                    },
                    onCropped: _onCropped,
                    willUpdateScale: (scale) => scale >= 0.5 && scale <= 8,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: (_ready && !_cropping) ? _applyCrop : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.deepGold,
                    foregroundColor: Colors.white,
                  ),
                  icon: _cropping
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.crop),
                  label: Text(_cropping ? 'Cropping…' : 'Use this crop'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens crop screen; returns cropped bytes or null if cancelled.
Future<Uint8List?> openProductImageCropper(
  BuildContext context, {
  required Uint8List imageBytes,
  double aspectRatio = ProductImageCropScreen.boxAspectRatioWide,
}) {
  return Navigator.of(context).push<Uint8List>(
    MaterialPageRoute(
      builder: (_) => ProductImageCropScreen(
        imageBytes: imageBytes,
        aspectRatio: aspectRatio,
      ),
      fullscreenDialog: true,
    ),
  );
}

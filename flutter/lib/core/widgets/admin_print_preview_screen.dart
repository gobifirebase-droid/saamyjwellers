import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/admin_page_scaffold.dart';

typedef PdfLayoutBuilder = Future<Uint8List> Function(PdfPageFormat format);

/// In-app PDF preview with print/share actions and a clear way back.
class AdminPrintPreviewScreen extends StatelessWidget {
  const AdminPrintPreviewScreen({
    super.key,
    required this.title,
    required this.fileName,
    required this.onLayout,
  });

  final String title;
  final String fileName;
  final PdfLayoutBuilder onLayout;

  static Future<void> open(
    BuildContext context, {
    required String title,
    required String fileName,
    required PdfLayoutBuilder onLayout,
  }) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AdminPrintPreviewScreen(
          title: title,
          fileName: fileName,
          onLayout: onLayout,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdminPageScaffold(
      title: title,
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Back'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.deepGold,
              side: const BorderSide(color: AppColors.deepGold),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
      ),
      body: PdfPreview(
        build: onLayout,
        pdfFileName: fileName,
        canChangeOrientation: false,
        canChangePageFormat: false,
        allowPrinting: true,
        allowSharing: true,
      ),
    );
  }
}

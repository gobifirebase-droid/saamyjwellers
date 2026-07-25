import 'package:cloud_firestore/cloud_firestore.dart';

/// Shared helpers for soft-delete (`deletedAt` on Firestore docs).
class SoftDelete {
  SoftDelete._();

  static DateTime? parseDeletedAt(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    if (raw is Timestamp) return raw.toDate();
    final s = raw.toString().trim();
    if (s.isEmpty) return null;
    return DateTime.tryParse(s);
  }

  static bool isDeleted(DateTime? deletedAt) => deletedAt != null;

  static Map<String, dynamic> markFields({String deletedBy = ''}) {
    return {
      'deletedAt': DateTime.now().toIso8601String(),
      if (deletedBy.trim().isNotEmpty) 'deletedBy': deletedBy.trim(),
    };
  }

  /// Clears soft-delete markers (restore to live lists).
  static Map<String, dynamic> restoreFields() {
    return {
      'deletedAt': FieldValue.delete(),
      'deletedBy': FieldValue.delete(),
    };
  }

  /// Builds `SJ-000123` from digit input (`123`, `000123`, or pasted `SJ-123`).
  static String productCodeFromDigits(String raw) {
    var digits = raw.trim().toUpperCase();
    if (digits.startsWith('SJ-')) {
      digits = digits.substring(3);
    } else if (digits.startsWith('SJ')) {
      digits = digits.substring(2);
    }
    digits = digits.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';
    if (digits.length > 6) {
      digits = digits.substring(digits.length - 6);
    }
    return 'SJ-${digits.padLeft(6, '0')}';
  }
}

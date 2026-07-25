import 'package:flutter/material.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';

/// App-bar / filter row: "Show deleted" (default off) + optional Clear trash.
class AdminShowDeletedBar extends StatelessWidget {
  const AdminShowDeletedBar({
    super.key,
    required this.showDeleted,
    required this.onChanged,
    this.onClearDeleted,
    this.clearEnabled = false,
  });

  final bool showDeleted;
  final ValueChanged<bool> onChanged;
  final VoidCallback? onClearDeleted;
  final bool clearEnabled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: showDeleted
          ? Colors.red.shade50
          : AppColors.champagne.withValues(alpha: 0.55),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            Checkbox(
              value: showDeleted,
              onChanged: (v) => onChanged(v ?? false),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(!showDeleted),
                child: Text(
                  showDeleted ? 'Showing deleted' : 'Show deleted',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: showDeleted ? Colors.red.shade800 : AppColors.burgundy,
                  ),
                ),
              ),
            ),
            if (showDeleted && onClearDeleted != null)
              TextButton.icon(
                onPressed: clearEnabled ? onClearDeleted : null,
                icon: const Icon(Icons.delete_forever, size: 18),
                label: const Text('Clear all'),
                style: TextButton.styleFrom(foregroundColor: Colors.red.shade800),
              ),
          ],
        ),
      ),
    );
  }
}

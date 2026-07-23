import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/data/models/product_model.dart';
import 'package:sammy_jewellers/features/catalog/catalog_filters.dart';

/// Opens the weight / audience / banner-type filter sheet used by the
/// catalog's "Filter" button.
Future<void> showCatalogFiltersSheet({
  required BuildContext context,
  required String? initialWeightPreset,
  required String? initialBannerType,
  required String? initialAudience,
  required ValueChanged<String?> onWeightPresetChanged,
  required ValueChanged<String?> onBannerTypeChanged,
  required ValueChanged<String?> onAudienceChanged,
  required VoidCallback onReset,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return _CatalogFiltersSheet(
        initialWeightPreset: initialWeightPreset,
        initialBannerType: initialBannerType,
        initialAudience: initialAudience,
        onWeightPresetChanged: onWeightPresetChanged,
        onBannerTypeChanged: onBannerTypeChanged,
        onAudienceChanged: onAudienceChanged,
        onReset: onReset,
      );
    },
  );
}

class _CatalogFiltersSheet extends StatefulWidget {
  const _CatalogFiltersSheet({
    required this.initialWeightPreset,
    required this.initialBannerType,
    required this.initialAudience,
    required this.onWeightPresetChanged,
    required this.onBannerTypeChanged,
    required this.onAudienceChanged,
    required this.onReset,
  });

  final String? initialWeightPreset;
  final String? initialBannerType;
  final String? initialAudience;
  final ValueChanged<String?> onWeightPresetChanged;
  final ValueChanged<String?> onBannerTypeChanged;
  final ValueChanged<String?> onAudienceChanged;
  final VoidCallback onReset;

  @override
  State<_CatalogFiltersSheet> createState() => _CatalogFiltersSheetState();
}

class _CatalogFiltersSheetState extends State<_CatalogFiltersSheet> {
  late String? _weightPreset;
  late String? _bannerType;
  late String? _audience;

  @override
  void initState() {
    super.initState();
    _weightPreset = widget.initialWeightPreset;
    _bannerType = widget.initialBannerType;
    _audience = widget.initialAudience;
  }

  void _reset() {
    setState(() {
      _weightPreset = null;
      _bannerType = null;
      _audience = null;
    });
    widget.onReset();
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.deepGold,
      backgroundColor: Colors.white,
      side: BorderSide(
        color: selected
            ? AppColors.deepGold
            : AppColors.gold.withValues(alpha: 0.45),
      ),
      labelStyle: TextStyle(
        color: selected ? Colors.white : AppColors.charcoal,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Text(
                      'Filters',
                      style: GoogleFonts.cinzel(
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                    const Spacer(),
                    TextButton(onPressed: _reset, child: const Text('Reset')),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Weight',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _filterChip(
                      label: 'All',
                      selected: _weightPreset == null,
                      onTap: () {
                        setState(() => _weightPreset = null);
                        widget.onWeightPresetChanged(null);
                      },
                    ),
                    for (final choice in WeightPresets.choices)
                      _filterChip(
                        label: choice.label,
                        selected: _weightPreset == choice.id,
                        onTap: () {
                          setState(() => _weightPreset = choice.id);
                          widget.onWeightPresetChanged(choice.id);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'For',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _filterChip(
                      label: 'All',
                      selected: _audience == null,
                      onTap: () {
                        setState(() => _audience = null);
                        widget.onAudienceChanged(null);
                      },
                    ),
                    for (final a in ProductAudience.values)
                      _filterChip(
                        label: a.label,
                        selected: _audience == a.code,
                        onTap: () {
                          setState(() => _audience = a.code);
                          widget.onAudienceChanged(a.code);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'Banner type',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _filterChip(
                      label: 'All',
                      selected: _bannerType == null,
                      onTap: () {
                        setState(() => _bannerType = null);
                        widget.onBannerTypeChanged(null);
                      },
                    ),
                    for (final type in ProductBannerType.bannerChoices)
                      _filterChip(
                        label: type,
                        selected: _bannerType == type,
                        onTap: () {
                          setState(() => _bannerType = type);
                          widget.onBannerTypeChanged(type);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.deepGold,
                    minimumSize: const Size.fromHeight(44),
                  ),
                  child: const Text('Done'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

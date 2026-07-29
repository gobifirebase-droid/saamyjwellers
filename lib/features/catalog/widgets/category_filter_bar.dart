import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sj_app/core/theme/app_theme.dart';

/// Pinned sliver header: "Product catalog" title, the wrapping category
/// chip box, and the Filter / Sort row. Stays visible while the grid below
/// scrolls away.
class CategoryFilterBarDelegate extends SliverPersistentHeaderDelegate {
  CategoryFilterBarDelegate({
    required this.categories,
    required this.filteredCount,
    required this.selectedCategory,
    required this.hasExtraFilters,
    required this.hasActiveSort,
    required this.weightSort,
    required this.onCategorySelected,
    required this.onOpenFilters,
    required this.onWeightSortChanged,
  });

  final List<String> categories;
  final int filteredCount;
  final String selectedCategory;
  final bool hasExtraFilters;
  final bool hasActiveSort;
  final String weightSort;
  final ValueChanged<String> onCategorySelected;
  final VoidCallback onOpenFilters;
  final ValueChanged<String> onWeightSortChanged;

  /// Title + 2-row category chips + Filter/Sort row.
  static const _extent = 142.0;

  @override
  double get minExtent => _extent;

  @override
  double get maxExtent => _extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return SizedBox(
      height: maxExtent,
      width: double.infinity,
      child: Material(
        color: AppColors.softGoldBg,
        elevation: overlapsContent ? 2 : 0,
        shadowColor: AppColors.gold.withValues(alpha: 0.25),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SectionLabel(
                title: 'Product catalog',
                trailing: '$filteredCount designs',
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 70,
                child: _CategoryChipBox(
                  categories: categories,
                  selected: selectedCategory,
                  onSelected: onCategorySelected,
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 34,
                child: Row(
                  children: [
                    Badge(
                      isLabelVisible: hasExtraFilters,
                      smallSize: 8,
                      child: OutlinedButton.icon(
                        onPressed: onOpenFilters,
                        icon: const Icon(Icons.tune, size: 16),
                        label: const Text(
                          'Filter',
                          style: TextStyle(fontSize: 12),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.deepGold,
                          side: BorderSide(
                            color: AppColors.gold.withValues(alpha: 0.65),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          visualDensity: VisualDensity.compact,
                          minimumSize: const Size(0, 34),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Badge(
                      isLabelVisible: hasActiveSort,
                      smallSize: 8,
                      child: PopupMenuButton<String>(
                        tooltip: 'Sort',
                        initialValue: weightSort,
                        onSelected: onWeightSortChanged,
                        offset: const Offset(0, 36),
                        itemBuilder: (context) => const [
                          PopupMenuItem(
                            value: 'none',
                            child: Text('Default'),
                          ),
                          PopupMenuItem(
                            value: 'asc',
                            child: Text('Weight: low → high'),
                          ),
                          PopupMenuItem(
                            value: 'desc',
                            child: Text('Weight: high → low'),
                          ),
                          PopupMenuItem(
                            value: 'id_asc',
                            child: Text('Product ID: A → Z'),
                          ),
                          PopupMenuItem(
                            value: 'id_desc',
                            child: Text('Product ID: Z → A'),
                          ),
                        ],
                        child: Container(
                          height: 34,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppColors.gold.withValues(alpha: 0.65),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.sort,
                                size: 16,
                                color: AppColors.deepGold,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                hasActiveSort ? 'Sort ✓' : 'Sort',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.deepGold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant CategoryFilterBarDelegate oldDelegate) {
    return filteredCount != oldDelegate.filteredCount ||
        selectedCategory != oldDelegate.selectedCategory ||
        hasExtraFilters != oldDelegate.hasExtraFilters ||
        hasActiveSort != oldDelegate.hasActiveSort ||
        weightSort != oldDelegate.weightSort ||
        !_listEquals(categories, oldDelegate.categories);
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: AppColors.deepGold,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.cinzel(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.charcoal,
              letterSpacing: 0.4,
            ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.deepGold,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}

/// Shows all category chips in a wrapping box (up to ~2 rows).
class _CategoryChipBox extends StatelessWidget {
  const _CategoryChipBox({
    required this.categories,
    required this.selected,
    required this.onSelected,
  });

  final List<String> categories;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final selectedSafe =
        categories.contains(selected) ? selected : categories.first;

    return Container(
      width: double.infinity,
      height: double.infinity,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.5),
        ),
      ),
      child: Wrap(
        spacing: 5,
        runSpacing: 5,
        children: [
          for (final cat in categories)
            Material(
              color: cat == selectedSafe ? AppColors.deepGold : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: cat == selectedSafe
                      ? AppColors.deepGold
                      : AppColors.gold.withValues(alpha: 0.5),
                ),
              ),
              child: InkWell(
                onTap: () => onSelected(cat),
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  child: Text(
                    cat,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                      color: cat == selectedSafe
                          ? Colors.white
                          : AppColors.charcoal,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

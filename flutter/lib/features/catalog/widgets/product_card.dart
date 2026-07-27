import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/product_image.dart';
import 'package:sammy_jewellers/data/models/catalog_display_settings.dart';
import 'package:sammy_jewellers/data/models/product_model.dart';
import 'package:sammy_jewellers/data/repositories/product_repository.dart';

/// A single catalog grid tile: image, purity/category badges, the
/// admin-configurable detail lines, the coins-only 916/24ct price toggle
/// and the Add/Buy (online) or Enquire (offline) actions.
class ProductCard extends StatefulWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.rates,
    required this.display,
    required this.onlineMode,
    required this.onAdd,
    required this.onBuy,
    required this.onEnquire,
    this.showEdit = false,
    this.showDelete = false,
    this.onEdit,
    this.onDelete,
  });

  final ProductModel product;
  final MetalRates rates;
  final CatalogDisplaySettings display;
  final bool onlineMode;
  final VoidCallback onAdd;
  final VoidCallback onBuy;
  final VoidCallback onEnquire;
  final bool showEdit;
  final bool showDelete;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  State<ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<ProductCard> {
  /// Per-card toggle: false = 916 (default), true = 24ct.
  bool _priceAs24ct = false;

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final rates = widget.rates;
    final display = widget.display;
    final tall = ProductCatalog.isFullLengthCategory(product.category);
    final isCoin = ProductCatalog.categoriesMatch(product.category, 'Coins');
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    // 916/24ct switch is only meaningful for coins (available in both).
    final double total;
    if (isCoin) {
      total = product.catalogPriceFor(rates, pure24: _priceAs24ct);
    } else {
      final d = product.discountPercent.clamp(0, 100);
      total = product.priceFromRates(rates) * (1 - d / 100);
    }
    final rateLabel = _priceAs24ct ? '24ct' : '916';
    final showTotal = display.isVisible(CatalogDisplaySettings.total);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white,
            AppColors.champagne.withValues(alpha: 0.65),
          ],
        ),
        border: Border.all(color: AppColors.gold, width: 1.3),
        boxShadow: [
          BoxShadow(
            color: AppColors.gold.withValues(alpha: 0.28),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: AppColors.softGoldBg.withValues(alpha: 0.55),
                    child: ProductCatalogImage(
                      imageUrl: product.imageUrl,
                      fullImageUrl: product.fullImageUrl,
                      emoji: product.imageEmoji,
                      productLabel: product.displayProductId,
                      borderRadius: 0,
                      previewFit: tall ? BoxFit.contain : BoxFit.cover,
                      hoverLikePreview: product.hoverLikePreview,
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      height: 4,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.deepGold,
                            AppColors.lightGold,
                            AppColors.deepGold,
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppColors.deepGold, AppColors.richGold],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      child: Text(
                        ProductBannerType.isNormal(product.bannerType)
                            ? product.category
                            : product.bannerType,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.gold),
                      ),
                      child: Text(
                        product.purityBadge,
                        style: const TextStyle(
                          color: AppColors.deepGold,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: 220,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (display.isVisible(CatalogDisplaySettings.productId))
                        _ProductDetailLine(
                          label: 'Product id',
                          value: product.displayProductId,
                        ),
                      if (display
                              .isVisible(CatalogDisplaySettings.description) &&
                          product.description.trim().isNotEmpty)
                        _ProductDetailLine(
                          label: 'Description',
                          value: product.description.trim(),
                        ),
                      if (display.isVisible(CatalogDisplaySettings.category))
                        _ProductDetailLine(
                          label: 'Category',
                          value: product.category,
                        ),
                      if (display.isVisible(CatalogDisplaySettings.forAudience))
                        _ProductDetailLine(
                          label: 'For',
                          value: product.forLabel,
                        ),
                      if (display.isVisible(CatalogDisplaySettings.weight))
                        _ProductDetailLine(
                          label: 'Weight',
                          value: '${product.weightGrams.toStringAsFixed(1)}g',
                        ),
                      if (display.isVisible(CatalogDisplaySettings.purity))
                        _ProductDetailLine(
                          label: 'Purity',
                          value: product.purityDisplay,
                        ),
                      if (display.isVisible(CatalogDisplaySettings.metal))
                        _ProductDetailLine(
                          label: 'Metal',
                          value: product.metal,
                        ),
                      if (display.isVisible(CatalogDisplaySettings.wastage))
                        _ProductDetailLine(
                          label: 'Wastage',
                          value:
                              '${product.wastagePercent.toStringAsFixed(0)}%',
                        ),
                      if (display.isVisible(CatalogDisplaySettings.discount))
                        _ProductDetailLine(
                          label: 'Discount',
                          value:
                              '${product.discountPercent.toStringAsFixed(0)}%',
                        ),
                      if (display.isVisible(CatalogDisplaySettings.making))
                        _ProductDetailLine(
                          label: 'Making charges',
                          value: currency.format(product.makingCharges),
                        ),
                      if (display.isVisible(CatalogDisplaySettings.bannerType))
                        _ProductDetailLine(
                          label: 'Banner',
                          value: ProductBannerType.normalize(product.bannerType),
                        ),
                      if (showTotal) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  isCoin ? 'Total ($rateLabel)' : 'Total',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                    color: AppColors.deepGold,
                                  ),
                                ),
                              ),
                              if (isCoin) ...[
                                Text(
                                  '916',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: _priceAs24ct
                                        ? Colors.black38
                                        : AppColors.deepGold,
                                  ),
                                ),
                                SizedBox(
                                  height: 24,
                                  width: 34,
                                  child: Transform.scale(
                                    scale: 0.65,
                                    child: Switch.adaptive(
                                      value: _priceAs24ct,
                                      onChanged: (v) =>
                                          setState(() => _priceAs24ct = v),
                                      activeThumbColor: AppColors.deepGold,
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                  ),
                                ),
                                Text(
                                  '24ct',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: _priceAs24ct
                                        ? AppColors.deepGold
                                        : Colors.black38,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        Text(
                          currency.format(total),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                            color: AppColors.deepGold,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          if (widget.showEdit && widget.onEdit != null) ...[
                            Expanded(
                              child: OutlinedButton(
                                onPressed: widget.onEdit,
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 36),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  side: const BorderSide(
                                    color: AppColors.deepGold,
                                  ),
                                  foregroundColor: AppColors.deepGold,
                                ),
                                child: const Text(
                                  'Edit',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          if (widget.showDelete && widget.onDelete != null) ...[
                            SizedBox(
                              width: 36,
                              height: 36,
                              child: OutlinedButton(
                                onPressed: widget.onDelete,
                                style: OutlinedButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(36, 36),
                                  side: BorderSide(color: Colors.red.shade300),
                                  foregroundColor: Colors.red.shade700,
                                ),
                                child: const Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          if (widget.onlineMode) ...[
                            Expanded(
                              child: OutlinedButton(
                                onPressed: widget.onAdd,
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 36),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  side: const BorderSide(
                                    color: AppColors.deepGold,
                                  ),
                                ),
                                child: const Text(
                                  'Add',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: widget.onBuy,
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size(0, 36),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  backgroundColor: AppColors.deepGold,
                                ),
                                child: const Text(
                                  'Buy',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                            ),
                          ] else
                            Expanded(
                              child: ElevatedButton(
                                onPressed: widget.onEnquire,
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size(0, 36),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  backgroundColor: AppColors.deepGold,
                                ),
                                child: const Text(
                                  'Enquire',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductDetailLine extends StatelessWidget {
  const _ProductDetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: RichText(
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        text: TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12,
                color: AppColors.charcoal,
              ),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 12,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../controllers/auth_controller.dart';
import '../controllers/cart_controller.dart';
import '../models/banner_model.dart';
import '../models/catalog_display_settings.dart';
import '../models/product_model.dart';
import '../models/shop_settings.dart';
import '../services/banner_service.dart';
import '../services/product_service.dart';
import '../theme/app_theme.dart';
import '../utils/auth_gate.dart';
import '../widgets/banner_marquee.dart';
import '../widgets/branded_info_dialog.dart';
import '../widgets/branded_loading.dart';
import '../widgets/product_image.dart';
import '../widgets/sammy_logo.dart';
import 'admin/admin_home_screen.dart';
import 'admin/admin_product_form_screen.dart';
import 'cart_screen.dart';
import 'login_screen.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  late final ProductService _productService = ProductService();
  late final BannerService _bannerService = BannerService();
  Future<void>? _seedFuture;
  bool _adminRedirecting = false;

  String _category = 'All';
  String? _bannerTypeFilter;
  RangeValues _weightRange = const RangeValues(0, 2000);
  bool _filtersExpanded = false;
  /// UI label "Bestseller" — filters products with bannerType Best Sellers.
  bool _bestSellerOnly = false;
  static const int _batchSize = 16;
  int _visibleCount = _batchSize;
  int _filteredLen = 0;
  /// Stable shuffle for current filter set (avoids newest-first bias).
  String? _shuffleKey;
  List<ProductModel> _shuffledCache = const [];
  final _shuffleRandom = Random();

  static const double _weightMax = 2000;

  Future<void> get _ensureSeeded {
    return _seedFuture ??= () async {
      await _productService.seedIfEmpty();
      await _bannerService.seedIfEmpty();
    }();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_ensureSeeded);
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification is! ScrollUpdateNotification) return false;
    final metrics = notification.metrics;
    if (!metrics.hasPixels || !metrics.hasContentDimensions) return false;
    if (metrics.pixels >= metrics.maxScrollExtent - 280) {
      _loadMore();
    }
    return false;
  }

  void _loadMore() {
    if (_visibleCount >= _filteredLen) return;
    setState(() {
      final next = _visibleCount + _batchSize;
      _visibleCount = next > _filteredLen ? _filteredLen : next;
    });
  }

  void _resetVisible() => _visibleCount = _batchSize;

  Future<void> _openSignIn() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  Future<void> _logout() async {
    await context.read<AuthController>().logout();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Signed out')),
    );
  }

  Future<void> _addToCart(ProductModel product) async {
    context.read<CartController>().add(product);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${product.displayProductId} added to cart'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  Future<void> _buyProduct(ProductModel product) async {
    final ok = await ensureLoggedInForOrder(context);
    if (!ok || !mounted) return;
    context.read<CartController>().add(product);
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const CartScreen()),
    );
  }

  Future<void> _deleteProduct(ProductModel product) async {
    final ok = await confirmDeleteProductDialog(context, product);
    if (!ok || !mounted) return;
    await _productService.deleteProduct(product.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${product.displayProductId} deleted')),
    );
  }

  List<ProductModel> _applyFilters(List<ProductModel> products) {
    final bannerFilter = _bannerTypeFilter;
    return products.where((p) {
      // Home catalog: all products. Banner tap: only matching banner type.
      final bannerOk = bannerFilter == null ||
          ProductBannerType.matches(p.bannerType, bannerFilter);
      final catOk = _category == 'All' ||
          ProductService.categoriesMatch(p.category, _category);
      final weightOk = p.weightGrams >= _weightRange.start &&
          p.weightGrams <= _weightRange.end;
      final bestSellerOk = !_bestSellerOnly ||
          ProductBannerType.normalize(p.bannerType) ==
              ProductBannerType.bestSellers;
      if (!bannerOk) return false;
      // In banner mode, skip category/weight — show collection only.
      if (bannerFilter != null) return true;
      return catOk && weightOk && bestSellerOk;
    }).toList();
  }

  /// Shuffle once per filter result set so newest uploads are not first.
  List<ProductModel> _shuffleForDisplay(List<ProductModel> filtered) {
    final key = [
      _category,
      _bannerTypeFilter ?? '',
      _bestSellerOnly ? '1' : '0',
      '${_weightRange.start}-${_weightRange.end}',
      ...filtered.map((p) => p.id),
    ].join('|');
    if (_shuffleKey == key && _shuffledCache.length == filtered.length) {
      return _shuffledCache;
    }
    _shuffleKey = key;
    final next = List<ProductModel>.from(filtered)..shuffle(_shuffleRandom);
    _shuffledCache = next;
    return next;
  }

  void _onBannerTap(BannerModel banner) {
    final type = ProductBannerType.normalize(banner.type);
    if (ProductBannerType.isNormal(type)) return;
    setState(() {
      _bannerTypeFilter = type;
      _visibleCount = _batchSize;
    });
  }

  void _goHome() {
    setState(() {
      _bannerTypeFilter = null;
      _category = 'All';
      _filtersExpanded = false;
      _bestSellerOnly = false;
      _weightRange = const RangeValues(0, _weightMax);
      _visibleCount = _batchSize;
    });
  }

  List<ProductModel> _visibleSlice(List<ProductModel> filtered) {
    if (filtered.isEmpty) return const [];
    final count =
        _visibleCount > filtered.length ? filtered.length : _visibleCount;
    if (count <= 0) return const [];
    return filtered.sublist(0, count);
  }

  Future<void> _showContactUs() async {
    await showBrandedInfoDialog(
      context: context,
      title: 'Contact Us',
      body: const ContactInfoBody(),
    );
  }

  Future<void> _showAboutUs() async {
    await showBrandedInfoDialog(
      context: context,
      title: 'About Us',
      body: const AboutInfoBody(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user;
    final auth = context.watch<AuthController>();
    final isAdmin = auth.isAdmin;
    final cart = context.watch<CartController>();

    if (auth.shouldShowAdminShell) {
      if (!_adminRedirecting) {
        _adminRedirecting = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const AdminHomeScreen()),
            (_) => false,
          );
        });
      }
      return const Scaffold(
        body: BrandedLoading(message: 'Loading...'),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.champagne,
      floatingActionButton: _bannerTypeFilter == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _goHome,
              backgroundColor: AppColors.deepGold,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.arrow_back),
              label: const Text('All products'),
            ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CatalogHeaderBar(
                    cartCount: cart.itemCount,
                    isAdmin: isAdmin,
                    isSignedIn: user != null,
                    userName: user?.name,
                    onContact: _showContactUs,
                    onAbout: _showAboutUs,
                    onCart: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const CartScreen()),
                      );
                    },
                    onSignIn: _openSignIn,
                    onAdmin: () async {
                      await context.read<AuthController>().switchToAdminMode();
                      if (!context.mounted) return;
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(
                          builder: (_) => const AdminHomeScreen(),
                        ),
                        (_) => false,
                      );
                    },
                    onLogout: _logout,
                  ),
                  const SizedBox(height: 4),
                  _MetalRatesStrip(
                    service: _productService,
                    compact: true,
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<ShopSettings>(
              stream: _productService.watchShopSettings(),
              builder: (context, shopSnap) {
                final onlineMode = shopSnap.data?.onlineMode ?? true;
                return StreamBuilder<CatalogDisplaySettings>(
              stream: _productService.watchCatalogDisplaySettings(),
              builder: (context, displaySnap) {
                final display =
                    displaySnap.data ?? CatalogDisplaySettings.defaults();
                return StreamBuilder<MetalRates>(
              stream: _productService.watchRates(),
              builder: (context, ratesSnap) {
                final rates = ratesSnap.data ?? MetalRates.defaults();
                return StreamBuilder<List<ProductModel>>(
              stream: _productService.watchProducts(),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting &&
                    !snap.hasData) {
                  return const BrandedLoading(message: 'Loading...');
                }
                if (snap.hasError) {
                  return Center(child: Text('Error: ${snap.error}'));
                }

                final all = snap.data ?? [];
                final filtered = _shuffleForDisplay(_applyFilters(all));
                _filteredLen = filtered.length;
                final visibleItems = _visibleSlice(filtered);
                final hasMore = visibleItems.length < filtered.length;

                return Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.softGoldBg,
                        AppColors.cream,
                        AppColors.ivory,
                      ],
                    ),
                  ),
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScrollNotification,
                    child: CustomScrollView(
                      slivers: [
                        // banner + catalog continue below — unchanged structure
                        SliverToBoxAdapter(
                          child: StreamBuilder<List<BannerModel>>(
                            stream: _bannerService.watchActiveBanners(),
                            builder: (context, bannerSnap) {
                              final banners = bannerSnap.data ?? [];
                              if (banners.isEmpty) {
                                return const SizedBox(height: 8);
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: BannerMarquee(
                                  banners: banners,
                                  height: 148,
                                  onBannerTap: _onBannerTap,
                                ),
                              );
                            },
                          ),
                        ),
                        if (_bannerTypeFilter != null) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                        child: Material(
                          color: Colors.white,
                          elevation: 1,
                          borderRadius: BorderRadius.circular(14),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.campaign_outlined,
                                      color: AppColors.deepGold,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _bannerTypeFilter!,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 16,
                                          color: AppColors.deepGold,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${filtered.length} designs',
                                      style: const TextStyle(
                                        color: Colors.black54,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  height: 42,
                                  child: ElevatedButton.icon(
                                    onPressed: _goHome,
                                    icon: const Icon(Icons.arrow_back, size: 18),
                                    label: const Text('Back to all products'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.deepGold,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ] else ...[
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _SectionLabel(
                        title: 'Product catalog',
                        trailing: '${filtered.length} designs',
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: ProductService.categories.map((cat) {
                          final selected = cat == _category;
                          return FilterChip(
                            label: Text(cat),
                            selected: selected,
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 0,
                            ),
                            labelPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                            ),
                            onSelected: (_) => setState(() {
                              _category = cat;
                              _resetVisible();
                            }),
                            selectedColor: AppColors.deepGold,
                            backgroundColor: Colors.white,
                            side: BorderSide(
                              color: selected
                                  ? AppColors.deepGold
                                  : AppColors.gold.withValues(alpha: 0.45),
                            ),
                            labelStyle: TextStyle(
                              color: selected
                                  ? Colors.white
                                  : AppColors.charcoal,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Row(
                        children: [
                          TextButton.icon(
                            onPressed: () => setState(
                              () => _filtersExpanded = !_filtersExpanded,
                            ),
                            icon: Icon(
                              _filtersExpanded
                                  ? Icons.expand_less
                                  : Icons.tune,
                            ),
                            label: const Text('Filter by weight'),
                          ),
                          const Spacer(),
                          Text(
                            '${filtered.length} items',
                            style: const TextStyle(color: Colors.black54),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_filtersExpanded)
                    SliverToBoxAdapter(
                      child: _FilterPanel(
                        weightRange: _weightRange,
                        bestSellerOnly: _bestSellerOnly,
                        onWeightChanged: (v) => setState(() {
                          _weightRange = v;
                          _resetVisible();
                        }),
                        onBestSellerChanged: (v) => setState(() {
                          _bestSellerOnly = v;
                          _resetVisible();
                        }),
                        onReset: () => setState(() {
                          _weightRange = const RangeValues(0, _weightMax);
                          _bestSellerOnly = false;
                          _resetVisible();
                        }),
                      ),
                    ),
                  ],
                  if (filtered.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _bannerTypeFilter != null
                                ? 'No products linked to $_bannerTypeFilter yet.\nAssign this banner type on products in Admin.'
                                : 'No products yet.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    )
                  else ...[
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      sliver: Builder(
                        builder: (context) {
                          final tallCategory =
                              ProductService.isFullLengthCategory(_category) ||
                                  (_category == 'All' &&
                                      visibleItems.any(
                                        (p) => ProductService
                                            .isFullLengthCategory(p.category),
                                      ));
                          // Card height scales with how many labels admin enabled.
                          final aspect = display.catalogAspectRatio(
                            tallCategory: tallCategory,
                          );
                          final maxExtent = tallCategory ? 320.0 : 280.0;
                          return SliverGrid(
                            gridDelegate:
                                SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: maxExtent,
                              childAspectRatio: aspect,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final product = visibleItems[index];
                                return _ProductCard(
                                  key: ValueKey(product.id),
                                  product: product,
                                  rates: rates,
                                  display: display,
                                  showEdit: isAdmin,
                                  showDelete: isAdmin,
                                  onAdd: () => _addToCart(product),
                                  onBuy: () => _buyProduct(product),
                                  buyLabel: onlineMode ? 'Buy' : 'Interest',
                                  onEdit: isAdmin
                                      ? () async {
                                          await Navigator.of(context).push(
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  AdminProductFormScreen(
                                                product: product,
                                              ),
                                            ),
                                          );
                                        }
                                      : null,
                                  onDelete: isAdmin
                                      ? () => _deleteProduct(product)
                                      : null,
                                );
                              },
                              childCount: visibleItems.length,
                            ),
                          );
                        },
                      ),
                    ),
                    if (hasMore)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(16, 8, 16, 28),
                          child: Center(
                            child: SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        ),
                      )
                    else
                      const SliverToBoxAdapter(child: SizedBox(height: 24)),
                  ],
                ],
                    ),
                  ),
                );
              },
            );
              },
            );
              },
            );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _WelcomeHeader extends StatelessWidget {
  const _WelcomeHeader({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, AppColors.champagne, AppColors.softGoldBg],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.65)),
        boxShadow: [
          BoxShadow(
            color: AppColors.gold.withValues(alpha: 0.2),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Transform.translate(
            offset: const Offset(-6, 0),
            child: Container(
              width: 164,
              height: 164,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.lightGold, AppColors.deepGold],
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.deepGold.withValues(alpha: 0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(3),
              child: ClipOval(
                child: ColoredBox(
                  color: const Color(0xFFF5E6C8),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final dpr = MediaQuery.devicePixelRatioOf(context);
                      final px = (constraints.maxWidth * dpr).round().clamp(
                            200,
                            1200,
                          );
                      return Image.asset(
                        'assets/images/founder_portrait.png',
                        fit: BoxFit.cover,
                        alignment: const Alignment(0, -0.12),
                        filterQuality: FilterQuality.high,
                        isAntiAlias: true,
                        cacheWidth: px,
                        cacheHeight: px,
                        gaplessPlayback: true,
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 42,
                  height: 3,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: const LinearGradient(
                      colors: [AppColors.deepGold, AppColors.lightGold],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cinzel(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.deepGold,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.gold,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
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

class _MetalRatesStrip extends StatelessWidget {
  const _MetalRatesStrip({
    required this.service,
    this.compact = false,
  });

  final ProductService service;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

    return StreamBuilder<MetalRates>(
      stream: service.watchRates(),
      builder: (context, snap) {
        final rates = snap.data ?? MetalRates.defaults();
        final updated =
            DateFormat('dd MMM, hh:mm a').format(rates.updatedAt);

        return Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 0 : 12,
            compact ? 0 : 10,
            compact ? 0 : 12,
            0,
          ),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(compact ? 12 : 16),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF7A6210),
                  AppColors.deepGold,
                  AppColors.richGold,
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.gold.withValues(alpha: 0.28),
                  blurRadius: compact ? 8 : 14,
                  offset: const Offset(0, 3),
                ),
              ],
              border: Border.all(
                color: AppColors.lightGold.withValues(alpha: 0.55),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    compact ? 8 : 14,
                    compact ? 4 : 10,
                    compact ? 8 : 14,
                    compact ? 2 : 6,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.trending_up_rounded,
                        color: AppColors.lightGold,
                        size: compact ? 13 : 18,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          compact
                              ? 'TODAY\'S RATE'
                              : 'TODAY\'S GOLD & SILVER RATE',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.cinzel(
                            color: Colors.white,
                            fontSize: compact ? 9 : 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: compact ? 0.6 : 1.2,
                          ),
                        ),
                      ),
                      Text(
                        updated,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: compact ? 8 : 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: double.infinity,
                  margin: EdgeInsets.fromLTRB(
                    compact ? 5 : 8,
                    0,
                    compact ? 5 : 8,
                    compact ? 5 : 8,
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 4 : 10,
                    vertical: compact ? 4 : 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(compact ? 8 : 12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _RateChip(
                          label: '24ct',
                          value:
                              '${currency.format(rates.gold24kPerGram > 0 ? rates.gold24kPerGram : rates.gold22kPerGram * 24 / 22)}/g',
                          light: true,
                          compact: compact,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: compact ? 22 : 34,
                        color: Colors.white24,
                      ),
                      Expanded(
                        child: _RateChip(
                          label: '22ct',
                          value: '${currency.format(rates.gold22kPerGram)}/g',
                          light: true,
                          compact: compact,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: compact ? 22 : 34,
                        color: Colors.white24,
                      ),
                      Expanded(
                        child: _RateChip(
                          label: '18ct',
                          value: '${currency.format(rates.gold18kPerGram)}/g',
                          light: true,
                          compact: compact,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: compact ? 22 : 34,
                        color: Colors.white24,
                      ),
                      Expanded(
                        child: _RateChip(
                          label: 'Silver',
                          value: '${currency.format(rates.silverPerGram)}/g',
                          light: true,
                          compact: compact,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RateChip extends StatelessWidget {
  const _RateChip({
    required this.label,
    required this.value,
    this.light = false,
    this.compact = false,
  });

  final String label;
  final String value;
  final bool light;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: compact ? 8 : 10,
              color: light ? AppColors.lightGold : Colors.black54,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: compact ? 0 : 2),
          Text(
            value,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 9 : 12,
              fontWeight: FontWeight.w800,
              color: light ? Colors.white : AppColors.deepGold,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterPanel extends StatelessWidget {
  const _FilterPanel({
    required this.weightRange,
    required this.bestSellerOnly,
    required this.onWeightChanged,
    required this.onBestSellerChanged,
    required this.onReset,
  });

  final RangeValues weightRange;
  final bool bestSellerOnly;
  final ValueChanged<RangeValues> onWeightChanged;
  final ValueChanged<bool> onBestSellerChanged;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    'Weight (grams)',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  TextButton(onPressed: onReset, child: const Text('Reset')),
                ],
              ),
              RangeSlider(
                values: RangeValues(
                  weightRange.start.clamp(0, _CatalogScreenState._weightMax),
                  weightRange.end.clamp(0, _CatalogScreenState._weightMax),
                ),
                min: 0,
                max: _CatalogScreenState._weightMax,
                divisions: 100,
                labels: RangeLabels(
                  '${weightRange.start.toStringAsFixed(1)}g',
                  '${weightRange.end.toStringAsFixed(1)}g',
                ),
                activeColor: AppColors.gold,
                onChanged: onWeightChanged,
              ),
              Text(
                '${weightRange.start.toStringAsFixed(1)}g – ${weightRange.end.toStringAsFixed(1)}g',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 4),
              FilterChip(
                label: const Text('Bestseller'),
                selected: bestSellerOnly,
                showCheckmark: false,
                onSelected: onBestSellerChanged,
                selectedColor: AppColors.deepGold,
                backgroundColor: Colors.white,
                side: BorderSide(
                  color: bestSellerOnly
                      ? AppColors.deepGold
                      : AppColors.gold.withValues(alpha: 0.45),
                ),
                labelStyle: TextStyle(
                  color: bestSellerOnly ? Colors.white : AppColors.charcoal,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductCard extends StatefulWidget {
  const _ProductCard({
    super.key,
    required this.product,
    required this.rates,
    required this.display,
    required this.onAdd,
    required this.onBuy,
    this.buyLabel = 'Buy',
    this.onEdit,
    this.onDelete,
    this.showEdit = false,
    this.showDelete = false,
  });

  final ProductModel product;
  final MetalRates rates;
  final CatalogDisplaySettings display;
  final VoidCallback onAdd;
  final VoidCallback onBuy;
  final String buyLabel;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final bool showEdit;
  final bool showDelete;

  @override
  State<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<_ProductCard> {
  /// Per-card toggle: false = 916 (default), true = 24ct.
  bool _priceAs24ct = false;

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final rates = widget.rates;
    final display = widget.display;
    final tall = ProductService.isFullLengthCategory(product.category);
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final total = product.catalogPriceFor(rates, pure24: _priceAs24ct);
    final rateLabel = _priceAs24ct ? '24ct' : '916';
    final showTotal = display.isVisible(CatalogDisplaySettings.total);
    final detailWeight =
        (display.visibleCount + (showTotal ? 1 : 0)).clamp(2, 12);
    final imageFlex = tall ? 7 : (10 - (detailWeight ~/ 3)).clamp(4, 7);
    final detailFlex = tall ? 4 : (3 + (detailWeight ~/ 3)).clamp(3, 6);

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
              flex: imageFlex,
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
            Expanded(
              flex: detailFlex,
              child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (display.isVisible(CatalogDisplaySettings.productId))
                    _ProductDetailLine(
                      label: 'Product id',
                      value: product.displayProductId,
                    ),
                  if (display.isVisible(CatalogDisplaySettings.description) &&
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
                      value: '${product.wastagePercent.toStringAsFixed(0)}%',
                    ),
                  if (display.isVisible(CatalogDisplaySettings.discount))
                    _ProductDetailLine(
                      label: 'Discount',
                      value: '${product.discountPercent.toStringAsFixed(0)}%',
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
                            'Total ($rateLabel)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              color: AppColors.deepGold,
                            ),
                          ),
                        ),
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
                  const Spacer(),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (widget.showEdit && widget.onEdit != null) ...[
                        Expanded(
                          child: OutlinedButton(
                            onPressed: widget.onEdit,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              side: const BorderSide(color: AppColors.deepGold),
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
                            child: const Icon(Icons.delete_outline, size: 18),
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: OutlinedButton(
                          onPressed: widget.onAdd,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            side: const BorderSide(color: AppColors.deepGold),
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
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            backgroundColor: AppColors.deepGold,
                          ),
                          child: Text(
                            widget.buyLabel,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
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

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';

import '../controllers/auth_controller.dart';
import '../controllers/cart_controller.dart';
import '../models/banner_model.dart';
import '../models/cart_item.dart';
import '../models/catalog_display_settings.dart';
import '../models/product_model.dart';
import '../models/shop_settings.dart';
import '../models/user_model.dart';
import '../services/banner_service.dart';
import '../services/order_service.dart';
import '../services/product_service.dart';
import '../theme/app_theme.dart';
import '../utils/auth_gate.dart';
import '../utils/catalog_product_filters.dart';
import '../utils/responsive.dart';
import '../widgets/banner_marquee.dart';
import '../widgets/branded_info_dialog.dart';
import '../widgets/branded_loading.dart';
import '../widgets/enquiry_form_dialog.dart';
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
  late final OrderService _orderService = OrderService();

  // Cached once (not created inline inside a StreamBuilder's builder
  // callback): these streams poll/retry over many seconds on flaky
  // networks (see ProductService.watchProducts). If a fresh Stream were
  // created on every rebuild — which nesting them inside each other's
  // `builder` causes, since any outer stream emitting rebuilds everything
  // below it — every StreamBuilder would keep resubscribing and
  // restarting its polling loop from zero before a slow fetch ever had a
  // chance to finish, leaving the catalog stuck "Loading…" forever.
  late final Stream<ShopSettings> _shopSettingsStream =
      _productService.watchShopSettings();
  late final Stream<CatalogDisplaySettings> _catalogDisplayStream =
      _productService.watchCatalogDisplaySettings();
  late final Stream<MetalRates> _ratesStream = _productService.watchRates();
  late final Stream<List<ProductModel>> _productsStream =
      _productService.watchProducts();
  late final Stream<List<BannerModel>> _bannersStream =
      _bannerService.watchActiveBanners();

  Future<void>? _seedFuture;
  bool _adminRedirecting = false;

  String _category = 'All';
  String? _bannerTypeFilter;
  /// Catalog weight preset: null = all. See [WeightPresets].
  String? _weightPreset;
  /// Catalog filter sheet: null = all banner types.
  String? _catalogBannerFilter;
  /// Catalog filter sheet: null = all audiences (M/W/B/K).
  String? _audienceFilter;
  /// none | asc | desc
  String _weightSort = 'none';
  static const int _batchSize = 16;
  int _visibleCount = _batchSize;
  int _filteredLen = 0;
  /// Stable shuffle for current filter set (avoids newest-first bias).
  String? _shuffleKey;
  List<ProductModel> _shuffledCache = const [];
  final _shuffleRandom = Random();

  Future<void> get _ensureSeeded {
    // Seeding is admin-only — customers must not write on catalog open.
    return _seedFuture ??= Future<void>.value();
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

  Future<void> _enquireProduct(ProductModel product) async {
    final user = context.read<AuthController>().user;
    final details = await showEnquiryDetailsDialog(
      context: context,
      defaultName: user?.name ?? '',
      defaultMobile: user?.contact ?? '',
      productLabel: product.displayProductId,
    );
    if (details == null || !mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(),
          ),
        ),
      ),
    );

    try {
      await _orderService.submitInterest(
        customerName: details.name,
        mobileNumber: details.mobile,
        city: details.city,
        email: details.email,
        notes: details.notes,
        items: [CartItem(product: product)],
        userId: user?.id,
        username: user?.username,
      );
      if (!mounted) return;
      Navigator.of(context).pop(); // loading
      final settings = await _productService.getShopSettings();
      if (!mounted) return;
      await showEnquirySubmittedDialog(context: context, settings: settings);
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // loading
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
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
    final sheetBanner = _catalogBannerFilter;
    final audienceFilter = _audienceFilter;
    final weightPreset = _weightPreset;
    return products.where((p) {
      // Home catalog: all products. Banner tap: only matching banner type.
      final bannerOk = bannerFilter == null ||
          ProductBannerType.matches(p.bannerType, bannerFilter);
      final catOk = _category == 'All' ||
          ProductService.categoriesMatch(p.category, _category);
      final weightOk = WeightPresets.matches(p.weightGrams, weightPreset);
      final sheetBannerOk = sheetBanner == null ||
          ProductBannerType.normalize(p.bannerType) ==
              ProductBannerType.normalize(sheetBanner);
      final audienceOk = matchesAudienceFilter(p, audienceFilter);
      if (!bannerOk) return false;
      // In banner mode, skip category/weight — show collection only.
      if (bannerFilter != null) return true;
      return catOk && weightOk && sheetBannerOk && audienceOk;
    }).toList();
  }

  /// Order products for display: weight sort when set, else stable shuffle.
  List<ProductModel> _orderForDisplay(List<ProductModel> filtered) {
    if (_weightSort == 'asc' || _weightSort == 'desc') {
      final next = List<ProductModel>.from(filtered);
      next.sort((a, b) {
        final cmp = a.weightGrams.compareTo(b.weightGrams);
        return _weightSort == 'asc' ? cmp : -cmp;
      });
      _shuffleKey = null;
      _shuffledCache = next;
      return next;
    }

    final key = [
      _category,
      _bannerTypeFilter ?? '',
      _catalogBannerFilter ?? '',
      _audienceFilter ?? '',
      _weightPreset ?? '',
      ...filtered.map((p) => p.id),
    ].join('|');
    if (_shuffleKey == key && _shuffledCache.length == filtered.length) {
      final byId = {for (final p in filtered) p.id: p};
      final remapped = [
        for (final old in _shuffledCache) byId[old.id] ?? old,
      ];
      _shuffledCache = remapped;
      return remapped;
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
      _catalogBannerFilter = null;
      _audienceFilter = null;
      _weightPreset = null;
      _weightSort = 'none';
      _visibleCount = _batchSize;
    });
  }

  bool get _hasExtraFilters =>
      _catalogBannerFilter != null ||
      _audienceFilter != null ||
      _weightPreset != null;

  bool get _hasActiveSort => _weightSort != 'none';

  Future<void> _openCatalogFilters() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return _CatalogFiltersSheet(
          initialWeightPreset: _weightPreset,
          initialBannerType: _catalogBannerFilter,
          initialAudience: _audienceFilter,
          onWeightPresetChanged: (v) {
            setState(() {
              _weightPreset = v;
              _resetVisible();
            });
          },
          onBannerTypeChanged: (v) {
            setState(() {
              _catalogBannerFilter = v;
              _resetVisible();
            });
          },
          onAudienceChanged: (v) {
            setState(() {
              _audienceFilter = v;
              _resetVisible();
            });
          },
          onReset: () {
            setState(() {
              _weightPreset = null;
              _catalogBannerFilter = null;
              _audienceFilter = null;
              _resetVisible();
            });
          },
        );
      },
    );
  }

  void _setWeightSort(String sort) {
    setState(() {
      _weightSort = sort;
      _resetVisible();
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
      title: 'Contact us',
      body: const ContactInfoBody(),
    );
  }

  Future<void> _showAboutUs() async {
    await showBrandedInfoDialog(
      context: context,
      title: 'About us',
      body: const AboutInfoBody(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthController, UserModel?>((a) => a.user);
    final shouldShowAdminShell =
        context.select<AuthController, bool>((a) => a.shouldShowAdminShell);
    final isAdmin = context.select<AuthController, bool>((a) => a.isAdmin);
    final cartCount = context.select<CartController, int>((c) => c.itemCount);

    if (shouldShowAdminShell) {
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
      return Scaffold(
        body: BrandedLoading(message: 'Loading…'),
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
              label: Text('All products'),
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
                    cartCount: cartCount,
                    isAdmin: isAdmin,
                    isSignedIn: user != null,
                    userName: user?.name,
                    onHome: _goHome,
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
                  _RatesScrollMessage(ratesStream: _ratesStream),
                ],
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<ShopSettings>(
              stream: _shopSettingsStream,
              builder: (context, shopSnap) {
                final onlineMode = shopSnap.data?.onlineMode ?? true;
                return StreamBuilder<CatalogDisplaySettings>(
              stream: _catalogDisplayStream,
              builder: (context, displaySnap) {
                final display =
                    displaySnap.data ?? CatalogDisplaySettings.defaults();
                return StreamBuilder<MetalRates>(
              stream: _ratesStream,
              builder: (context, ratesSnap) {
                if (!ratesSnap.hasData) {
                  return BrandedLoading(message: 'Loading…');
                }
                final rates = ratesSnap.data!;
                return StreamBuilder<List<ProductModel>>(
              stream: _productsStream,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting &&
                    !snap.hasData) {
                  return BrandedLoading(message: 'Loading…');
                }
                if (snap.hasError) {
                  return Center(child: Text('Error: ${snap.error}'));
                }

                final all = snap.data ?? [];
                final filtered = _orderForDisplay(_applyFilters(all));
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
                            stream: _bannersStream,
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
                  // Banner scrolls away; category chips stay pinned while products scroll.
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _PinnedCategoryFilterDelegate(
                      filteredCount: filtered.length,
                      selectedCategory: _category,
                      hasExtraFilters: _hasExtraFilters,
                      hasActiveSort: _hasActiveSort,
                      weightSort: _weightSort,
                      onCategorySelected: (cat) => setState(() {
                        _category = cat;
                        _resetVisible();
                      }),
                      onOpenFilters: _openCatalogFilters,
                      onWeightSortChanged: _setWeightSort,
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
                                ? 'No products linked to this banner yet.\n'
                                    'Assign this banner type on products in Admin.'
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
                          final extraChrome = isAdmin ? 2 : 0;
                          final aspect = display.catalogAspectRatio(
                            tallCategory: tallCategory,
                            extraChrome: extraChrome,
                          );
                          final maxExtent =
                              AppResponsive.of(context).catalogMaxExtent *
                                  (tallCategory ? 1.1 : 1.0);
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
                                  key: ValueKey(
                                    '${product.id}|${product.description}|'
                                    '${product.price}|${product.weightGrams}|'
                                    '${product.imageUrl.length}|'
                                    '${product.fullImageUrl.length}|'
                                    '${onlineMode ? 'on' : 'off'}',
                                  ),
                                  product: product,
                                  rates: rates,
                                  display: display,
                                  onlineMode: onlineMode,
                                  showEdit: isAdmin,
                                  showDelete: isAdmin,
                                  onAdd: () => _addToCart(product),
                                  onBuy: () => _buyProduct(product),
                                  onEnquire: () => _enquireProduct(product),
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

class _RatesScrollMessage extends StatelessWidget {
  const _RatesScrollMessage({required this.ratesStream});

  final Stream<MetalRates> ratesStream;

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

    return StreamBuilder<MetalRates>(
      stream: ratesStream,
      builder: (context, snap) {
        final rates = snap.data ?? MetalRates.defaults();
        final g24 = rates.gold24kPerGram > 0
            ? rates.gold24kPerGram
            : rates.gold22kPerGram * 24 / 22;
        final message = 'Silver ${currency.format(rates.silverPerGram)}/g  ·  Gold 22K ${currency.format(rates.gold22kPerGram)}/g  ·  Gold 24K ${currency.format(g24)}/g';

        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: SizedBox(
            height: 26,
            width: double.infinity,
            child: _ScrollingTextBanner(
              text: message,
              style: GoogleFonts.lato(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.deepGold,
                letterSpacing: 0.2,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ScrollingTextBanner extends StatefulWidget {
  const _ScrollingTextBanner({
    required this.text,
    required this.style,
  });

  final String text;
  final TextStyle style;

  @override
  State<_ScrollingTextBanner> createState() => _ScrollingTextBannerState();
}

class _ScrollingTextBannerState extends State<_ScrollingTextBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  double _textWidth = 0;
  double _viewportWidth = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didUpdateWidget(covariant _ScrollingTextBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _measureAndStart());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _measureAndStart() {
    if (!mounted || _viewportWidth <= 0) return;

    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: widget.style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    _textWidth = painter.width;

    // One full loop: text starts just off the right edge and exits left.
    final distance = _viewportWidth + _textWidth + 40;
    final seconds = (distance / 55).clamp(12.0, 40.0);
    _controller
      ..duration = Duration(milliseconds: (seconds * 1000).round())
      ..repeat();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if ((width - _viewportWidth).abs() > 0.5) {
          _viewportWidth = width;
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _measureAndStart());
        }

        return ClipRect(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final start = _viewportWidth;
              final end = -_textWidth - 24;
              final dx = start + (end - start) * _controller.value;
              return Stack(
                children: [
                  Positioned(
                    left: dx,
                    top: 0,
                    bottom: 0,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: child,
                    ),
                  ),
                ],
              );
            },
            child: Text(
              widget.text,
              maxLines: 1,
              softWrap: false,
              style: widget.style,
            ),
          ),
        );
      },
    );
  }
}

class _PinnedCategoryFilterDelegate extends SliverPersistentHeaderDelegate {
  _PinnedCategoryFilterDelegate({
    required this.filteredCount,
    required this.selectedCategory,
    required this.hasExtraFilters,
    required this.hasActiveSort,
    required this.weightSort,
    required this.onCategorySelected,
    required this.onOpenFilters,
    required this.onWeightSortChanged,
  });

  final int filteredCount;
  final String selectedCategory;
  final bool hasExtraFilters;
  final bool hasActiveSort;
  final String weightSort;
  final ValueChanged<String> onCategorySelected;
  final VoidCallback onOpenFilters;
  final ValueChanged<String> onWeightSortChanged;

  /// Title + 3-row category chips + Filter/Sort row.
  static const _extent = 168.0;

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
                height: 96,
                child: _CategoryChipBox(
                  categories: ProductService.categories,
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
  bool shouldRebuild(covariant _PinnedCategoryFilterDelegate oldDelegate) {
    return filteredCount != oldDelegate.filteredCount ||
        selectedCategory != oldDelegate.selectedCategory ||
        hasExtraFilters != oldDelegate.hasExtraFilters ||
        hasActiveSort != oldDelegate.hasActiveSort ||
        weightSort != oldDelegate.weightSort;
  }
}

/// Shows all category chips in a wrapping box (up to ~3 rows).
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
      alignment: Alignment.topLeft,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.5),
        ),
      ),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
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
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: Text(
                    cat,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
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

class _ProductCard extends StatefulWidget {
  const _ProductCard({
    super.key,
    required this.product,
    required this.rates,
    required this.display,
    required this.onlineMode,
    required this.onAdd,
    required this.onBuy,
    required this.onEnquire,
    this.onEdit,
    this.onDelete,
    this.showEdit = false,
    this.showDelete = false,
  });

  final ProductModel product;
  final MetalRates rates;
  final CatalogDisplaySettings display;
  final bool onlineMode;
  final VoidCallback onAdd;
  final VoidCallback onBuy;
  final VoidCallback onEnquire;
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
                                child: Text(
                                  'Add',
                                  style: const TextStyle(fontSize: 11),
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
                                child: Text(
                                  'Buy',
                                  style: const TextStyle(fontSize: 11),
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
                                child: Text(
                                  'Enquire',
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

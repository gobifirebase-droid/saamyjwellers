import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/responsive/responsive.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/branded_info_dialog.dart';
import 'package:sj_app/core/widgets/branded_loading.dart';
import 'package:sj_app/core/widgets/enquiry_form_dialog.dart';
import 'package:sj_app/core/widgets/product_image.dart';
import 'package:sj_app/core/widgets/sammy_logo.dart';
import 'package:sj_app/data/models/banner_model.dart';
import 'package:sj_app/data/models/cart_item.dart';
import 'package:sj_app/data/models/catalog_display_settings.dart';
import 'package:sj_app/data/models/product_model.dart';
import 'package:sj_app/data/models/shop_settings.dart';
import 'package:sj_app/data/models/soft_delete.dart';
import 'package:sj_app/data/models/user_model.dart';
import 'package:sj_app/data/repositories/enquiry_repository.dart';
import 'package:sj_app/data/repositories/product_repository.dart'
    show ProductCatalog;
import 'package:sj_app/features/admin/dashboard/admin_dashboard_screen.dart';
import 'package:sj_app/features/admin/products/admin_product_form_screen.dart';
import 'package:sj_app/features/auth/auth_gate.dart';
import 'package:sj_app/features/auth/login_screen.dart';
import 'package:sj_app/features/cart/cart_screen.dart';
import 'package:sj_app/features/catalog/catalog_filters.dart';
import 'package:sj_app/features/catalog/widgets/catalog_filters_sheet.dart';
import 'package:sj_app/features/catalog/widgets/category_filter_bar.dart';
import 'package:sj_app/features/catalog/widgets/home_banners_section.dart';
import 'package:sj_app/features/catalog/widgets/product_card.dart';
import 'package:sj_app/features/catalog/widgets/rates_ticker.dart';
import 'package:sj_app/state/auth_controller.dart';
import 'package:sj_app/state/cart_controller.dart';
import 'package:sj_app/state/catalog_data_controller.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  late final EnquiryRepository _enquiryRepository;

  // Sourced from the app-lifetime CatalogDataController (see
  // state/catalog_data_controller.dart) instead of being created here, so
  // these Firestore listeners survive admin<->user mode switches — which
  // recreate this screen — instead of cold-restarting every time.
  late final CatalogDataController _catalogData;
  late final Stream<ShopSettings> _shopSettingsStream;
  late final Stream<CatalogDisplaySettings> _catalogDisplayStream;
  late final Stream<MetalRates> _ratesStream;
  late final Stream<List<ProductModel>> _productsStream;
  late final Stream<List<BannerModel>> _bannersStream;

  // Every category/filter change re-slices the same underlying list, but the
  // CustomScrollView below keeps whatever scroll offset it already had —
  // without this, switching categories could land you mid-scroll instead of
  // at the top of the newly selected category.
  final ScrollController _scrollController = ScrollController();
  /// Anchor just above the category chips / product grid (used after banner tap).
  final GlobalKey _productsSectionKey = GlobalKey();

  bool _adminRedirecting = false;

  @override
  void initState() {
    super.initState();
    _enquiryRepository = context.read<EnquiryRepository>();
    _catalogData = context.read<CatalogDataController>();
    // Lazy-start (no-op if splash already warmed the catalog).
    _catalogData.ensureStarted();
    _shopSettingsStream = _catalogData.shopSettingsStream;
    _catalogDisplayStream = _catalogData.catalogDisplayStream;
    _ratesStream = _catalogData.ratesStream;
    _productsStream = _catalogData.productsStream;
    _bannersStream = _catalogData.bannersStream;
  }

  // Landing chip comes from Store control (`homeDefaultCategory`).
  // Until settings load, fall back to Earrings. "Home" / All still resets to All.
  String _category = ShopSettings.defaultHomeCategory;
  bool _homeCategoryApplied = false;
  String? _bannerTypeFilter;
  /// Catalog weight preset: null = all. See [WeightPresets].
  String? _weightPreset;
  /// Catalog filter sheet: null = all banner types.
  String? _catalogBannerFilter;
  /// Catalog filter sheet: null = all audiences (M/W/B/K).
  String? _audienceFilter;
  /// Digits-only product ID filter (forms SJ-######). Empty = no ID filter.
  String _productIdDigits = '';
  /// null = all, true = buy (effective), false = enquire-only.
  bool? _buyModeFilter;
  /// none | asc | desc | id_asc | id_desc
  String _weightSort = 'none';
  static const int _batchSize = 16;
  int _visibleCount = _batchSize;
  int _filteredLen = 0;
  /// Stable shuffle for current filter set (avoids newest-first bias).
  String? _shuffleKey;
  List<ProductModel> _shuffledCache = const [];
  final _shuffleRandom = Random();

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

  void _resetVisible({bool scrollToTop = true}) {
    _visibleCount = _batchSize;
    if (scrollToTop) _scrollToTop();
  }

  void _scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  /// After a banner tap, bring the filtered product section into view so the
  /// Explore Now action feels like it landed in the catalog.
  void _scrollToProducts() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _productsSectionKey.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          alignment: 0.0,
        );
        return;
      }
      if (!_scrollController.hasClients) return;
      final max = _scrollController.position.maxScrollExtent;
      _scrollController.animateTo(
        max < 180 ? max : 180,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _openSignIn() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  Future<void> _logout() async {
    await context.read<AuthController>().logout();
    if (!mounted) return;
    context.read<CartController>().clear();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Signed out')),
    );
  }

  Future<void> _openAdmin() async {
    await context.read<AuthController>().switchToAdminMode();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
      (_) => false,
    );
  }

  void _addToCart(ProductModel product) {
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

  Future<void> _editProduct(ProductModel product) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminProductFormScreen(product: product),
      ),
    );
  }

  Future<void> _deleteProduct(ProductModel product) async {
    final ok = await confirmDeleteProductDialog(context, product);
    if (!ok || !mounted) return;
    await _catalogData.productRepository.deleteProduct(product.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${product.displayProductId} deleted')),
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
      await _enquiryRepository.submitInterest(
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
      // Prefer cached settings — do not block thank-you on another Firestore get.
      ShopSettings settings;
      try {
        settings = await _catalogData.shopSettingsRepository
            .get()
            .timeout(const Duration(seconds: 2));
      } catch (_) {
        settings = ShopSettings.defaults();
      }
      if (!mounted) return;
      await showEnquirySubmittedDialog(
        context: context,
        settings: settings,
        customerName: details.name,
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // loading
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  List<ProductModel> _applyFilters(
    List<ProductModel> products, {
    required ShopSettings shop,
    String? categoryOverride,
  }) {
    final bannerFilter = _bannerTypeFilter;
    final sheetBanner = _catalogBannerFilter;
    final audienceFilter = _audienceFilter;
    final weightPreset = _weightPreset;
    final buyMode = _buyModeFilter;
    final idCode = SoftDelete.productCodeFromDigits(_productIdDigits);
    final category = categoryOverride ?? _category;
    return products.where((p) {
      // Home catalog: all products. Banner tap: only matching banner type,
      // then category / weight / For / sort still apply inside that collection.
      final bannerOk = bannerFilter == null ||
          ProductBannerType.matches(p.bannerType, bannerFilter);
      final catOk = category == 'All' ||
          ProductCatalog.categoriesMatch(p.category, category);
      final weightOk = WeightPresets.matches(p.weightGrams, weightPreset);
      final sheetBannerOk = sheetBanner == null ||
          ProductBannerType.normalize(p.bannerType) ==
              ProductBannerType.normalize(sheetBanner);
      final audienceOk = matchesAudienceFilter(p, audienceFilter);
      final idOk = idCode.isEmpty ||
          p.displayProductId.toUpperCase() == idCode ||
          p.productCode.toUpperCase() == idCode;
      if (!bannerOk) return false;
      if (buyMode != null && shop.allowsBuyFor(p) != buyMode) {
        return false;
      }
      return catOk && weightOk && sheetBannerOk && audienceOk && idOk;
    }).toList();
  }

  /// Category chips: full catalog at home; only categories present on the
  /// selected banner's products when browsing a banner.
  List<String> _categoryChoicesFor(List<ProductModel> all) {
    final banner = _bannerTypeFilter;
    if (banner == null || ProductBannerType.isNormal(banner)) {
      return ProductCatalog.categories;
    }
    return ProductCatalog.categoriesForBanner(
      products: all,
      bannerType: banner,
      includeProduct: (p) => matchesAudienceFilter(p, _audienceFilter),
    );
  }

  String _effectiveCategory(List<String> choices) {
    if (_category == 'All') return 'All';
    final ok = choices.any(
      (c) => c != 'All' && ProductCatalog.categoriesMatch(_category, c),
    );
    return ok ? _category : 'All';
  }

  /// Order products for display: Buy first, then Enquire.
  /// Within each group: weight / product-ID sort when set, else shuffle.
  List<ProductModel> _orderForDisplay(
    List<ProductModel> filtered, {
    required ShopSettings shop,
  }) {
    int buyRank(ProductModel p) => shop.allowsBuyFor(p) ? 0 : 1;

    if (_weightSort == 'asc' || _weightSort == 'desc') {
      final next = List<ProductModel>.from(filtered);
      next.sort((a, b) {
        final byBuy = buyRank(a).compareTo(buyRank(b));
        if (byBuy != 0) return byBuy;
        final cmp = a.weightGrams.compareTo(b.weightGrams);
        return _weightSort == 'asc' ? cmp : -cmp;
      });
      _shuffleKey = null;
      _shuffledCache = next;
      return next;
    }
    if (_weightSort == 'id_asc' || _weightSort == 'id_desc') {
      final next = List<ProductModel>.from(filtered);
      next.sort((a, b) {
        final byBuy = buyRank(a).compareTo(buyRank(b));
        if (byBuy != 0) return byBuy;
        final cmp = a.displayProductId
            .toUpperCase()
            .compareTo(b.displayProductId.toUpperCase());
        return _weightSort == 'id_asc' ? cmp : -cmp;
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
      _productIdDigits,
      '$_buyModeFilter',
      '${shop.onlineMode}',
      '${shop.allowProductBuyOverride}',
      ...filtered.map((p) => '${p.id}:${p.allowBuyWhenOffline}'),
    ].join('|');
    if (_shuffleKey == key && _shuffledCache.length == filtered.length) {
      final byId = {for (final p in filtered) p.id: p};
      final remapped = [
        for (final old in _shuffledCache) byId[old.id] ?? old,
      ];
      // Preserve cached shuffle within groups; keep Buy block first.
      final buy = remapped.where(shop.allowsBuyFor).toList();
      final enquire = remapped.where((p) => !shop.allowsBuyFor(p)).toList();
      final next = [...buy, ...enquire];
      _shuffledCache = next;
      return next;
    }
    _shuffleKey = key;
    final buy = filtered.where(shop.allowsBuyFor).toList()
      ..shuffle(_shuffleRandom);
    final enquire = filtered.where((p) => !shop.allowsBuyFor(p)).toList()
      ..shuffle(_shuffleRandom);
    final next = [...buy, ...enquire];
    _shuffledCache = next;
    return next;
  }

  void _onBannerTap(BannerModel banner) {
    final type = ProductBannerType.normalize(banner.type);
    if (ProductBannerType.isNormal(type)) return;
    setState(() {
      _bannerTypeFilter = type;
      // Browse the collection with category chips + filter/sort still available.
      _category = 'All';
      _catalogBannerFilter = null;
      _weightPreset = null;
      _productIdDigits = '';
      _buyModeFilter = null;
      _weightSort = 'none';
      // Kids → For Kids; Bridal / Antique → For Women.
      _audienceFilter = ProductBannerType.defaultAudienceFor(type);
      // Keep position; scroll down to products instead of jumping to banners.
      _resetVisible(scrollToTop: false);
    });
    _scrollToProducts();
  }

  void _goHome() {
    setState(() {
      _bannerTypeFilter = null;
      _category = 'All';
      _catalogBannerFilter = null;
      _audienceFilter = null;
      _weightPreset = null;
      _productIdDigits = '';
      _buyModeFilter = null;
      _weightSort = 'none';
      _resetVisible();
    });
  }

  bool get _hasExtraFilters =>
      _catalogBannerFilter != null ||
      _audienceFilter != null ||
      _weightPreset != null ||
      _productIdDigits.trim().isNotEmpty ||
      _buyModeFilter != null;

  bool get _hasActiveSort => _weightSort != 'none';

  Future<void> _openCatalogFilters() async {
    await showCatalogFiltersSheet(
      context: context,
      initialWeightPreset: _weightPreset,
      initialBannerType: _catalogBannerFilter,
      initialAudience: _audienceFilter,
      initialProductIdDigits: _productIdDigits,
      initialBuyMode: _buyModeFilter,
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
      onProductIdDigitsChanged: (v) {
        setState(() {
          _productIdDigits = v;
          _resetVisible();
        });
      },
      onBuyModeChanged: (v) {
        setState(() {
          _buyModeFilter = v;
          _resetVisible();
        });
      },
      onReset: () {
        setState(() {
          _weightPreset = null;
          _catalogBannerFilter = null;
          _audienceFilter = null;
          _productIdDigits = '';
          _buyModeFilter = null;
          _resetVisible();
        });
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
    final isStaff = context.select<AuthController, bool>((a) => a.canAccessAdmin);
    final shouldShowAdminShell =
        context.select<AuthController, bool>((a) => a.shouldShowAdminShell);
    final cartCount = context.select<CartController, int>((c) => c.itemCount);

    // Only the topmost (currently visible) CatalogScreen should redirect.
    // Without this guard, a guest CatalogScreen left sitting *underneath* a
    // pushed LoginScreen would also see `shouldShowAdminShell` flip to true
    // on admin login and race LoginScreen's own explicit navigation to
    // AdminDashboardScreen — two competing `pushAndRemoveUntil` calls could
    // both land, leaving a stray CatalogScreen instance alive that kept a
    // permanent listener on the cached data streams and starved the *real*
    // (post-redirect) CatalogScreen of its replayed cache. Checking
    // `isCurrent` means only one CatalogScreen instance — whichever is
    // actually on screen — can ever trigger this redirect.
    final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
    if (shouldShowAdminShell && isCurrentRoute) {
      if (!_adminRedirecting) {
        _adminRedirecting = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
            (_) => false,
          );
        });
      }
      return const Scaffold(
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
                    cartCount: cartCount,
                    isAdmin: isStaff,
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
                    onAdmin: _openAdmin,
                    onLogout: _logout,
                  ),
                  MetalRatesTicker(ratesStream: _ratesStream),
                ],
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<ShopSettings>(
              stream: _shopSettingsStream,
              builder: (context, shopSnap) {
                final shop = shopSnap.data ?? ShopSettings.defaults();
                if (shopSnap.hasData && !_homeCategoryApplied) {
                  final landing = shop.effectiveHomeDefaultCategory;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted || _homeCategoryApplied) return;
                    setState(() {
                      _category = landing;
                      _homeCategoryApplied = true;
                      _resetVisible();
                    });
                  });
                }
                return StreamBuilder<CatalogDisplaySettings>(
                  stream: _catalogDisplayStream,
                  builder: (context, displaySnap) {
                    final display =
                        displaySnap.data ?? CatalogDisplaySettings.defaults();
                    return StreamBuilder<MetalRates>(
                      stream: _ratesStream,
                      builder: (context, ratesSnap) {
                        if (ratesSnap.hasData) {
                          final rates = ratesSnap.data!;
                          return StreamBuilder<List<ProductModel>>(
                            stream: _productsStream,
                            builder: (context, snap) {
                              if (snap.connectionState ==
                                      ConnectionState.waiting &&
                                  !snap.hasData) {
                                return ListenableBuilder(
                                  listenable: _catalogData,
                                  builder: (context, _) => BrandedLoading(
                                    message: _catalogData.statusMessage,
                                    progress: _catalogData.progress
                                        .clamp(0.05, 0.99),
                                  ),
                                );
                              }
                              if (snap.hasError && !snap.hasData) {
                                return Center(
                                    child: Text('Error: ${snap.error}'));
                              }

                            final all = snap.data ?? [];
                            final categoryChoices = _categoryChoicesFor(all);
                            final effectiveCategory =
                                _effectiveCategory(categoryChoices);
                            if (effectiveCategory != _category) {
                              // Drop stale category when leaving/changing banner.
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (!mounted) return;
                                if (_category != effectiveCategory) {
                                  setState(() => _category = effectiveCategory);
                                }
                              });
                            }
                            final filtered = _orderForDisplay(
                              _applyFilters(
                                all,
                                shop: shop,
                                categoryOverride: effectiveCategory,
                              ),
                              shop: shop,
                            );
                            _filteredLen = filtered.length;
                            final visibleItems = _visibleSlice(filtered);
                            final hasMore =
                                visibleItems.length < filtered.length;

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
                                  controller: _scrollController,
                                  slivers: [
                                    SliverToBoxAdapter(
                                      child: HomeBannersSection(
                                        bannersStream: _bannersStream,
                                        onBannerTap: _onBannerTap,
                                      ),
                                    ),
                                    if (_bannerTypeFilter != null)
                                      SliverToBoxAdapter(
                                        child: BannerFilterRibbon(
                                          bannerType: _bannerTypeFilter!,
                                          matchCount: filtered.length,
                                          onBackToAll: _goHome,
                                        ),
                                      ),
                                    // Scroll target for banner → products jump.
                                    SliverToBoxAdapter(
                                      child: SizedBox(
                                        key: _productsSectionKey,
                                        height: 1,
                                      ),
                                    ),
                                    SliverPersistentHeader(
                                      pinned: true,
                                      delegate: CategoryFilterBarDelegate(
                                        categories: categoryChoices,
                                        filteredCount: filtered.length,
                                        selectedCategory: effectiveCategory,
                                        hasExtraFilters: _hasExtraFilters,
                                        hasActiveSort: _hasActiveSort,
                                        weightSort: _weightSort,
                                        onCategorySelected: (cat) =>
                                            setState(() {
                                          _category = cat;
                                          _resetVisible();
                                        }),
                                        onOpenFilters: _openCatalogFilters,
                                        onWeightSortChanged: _setWeightSort,
                                      ),
                                    ),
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
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          16,
                                          16,
                                          8,
                                        ),
                                        sliver: Builder(
                                          builder: (context) {
                                            final tallCategory = ProductCatalog
                                                    .isFullLengthCategory(
                                                        _category) ||
                                                (_category == 'All' &&
                                                    visibleItems.any(
                                                      (p) => ProductCatalog
                                                          .isFullLengthCategory(
                                                              p.category),
                                                    ));
                                            final extraChrome =
                                                isStaff ? 2 : 0;
                                            final aspect =
                                                display.catalogAspectRatio(
                                              tallCategory: tallCategory,
                                              extraChrome: extraChrome,
                                            );
                                            final maxExtent =
                                                AppResponsive.of(context)
                                                        .catalogMaxExtent *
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
                                                  final product =
                                                      visibleItems[index];
                                                  final canBuy =
                                                      shop.allowsBuyFor(product);
                                                  return ProductCard(
                                                    key: ValueKey(
                                                      '${product.id}|${product.description}|'
                                                      '${product.price}|${product.weightGrams}|'
                                                      '${product.imageUrl.length}|'
                                                      '${product.fullImageUrl.length}|'
                                                      '${canBuy ? 'buy' : 'enq'}|'
                                                      '${shop.onlineMode}|'
                                                      '${shop.allowProductBuyOverride}|'
                                                      '${product.allowBuyWhenOffline}',
                                                    ),
                                                    product: product,
                                                    rates: rates,
                                                    display: display,
                                                    onlineMode: canBuy,
                                                    onAdd: () =>
                                                        _addToCart(product),
                                                    onBuy: () =>
                                                        _buyProduct(product),
                                                    onEnquire: () =>
                                                        _enquireProduct(
                                                            product),
                                                    showEdit: isStaff,
                                                    showDelete: isStaff,
                                                    onEdit: isStaff
                                                        ? () => _editProduct(
                                                            product)
                                                        : null,
                                                    onDelete: isStaff
                                                        ? () => _deleteProduct(
                                                            product)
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
                                            padding: EdgeInsets.fromLTRB(
                                              16,
                                              8,
                                              16,
                                              28,
                                            ),
                                            child: Center(
                                              child: SizedBox(
                                                width: 28,
                                                height: 28,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                ),
                                              ),
                                            ),
                                          ),
                                        )
                                      else
                                        const SliverToBoxAdapter(
                                          child: SizedBox(height: 24),
                                        ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                        }
                        if (ratesSnap.hasError) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'Rates unavailable.\nCheck your connection and try again.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.lato(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.deepGold
                                      .withValues(alpha: 0.85),
                                  height: 1.4,
                                ),
                              ),
                            ),
                          );
                        }
                        return const BrandedLoading(message: 'Loading…');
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

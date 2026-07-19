import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../controllers/auth_controller.dart';
import '../controllers/cart_controller.dart';
import '../models/banner_model.dart';
import '../models/product_model.dart';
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
  RangeValues _priceRange = const RangeValues(0, 150000);
  RangeValues _weightRange = const RangeValues(0, 50);
  bool _filtersExpanded = false;
  static const int _batchSize = 8;
  int _visibleCount = _batchSize;
  int _filteredLen = 0;
  TextEditingController? _searchCtrl;

  TextEditingController get _search =>
      _searchCtrl ??= TextEditingController();

  Future<void> get _ensureSeeded {
    return _seedFuture ??= Future.wait([
      _productService.seedIfEmpty(),
      _bannerService.seedIfEmpty(),
    ]);
  }

  @override
  void initState() {
    super.initState();
    _search;
    _ensureSeeded;
  }

  @override
  void reassemble() {
    super.reassemble();
    _search;
  }

  @override
  void dispose() {
    _searchCtrl?.dispose();
    super.dispose();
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

  List<ProductModel> _applyFilters(List<ProductModel> products) {
    final q = _search.text.trim().toLowerCase();
    return products.where((p) {
      final catOk = _category == 'All' || p.category == _category;
      final priceOk =
          p.price >= _priceRange.start && p.price <= _priceRange.end;
      final weightOk = p.weightGrams >= _weightRange.start &&
          p.weightGrams <= _weightRange.end;
      if (q.isEmpty) return catOk && priceOk && weightOk;
      final haystack = [
        p.displayProductId,
        p.description,
        p.category,
        p.metal,
        p.purity,
        p.forLabel,
      ].join(' ').toLowerCase();
      return catOk && priceOk && weightOk && haystack.contains(q);
    }).toList();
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
    final isAdmin = context.watch<AuthController>().isAdmin;
    final cart = context.watch<CartController>();
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

    if (isAdmin) {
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
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(144),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
            child: CatalogHeaderBar(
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
              onAdmin: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AdminHomeScreen()),
                );
              },
              onLogout: _logout,
            ),
          ),
        ),
      ),
      body: FutureBuilder(
        future: _ensureSeeded,
        builder: (context, seedSnap) {
          if (seedSnap.connectionState != ConnectionState.done) {
            return const BrandedLoading(message: 'Loading...');
          }
          if (seedSnap.hasError) {
            return Center(child: Text('Setup error: ${seedSnap.error}'));
          }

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
              final filtered = _applyFilters(all);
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
                  SliverToBoxAdapter(
                    child: _MetalRatesStrip(service: _productService),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),
                  SliverToBoxAdapter(
                    child: StreamBuilder<List<BannerModel>>(
                      stream: _bannerService.watchActiveBanners(),
                      builder: (context, bannerSnap) {
                        final banners = bannerSnap.data ?? [];
                        if (banners.isEmpty) {
                          return const SizedBox(height: 4);
                        }
                        return BannerMarquee(banners: banners, height: 188);
                      },
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 14)),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _WelcomeHeader(
                        title: user != null
                            ? 'Welcome, ${user.name}'
                            : 'Curated for you',
                        subtitle:
                            '❀  New arrivals · Bestsellers · Festive picks  ❀',
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 14)),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _SectionLabel(
                        title: 'Shop by category',
                        trailing: '${filtered.length} designs',
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 10)),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 44,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: ProductService.categories.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final cat = ProductService.categories[index];
                          final selected = cat == _category;
                          return FilterChip(
                            label: Text(cat),
                            selected: selected,
                            showCheckmark: false,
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
                              fontSize: 12,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: TextField(
                        controller: _search,
                        onChanged: (_) => setState(_resetVisible),
                        decoration: InputDecoration(
                          hintText: 'Search products…',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear',
                                  onPressed: () {
                                    _search.clear();
                                    setState(_resetVisible);
                                  },
                                  icon: const Icon(Icons.clear),
                                ),
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: AppColors.gold.withValues(alpha: 0.45),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: AppColors.gold.withValues(alpha: 0.45),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.deepGold,
                              width: 1.4,
                            ),
                          ),
                        ),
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
                            label: const Text('Filter by weight / price'),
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
                        priceRange: _priceRange,
                        weightRange: _weightRange,
                        onPriceChanged: (v) => setState(() {
                          _priceRange = v;
                          _resetVisible();
                        }),
                        onWeightChanged: (v) => setState(() {
                          _weightRange = v;
                          _resetVisible();
                        }),
                        onReset: () => setState(() {
                          _priceRange = const RangeValues(0, 150000);
                          _weightRange = const RangeValues(0, 50);
                          _category = 'All';
                          _resetVisible();
                        }),
                      ),
                    ),
                  if (filtered.isEmpty)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text('No products match your filters.'),
                      ),
                    )
                  else ...[
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 280,
                          childAspectRatio: 0.48,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final product = visibleItems[index];
                            final priceLabel =
                                currency.format(product.finalPrice);
                            return _ProductCard(
                              product: product,
                              priceText: priceLabel,
                              listPriceText: product.discountPercent > 0
                                  ? currency.format(product.price)
                                  : null,
                              onAdd: () => _addToCart(product),
                              onBuy: () => _buyProduct(product),
                            );
                          },
                          childCount: visibleItems.length,
                        ),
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
            offset: const Offset(-10, 0),
            child: Container(
              width: 152,
              height: 152,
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
              padding: const EdgeInsets.all(2.5),
              child: ClipOval(
                child: ColoredBox(
                  color: const Color(0xFFF5E6C8),
                  child: Transform.translate(
                    // Nudge face slightly left & up within the circle.
                    offset: const Offset(2, -8),
                    child: Transform.scale(
                      scale: 1.35,
                      child: Image.asset(
                        'assets/images/founder_portrait.png',
                        fit: BoxFit.cover,
                        alignment: Alignment.center,
                        filterQuality: FilterQuality.high,
                      ),
                    ),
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
  const _MetalRatesStrip({required this.service});

  final ProductService service;

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

    return StreamBuilder<MetalRates>(
      stream: service.watchRates(),
      builder: (context, snap) {
        final rates = snap.data ?? MetalRates.defaults();
        final updated = DateFormat('dd MMM yyyy, hh:mm a').format(rates.updatedAt);

        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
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
                  color: AppColors.gold.withValues(alpha: 0.35),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
              border: Border.all(color: AppColors.lightGold.withValues(alpha: 0.55)),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.trending_up_rounded,
                        color: AppColors.lightGold,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'TODAY\'S GOLD & SILVER RATE',
                        style: GoogleFonts.cinzel(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        updated,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _RateChip(
                          label: '24ct',
                          value: '${currency.format(rates.gold24kPerGram > 0 ? rates.gold24kPerGram : rates.gold22kPerGram * 24 / 22)}/g',
                          light: true,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 34,
                        color: Colors.white24,
                      ),
                      Expanded(
                        child: _RateChip(
                          label: '22ct',
                          value: '${currency.format(rates.gold22kPerGram)}/g',
                          light: true,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 34,
                        color: Colors.white24,
                      ),
                      Expanded(
                        child: _RateChip(
                          label: '18ct',
                          value: '${currency.format(rates.gold18kPerGram)}/g',
                          light: true,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 34,
                        color: Colors.white24,
                      ),
                      Expanded(
                        child: _RateChip(
                          label: 'Silver',
                          value: '${currency.format(rates.silverPerGram)}/g',
                          light: true,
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
  });

  final String label;
  final String value;
  final bool light;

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
              fontSize: 10,
              color: light ? AppColors.lightGold : Colors.black54,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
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
    required this.priceRange,
    required this.weightRange,
    required this.onPriceChanged,
    required this.onWeightChanged,
    required this.onReset,
  });

  final RangeValues priceRange;
  final RangeValues weightRange;
  final ValueChanged<RangeValues> onPriceChanged;
  final ValueChanged<RangeValues> onWeightChanged;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.compactCurrency(locale: 'en_IN', symbol: '₹');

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
                    'Price range',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  TextButton(onPressed: onReset, child: const Text('Reset')),
                ],
              ),
              RangeSlider(
                values: priceRange,
                min: 0,
                max: 150000,
                divisions: 30,
                labels: RangeLabels(
                  currency.format(priceRange.start),
                  currency.format(priceRange.end),
                ),
                activeColor: AppColors.burgundy,
                onChanged: onPriceChanged,
              ),
              Text(
                '${currency.format(priceRange.start)} – ${currency.format(priceRange.end)}',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 8),
              const Text(
                'Weight (grams)',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              RangeSlider(
                values: weightRange,
                min: 0,
                max: 50,
                divisions: 25,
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
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.priceText,
    this.listPriceText,
    required this.onAdd,
    required this.onBuy,
  });

  final ProductModel product;
  final String priceText;
  final String? listPriceText;
  final VoidCallback onAdd;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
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
                  ProductImage(
                    imageUrl: product.imageUrl,
                    emoji: product.imageEmoji,
                    borderRadius: 0,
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
                        product.category,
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
                      child: const Text(
                        '916',
                        style: TextStyle(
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
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ProductDetailLine(
                    label: 'Product id',
                    value: product.displayProductId,
                  ),
                  _ProductDetailLine(
                    label: 'For',
                    value: product.forLabel,
                  ),
                  _ProductDetailLine(
                    label: 'Weight',
                    value: '${product.weightGrams.toStringAsFixed(1)}g',
                  ),
                  _ProductDetailLine(
                    label: 'Wastage',
                    value: '${product.wastagePercent.toStringAsFixed(0)}%',
                  ),
                  _ProductDetailLine(
                    label: 'Discount',
                    value: '${product.discountPercent.toStringAsFixed(0)}%',
                  ),
                  _ProductDetailLine(
                    label: 'Making charges',
                    value: NumberFormat.currency(locale: 'en_IN', symbol: '₹')
                        .format(product.makingCharges),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.softGoldBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (listPriceText != null)
                          Text(
                            listPriceText!,
                            style: const TextStyle(
                              color: Colors.black45,
                              fontSize: 12,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        Text(
                          priceText,
                          style: const TextStyle(
                            color: AppColors.deepGold,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: onAdd,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            side: const BorderSide(color: AppColors.deepGold),
                          ),
                          child: const Text(
                            'Add',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: onBuy,
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            backgroundColor: AppColors.deepGold,
                          ),
                          child: const Text(
                            'Buy',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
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
        maxLines: 1,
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

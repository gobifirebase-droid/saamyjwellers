import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../services/banner_service.dart';
import '../../services/product_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/responsive.dart';
import '../../widgets/sammy_logo.dart';
import '../catalog_screen.dart';
import 'admin_accounting_screen.dart';
import 'admin_banners_screen.dart';
import 'admin_catalog_display_screen.dart';
import 'admin_enquiries_screen.dart';
import 'admin_orders_screen.dart';
import 'admin_products_screen.dart';
import 'admin_rate_history_screen.dart';
import 'admin_rates_screen.dart';
import 'admin_shop_settings_screen.dart';
import 'admin_users_screen.dart';

/// Admin landing page — no customer catalog / contact / about.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  @override
  void initState() {
    super.initState();
    // Seed demo catalog/banners only from admin — not from customer catalog.
    unawaited(_seedCatalogIfNeeded());
  }

  Future<void> _seedCatalogIfNeeded() async {
    final products = ProductService();
    final banners = BannerService();
    await products.seedIfEmpty();
    await banners.seedIfEmpty();
  }

  Future<void> _logout(BuildContext context) async {
    await context.read<AuthController>().logout();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const CatalogScreen()),
      (_) => false,
    );
  }

  Future<void> _switchToUserMode(BuildContext context) async {
    await context.read<AuthController>().switchToUserMode();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const CatalogScreen()),
      (_) => false,
    );
  }

  int _columnsForWidth(double width) {
    return AppResponsive.fromWidth(width).adminGridColumns;
  }

  _DashboardLayout _layoutFor(double width) {
    final cols = _columnsForWidth(width);
    final aspectRatio = width < 400 ? 0.92 : (width < 700 ? 1.05 : 1.15);
    return _DashboardLayout(
      columns: cols,
      aspectRatio: aspectRatio,
      compact: width < 700,
      tight: width < 400,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user;

    final items = <_AdminAction>[
      _AdminAction(
        icon: Icons.account_balance_wallet_outlined,
        title: 'Accounting',
        subtitle: 'Daily sales & expenses',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const AdminAccountingScreen(),
          ),
        ),
      ),
      _AdminAction(
        icon: Icons.storefront_outlined,
        title: 'Online mode',
        subtitle: 'Orders on / interest form',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const AdminShopSettingsScreen(),
          ),
        ),
      ),
      _AdminAction(
        icon: Icons.receipt_long_outlined,
        title: 'Orders',
        subtitle: 'Orders & payment',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AdminOrdersScreen()),
        ),
      ),
      _AdminAction(
        icon: Icons.contact_mail_outlined,
        title: 'Enquiries',
        subtitle: 'Offline product enquiries',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AdminEnquiriesScreen()),
        ),
      ),
      _AdminAction(
        icon: Icons.inventory_2_outlined,
        title: 'Products',
        subtitle: 'Weight & pricing',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AdminProductsScreen()),
        ),
      ),
      _AdminAction(
        icon: Icons.view_column_outlined,
        title: 'Catalog fields',
        subtitle: 'Show / hide card labels',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const AdminCatalogDisplayScreen(),
          ),
        ),
      ),
      _AdminAction(
        icon: Icons.view_carousel_outlined,
        title: 'Banners',
        subtitle: 'Offers & promos',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AdminBannersScreen()),
        ),
      ),
      _AdminAction(
        icon: Icons.people_outline,
        title: 'Users',
        subtitle: 'Accounts & roles',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AdminUsersScreen()),
        ),
      ),
      _AdminAction(
        icon: Icons.currency_rupee,
        title: 'Live rates',
        subtitle: '24ct · 22ct · 18ct',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AdminRatesScreen()),
        ),
      ),
      _AdminAction(
        icon: Icons.history,
        title: 'Rate history',
        subtitle: 'Past rate changes',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AdminRateHistoryScreen()),
        ),
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(84),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
            child: LayoutBuilder(
              builder: (context, barConstraints) {
                final narrow = barConstraints.maxWidth < 420;
                final crestSize = narrow ? 40.0 : 48.0;
                return Container(
                  height: 64,
                  padding: EdgeInsets.symmetric(
                    horizontal: narrow ? 8 : 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF7A6210),
                        AppColors.deepGold,
                        AppColors.richGold,
                      ],
                    ),
                    border: Border.all(
                      color: AppColors.lightGold.withValues(alpha: 0.55),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.gold.withValues(alpha: 0.28),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      BrandLogoMark(size: crestSize),
                      SizedBox(width: narrow ? 6 : 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Admin Panel',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.cinzel(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: narrow ? 14 : 16,
                                letterSpacing: 1,
                              ),
                            ),
                            Text(
                              user == null
                                  ? 'Saamy Jewellers'
                                  : 'Hi, ${user.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: narrow ? 11 : 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (narrow) ...[
                        IconButton(
                          tooltip: 'User mode',
                          onPressed: () => _switchToUserMode(context),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                          icon: const Icon(
                            Icons.storefront_outlined,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Sign out',
                          onPressed: () => _logout(context),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                          icon: const Icon(
                            Icons.logout,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ] else ...[
                        TextButton(
                          onPressed: () => _switchToUserMode(context),
                          style: TextButton.styleFrom(
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                          child: Text(
                            'User mode',
                            style: GoogleFonts.cinzel(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _logout(context),
                          style: TextButton.styleFrom(
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                          child: Text(
                            'Sign out',
                            style: GoogleFonts.cinzel(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
      body: Container(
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
        child: LayoutBuilder(
          builder: (context, constraints) {
            final layout = _layoutFor(constraints.maxWidth);
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Store management',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.cinzel(
                      fontSize: layout.compact ? 17 : 19,
                      fontWeight: FontWeight.w700,
                      color: AppColors.deepGold,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Choose a section to manage your store.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.black.withValues(alpha: 0.55),
                      fontSize: layout.compact ? 11 : 12,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: GridView.builder(
                      physics: const BouncingScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: layout.columns,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: layout.aspectRatio,
                      ),
                      itemCount: items.length,
                      itemBuilder: (context, index) => _AdminGridButton(
                        action: items[index],
                        compact: layout.compact,
                        tight: layout.tight,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DashboardLayout {
  const _DashboardLayout({
    required this.columns,
    required this.aspectRatio,
    required this.compact,
    required this.tight,
  });

  final int columns;
  final double aspectRatio;
  final bool compact;
  final bool tight;
}

class _AdminAction {
  const _AdminAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}

class _AdminGridButton extends StatelessWidget {
  const _AdminGridButton({
    required this.action,
    this.compact = false,
    this.tight = false,
  });

  final _AdminAction action;
  final bool compact;
  final bool tight;

  @override
  Widget build(BuildContext context) {
    final iconSize = tight ? 36.0 : (compact ? 44.0 : 52.0);
    final iconGlyph = tight ? 18.0 : (compact ? 22.0 : 26.0);
    final titleSize = tight ? 10.5 : (compact ? 11.5 : 13.0);
    final subtitleSize = tight ? 9.0 : 10.0;
    final gap = tight ? 4.0 : (compact ? 6.0 : 8.0);
    final radius = compact ? 14.0 : 16.0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: action.onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white,
                AppColors.champagne.withValues(alpha: 0.9),
                AppColors.softGoldBg.withValues(alpha: 0.95),
              ],
            ),
            border: Border.all(color: AppColors.gold.withValues(alpha: 0.55)),
            boxShadow: [
              BoxShadow(
                color: AppColors.gold.withValues(alpha: 0.18),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, tileConstraints) {
              return Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: tight ? 6 : 8,
                  vertical: tight ? 6 : 8,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: tileConstraints.maxWidth - (tight ? 12 : 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: iconSize,
                          height: iconSize,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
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
                                color: AppColors.deepGold.withValues(alpha: 0.3),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Icon(
                            action.icon,
                            color: Colors.white,
                            size: iconGlyph,
                          ),
                        ),
                        SizedBox(height: gap),
                        Text(
                          action.title,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.cinzel(
                            fontWeight: FontWeight.w700,
                            fontSize: titleSize,
                            color: AppColors.charcoal,
                            height: 1.15,
                          ),
                        ),
                        if (!tight) ...[
                          SizedBox(height: gap / 2),
                          Text(
                            action.subtitle,
                            textAlign: TextAlign.center,
                            maxLines: compact ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: subtitleSize,
                              color: Colors.black.withValues(alpha: 0.55),
                              height: 1.15,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

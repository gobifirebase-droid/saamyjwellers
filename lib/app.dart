import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/sammy_logo.dart';
import 'package:sj_app/data/repositories/accounting_repository.dart';
import 'package:sj_app/data/repositories/banner_repository.dart';
import 'package:sj_app/data/repositories/catalog_display_repository.dart';
import 'package:sj_app/data/repositories/enquiry_repository.dart';
import 'package:sj_app/data/repositories/order_repository.dart';
import 'package:sj_app/data/repositories/pawn_repository.dart';
import 'package:sj_app/data/repositories/product_repository.dart';
import 'package:sj_app/data/repositories/rate_repository.dart';
import 'package:sj_app/data/repositories/shop_settings_repository.dart';
import 'package:sj_app/data/repositories/store_order_repository.dart';
import 'package:sj_app/data/services/auth_service.dart';
import 'package:sj_app/data/services/email_service.dart';
import 'package:sj_app/features/splash/splash_screen.dart';
import 'package:sj_app/state/auth_controller.dart';
import 'package:sj_app/state/cart_controller.dart';
import 'package:sj_app/state/catalog_data_controller.dart';

class SammyJewellersApp extends StatefulWidget {
  const SammyJewellersApp({super.key});

  @override
  State<SammyJewellersApp> createState() => _SammyJewellersAppState();
}

class _SammyJewellersAppState extends State<SammyJewellersApp> {
  bool _logoPrecached = false;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AuthService>(create: (_) => AuthService()),
        Provider<ShopSettingsRepository>(create: (_) => ShopSettingsRepository()),
        Provider<CatalogDisplayRepository>(
          create: (_) => CatalogDisplayRepository(),
        ),
        Provider<ProductRepository>(create: (_) => ProductRepository()),
        Provider<BannerRepository>(create: (_) => BannerRepository()),
        Provider<PawnRepository>(create: (_) => PawnRepository()),
        Provider<EmailService>(
          create: (context) => EmailService(
            shopSettingsRepository: context.read<ShopSettingsRepository>(),
          ),
        ),
        Provider<RateRepository>(
          create: (context) => RateRepository(
            productRepository: context.read<ProductRepository>(),
          ),
        ),
        Provider<OrderRepository>(
          create: (context) => OrderRepository(
            shopSettingsRepository: context.read<ShopSettingsRepository>(),
            emailService: context.read<EmailService>(),
          ),
        ),
        Provider<EnquiryRepository>(
          create: (context) => EnquiryRepository(
            shopSettingsRepository: context.read<ShopSettingsRepository>(),
            emailService: context.read<EmailService>(),
          ),
        ),
        Provider<StoreOrderRepository>(
          create: (context) => StoreOrderRepository(
            shopSettingsRepository: context.read<ShopSettingsRepository>(),
            emailService: context.read<EmailService>(),
          ),
        ),
        Provider<AccountingRepository>(
          create: (context) => AccountingRepository(
            shopSettingsRepository: context.read<ShopSettingsRepository>(),
            emailService: context.read<EmailService>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => AuthController(
            authService: context.read<AuthService>(),
          ),
        ),
        ChangeNotifierProvider(create: (_) => CartController()),
        ChangeNotifierProvider<CatalogDataController>(
          create: (context) => CatalogDataController(
            productRepository: context.read<ProductRepository>(),
            rateRepository: context.read<RateRepository>(),
            shopSettingsRepository: context.read<ShopSettingsRepository>(),
            catalogDisplayRepository: context.read<CatalogDisplayRepository>(),
            bannerRepository: context.read<BannerRepository>(),
          ),
        ),
      ],
      child: MaterialApp(
        title: 'Saamy Jewellers',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: const SplashScreen(),
        builder: (context, child) {
          if (!_logoPrecached) {
            _logoPrecached = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              precacheImage(const AssetImage(BrandLogoMark.assetPath), context);
            });
          }
          return child ?? const SizedBox.shrink();
        },
      ),
    );
  }
}

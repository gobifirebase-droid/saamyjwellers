import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/sammy_logo.dart';
import 'package:sammy_jewellers/features/splash/splash_screen.dart';
import 'package:sammy_jewellers/state/auth_controller.dart';
import 'package:sammy_jewellers/state/cart_controller.dart';
import 'package:sammy_jewellers/state/catalog_data_controller.dart';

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
        ChangeNotifierProvider(create: (_) => AuthController()),
        ChangeNotifierProvider(create: (_) => CartController()),
        Provider<CatalogDataController>(
          create: (_) => CatalogDataController(),
          dispose: (_, controller) => controller.dispose(),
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

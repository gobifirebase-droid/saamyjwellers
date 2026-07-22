import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'controllers/auth_controller.dart';
import 'controllers/cart_controller.dart';
import 'firebase_options.dart';
import 'screens/splash_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/branded_loading.dart';
import 'widgets/sammy_logo.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Show logo immediately — avoid a blank white screen while Firebase boots.
  runApp(const _AppBootstrap());
}

class _AppBootstrap extends StatefulWidget {
  const _AppBootstrap();

  @override
  State<_AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<_AppBootstrap> {
  bool _ready = false;
  Object? _error;
  final _logoPrecacheKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      if (!mounted) return;
      setState(() => _ready = true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Could not start app.\n$_error',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
    }

    if (!_ready) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            key: _logoPrecacheKey,
            builder: (context) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                precacheImage(
                  const AssetImage(BrandLogoMark.assetPath),
                  context,
                );
              });
              return const BrandedLoading(message: 'Loading...');
            },
          ),
        ),
      );
    }

    return const SammyJewellersApp();
  }
}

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
              precacheImage(
                const AssetImage(BrandLogoMark.assetPath),
                context,
              );
            });
          }
          return child ?? const SizedBox.shrink();
        },
      ),
    );
  }
}

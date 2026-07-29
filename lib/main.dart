import 'package:flutter/material.dart';
import 'package:sj_app/app.dart';
import 'package:sj_app/core/firestore/firebase_bootstrap.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/branded_loading.dart';
import 'package:sj_app/core/widgets/sammy_logo.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Show the logo immediately instead of a blank screen while Firebase boots.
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

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      await FirebaseBootstrap.initialize();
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
              child: Text('Could not start app.\n$_error', textAlign: TextAlign.center),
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
            builder: (context) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                precacheImage(const AssetImage(BrandLogoMark.assetPath), context);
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

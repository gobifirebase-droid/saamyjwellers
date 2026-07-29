import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/widgets/branded_loading.dart';
import 'package:sj_app/features/admin/dashboard/admin_dashboard_screen.dart';
import 'package:sj_app/features/catalog/catalog_screen.dart';
import 'package:sj_app/state/auth_controller.dart';
import 'package:sj_app/state/catalog_data_controller.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  double _displayProgress = 0.02;
  String _message = 'Starting…';
  Timer? _crawlTimer;
  CatalogDataController? _catalog;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
  }

  Future<void> _boot() async {
    if (!mounted) return;
    final auth = context.read<AuthController>();
    final catalog = context.read<CatalogDataController>();
    _catalog = catalog;

    setState(() {
      _message = 'Restoring session…';
      _displayProgress = 0.06;
    });

    await Future.wait([
      auth.restoreSession(),
      Future<void>.delayed(const Duration(milliseconds: 350)),
    ]);
    if (!mounted) return;

    // Staff → admin dashboard without loading the product catalog.
    if (auth.shouldShowAdminShell) {
      setState(() {
        _message = 'Opening admin…';
        _displayProgress = 1;
      });
      await Future<void>.delayed(const Duration(milliseconds: 180));
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
      );
      return;
    }

    // Customer (default) → start catalog streams and wait with % progress.
    catalog.ensureStarted();
    catalog.addListener(_onCatalogProgress);
    _startCrawl(catalog);
    _onCatalogProgress();

    await catalog.waitUntilReady();
    if (!mounted) return;

    catalog.removeListener(_onCatalogProgress);
    _crawlTimer?.cancel();

    setState(() {
      _message = 'Opening shop…';
      _displayProgress = 1;
    });
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const CatalogScreen()),
    );
  }

  void _onCatalogProgress() {
    if (!mounted) return;
    final catalog = _catalog;
    if (catalog == null) return;
    setState(() {
      _message = catalog.statusMessage;
      _displayProgress = _displayProgress > catalog.progress
          ? _displayProgress
          : catalog.progress;
    });
  }

  /// Soft crawl so the bar keeps moving while Firestore is slow.
  void _startCrawl(CatalogDataController catalog) {
    _crawlTimer?.cancel();
    _crawlTimer = Timer.periodic(const Duration(milliseconds: 220), (_) {
      if (!mounted || catalog.isCatalogReady) return;
      setState(() {
        const ceiling = 0.88;
        if (_displayProgress < ceiling) {
          _displayProgress = (_displayProgress + 0.008).clamp(0.0, ceiling);
        }
        _message = catalog.statusMessage;
      });
    });
  }

  @override
  void dispose() {
    _crawlTimer?.cancel();
    _catalog?.removeListener(_onCatalogProgress);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BrandedLoading(
        message: _message,
        progress: _displayProgress,
      ),
    );
  }
}

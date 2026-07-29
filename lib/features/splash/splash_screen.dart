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
  bool _finishing = false;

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
    _finishing = true;

    // Always ease from wherever we are (e.g. 79%) up to 100% — never jump.
    await _animateToComplete();
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const CatalogScreen()),
    );
  }

  Future<void> _animateToComplete() async {
    setState(() => _message = 'Opening shop…');
    // Step by ~2–3% so 79→100 is visible (~8–12 ticks).
    while (mounted && _displayProgress < 0.999) {
      final remaining = 1.0 - _displayProgress;
      final step = remaining > 0.12
          ? 0.03
          : (remaining > 0.05 ? 0.02 : 0.01);
      setState(() {
        _displayProgress = (_displayProgress + step).clamp(0.0, 1.0);
        _message = 'Opening shop…';
      });
      await Future<void>.delayed(
        Duration(milliseconds: _displayProgress >= 0.96 ? 220 : 140),
      );
    }
    if (mounted) {
      setState(() => _displayProgress = 1.0);
    }
  }

  void _onCatalogProgress() {
    if (!mounted || _finishing) return;
    final catalog = _catalog;
    if (catalog == null) return;
    setState(() {
      _message = catalog.statusMessage;
      // Cap live catalog progress so ready-state cannot jump 79%→100%.
      // Finish animation owns 88%→100%.
      final capped = catalog.progress.clamp(0.0, 0.88);
      if (capped > _displayProgress) {
        _displayProgress = capped;
      }
    });
  }

  /// Soft crawl so the bar keeps moving while Firestore is slow.
  void _startCrawl(CatalogDataController catalog) {
    _crawlTimer?.cancel();
    _crawlTimer = Timer.periodic(const Duration(milliseconds: 160), (_) {
      if (!mounted || catalog.isCatalogReady || _finishing) return;
      setState(() {
        const ceiling = 0.86;
        if (_displayProgress < ceiling) {
          final step = _displayProgress < 0.55
              ? 0.012
              : (_displayProgress < 0.72 ? 0.008 : 0.005);
          _displayProgress = (_displayProgress + step).clamp(0.0, ceiling);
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

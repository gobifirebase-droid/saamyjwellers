import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sj_app/core/firestore/resilient_snapshots.dart';
import 'package:sj_app/data/models/banner_model.dart';
import 'package:sj_app/data/models/catalog_display_settings.dart';
import 'package:sj_app/data/models/product_model.dart';
import 'package:sj_app/data/models/shop_settings.dart';
import 'package:sj_app/data/repositories/banner_repository.dart';
import 'package:sj_app/data/repositories/catalog_display_repository.dart';
import 'package:sj_app/data/repositories/product_repository.dart';
import 'package:sj_app/data/repositories/rate_repository.dart';
import 'package:sj_app/data/repositories/shop_settings_repository.dart';

/// Owns the customer catalog's live Firestore streams for the whole app
/// lifetime (registered once in `app.dart`).
///
/// Streams are started lazily via [ensureStarted] so an admin session can
/// open the dashboard without downloading the product catalog.
class CatalogDataController extends ChangeNotifier {
  CatalogDataController({
    required this.productRepository,
    required this.rateRepository,
    required this.shopSettingsRepository,
    required this.catalogDisplayRepository,
    required this.bannerRepository,
  });

  final ProductRepository productRepository;
  final RateRepository rateRepository;
  final ShopSettingsRepository shopSettingsRepository;
  final CatalogDisplayRepository catalogDisplayRepository;
  final BannerRepository bannerRepository;

  bool _started = false;
  bool _disposed = false;

  _CachedBroadcastStream<List<ProductModel>>? _products;
  _CachedBroadcastStream<MetalRates>? _rates;
  _CachedBroadcastStream<ShopSettings>? _shopSettings;
  _CachedBroadcastStream<CatalogDisplaySettings>? _catalogDisplay;
  _CachedBroadcastStream<List<BannerModel>>? _banners;

  final List<StreamSubscription<dynamic>> _readySubs = [];

  bool _hasRates = false;
  bool _hasProducts = false;
  bool _hasSettings = false;
  bool _hasDisplay = false;
  bool _hasBanners = false;

  /// 0–1 while the first products snapshot is being parsed on the client.
  double _productPrimeFraction = 0;

  bool get isStarted => _started;

  /// Minimum data needed to show the customer home catalog.
  bool get isCatalogReady => _hasRates && _hasProducts;

  /// 0–1 readiness for UI. Products weigh heaviest.
  double get progress {
    if (!_started) return 0;
    if (isCatalogReady) {
      var bonus = 0.0;
      if (_hasSettings) bonus += 0.04;
      if (_hasDisplay) bonus += 0.03;
      if (_hasBanners) bonus += 0.03;
      return (0.9 + bonus).clamp(0.0, 1.0);
    }
    var p = 0.08; // started
    if (_hasRates) p += 0.18;
    if (_hasSettings) p += 0.06;
    if (_hasDisplay) p += 0.04;
    if (_hasBanners) p += 0.04;
    // Map product parse 0→1 into ~36%→88% so splash keeps moving 63→90.
    if (_hasProducts) {
      p += 0.50;
    } else {
      p += 0.50 * _productPrimeFraction.clamp(0.0, 1.0);
    }
    return p.clamp(0.0, 0.92);
  }

  String get statusMessage {
    if (!_started) return 'Starting…';
    if (isCatalogReady) return 'Opening shop…';
    if (!_hasRates) return 'Loading rates…';
    if (!_hasProducts) {
      if (_productPrimeFraction > 0.02) {
        final pct = (_productPrimeFraction * 100).round().clamp(1, 99);
        return 'Loading products… $pct%';
      }
      return 'Loading products…';
    }
    return 'Loading…';
  }

  /// Starts catalog Firestore listeners once. Safe to call repeatedly.
  void ensureStarted() {
    if (_started || _disposed) return;
    _started = true;

    _rates = _CachedBroadcastStream(rateRepository.watchRates());
    _products = _CachedBroadcastStream(
      productRepository.watchProducts(
        onPrimeProgress: (fraction) {
          if (_disposed || _hasProducts) return;
          final next = fraction.clamp(0.0, 1.0);
          if ((next - _productPrimeFraction).abs() < 0.01 && next < 1.0) return;
          _productPrimeFraction = next;
          notifyListeners();
        },
      ),
    );
    _shopSettings = _CachedBroadcastStream(
      _delayed(const Duration(milliseconds: 250), shopSettingsRepository.watch),
    );
    _catalogDisplay = _CachedBroadcastStream(
      _delayed(const Duration(milliseconds: 400), catalogDisplayRepository.watch),
    );
    _banners = _CachedBroadcastStream(
      _delayed(
        const Duration(milliseconds: 550),
        bannerRepository.watchActiveBanners,
      ),
    );

    _readySubs.addAll([
      _rates!.stream.listen((_) => _markReady(() => _hasRates = true)),
      _products!.stream.listen((_) => _markReady(() {
            _hasProducts = true;
            _productPrimeFraction = 1.0;
          })),
      _shopSettings!.stream.listen((_) => _markReady(() => _hasSettings = true)),
      _catalogDisplay!.stream.listen((_) => _markReady(() => _hasDisplay = true)),
      _banners!.stream.listen((_) => _markReady(() => _hasBanners = true)),
    ]);

    notifyListeners();
  }

  /// Waits until rates + products have arrived (or [timeout]).
  Future<bool> waitUntilReady({
    Duration timeout = const Duration(seconds: 90),
  }) async {
    ensureStarted();
    if (isCatalogReady) return true;

    final completer = Completer<bool>();
    void listener() {
      if (isCatalogReady && !completer.isCompleted) {
        completer.complete(true);
      }
    }

    addListener(listener);
    final timedOut = await Future.any<bool>([
      completer.future,
      Future<bool>.delayed(timeout, () => false),
    ]);
    removeListener(listener);
    if (!completer.isCompleted) {
      // Timed out — still navigate; CatalogScreen can show its own error/loading.
      return timedOut;
    }
    return true;
  }

  Stream<List<ProductModel>> get productsStream {
    ensureStarted();
    return _products!.stream;
  }

  Stream<MetalRates> get ratesStream {
    ensureStarted();
    return _rates!.stream;
  }

  Stream<ShopSettings> get shopSettingsStream {
    ensureStarted();
    return _shopSettings!.stream;
  }

  Stream<CatalogDisplaySettings> get catalogDisplayStream {
    ensureStarted();
    return _catalogDisplay!.stream;
  }

  Stream<List<BannerModel>> get bannersStream {
    ensureStarted();
    return _banners!.stream;
  }

  void _markReady(void Function() flag) {
    if (_disposed) return;
    flag();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final sub in _readySubs) {
      sub.cancel();
    }
    _readySubs.clear();
    _products?.dispose();
    _rates?.dispose();
    _shopSettings?.dispose();
    _catalogDisplay?.dispose();
    _banners?.dispose();
    super.dispose();
  }

  static Stream<T> _delayed<T>(Duration delay, Stream<T> Function() open) async* {
    await Future<void>.delayed(delay);
    yield* open();
  }
}

/// Permanent upstream listener + last-value replay for catalog screens.
class _CachedBroadcastStream<T> {
  _CachedBroadcastStream(Stream<T> source) {
    _subscription = source.listen(
      (value) {
        _hasValue = true;
        _lastValue = value;
        _lastError = null;
        _lastStackTrace = null;
        for (final controller in List<MultiStreamController<T>>.of(_listeners)) {
          controller.addSync(value);
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (_hasValue && isRetryableFirestoreError(error)) {
          return;
        }
        _lastError = error;
        _lastStackTrace = stackTrace;
        for (final controller in List<MultiStreamController<T>>.of(_listeners)) {
          controller.addErrorSync(error, stackTrace);
        }
      },
    );
  }

  late final StreamSubscription<T> _subscription;
  final List<MultiStreamController<T>> _listeners = [];
  bool _hasValue = false;
  T? _lastValue;
  Object? _lastError;
  StackTrace? _lastStackTrace;

  Stream<T> get stream => Stream<T>.multi((controller) {
        _listeners.add(controller);
        if (_hasValue) {
          controller.addSync(_lastValue as T);
        } else {
          final error = _lastError;
          if (error != null) {
            controller.addErrorSync(error, _lastStackTrace);
          }
        }
        controller.onCancel = () => _listeners.remove(controller);
      }, isBroadcast: true);

  void dispose() {
    _subscription.cancel();
    for (final controller in List<MultiStreamController<T>>.of(_listeners)) {
      controller.close();
    }
    _listeners.clear();
  }
}

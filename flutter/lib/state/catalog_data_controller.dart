import 'dart:async';

import 'package:sammy_jewellers/data/models/banner_model.dart';
import 'package:sammy_jewellers/data/models/catalog_display_settings.dart';
import 'package:sammy_jewellers/data/models/product_model.dart';
import 'package:sammy_jewellers/data/models/shop_settings.dart';
import 'package:sammy_jewellers/data/repositories/banner_repository.dart';
import 'package:sammy_jewellers/data/repositories/catalog_display_repository.dart';
import 'package:sammy_jewellers/data/repositories/product_repository.dart';
import 'package:sammy_jewellers/data/repositories/rate_repository.dart';
import 'package:sammy_jewellers/data/repositories/shop_settings_repository.dart';

/// Owns the customer catalog's Firestore repositories + live streams for the
/// whole app lifetime (registered once in `app.dart`).
///
/// Previously `CatalogScreen` created its own repositories/streams as
/// instance fields. That meant every time it was recreated — e.g. an admin
/// switching out of the shop view and back, which does
/// `Navigator.pushAndRemoveUntil(... => CatalogScreen())` — every Firestore
/// listener (products, rates, banners, shop + catalog display settings) was
/// torn down and re-subscribed from scratch, so the catalog had to reload
/// everything before it could render again.
///
/// Owning the streams here instead means the underlying Firestore listeners
/// (and their most recent values) stay alive across that navigation. A newly
/// mounted `CatalogScreen` gets the cached value instantly instead of waiting
/// on a fresh fetch.
class CatalogDataController {
  CatalogDataController({
    ProductRepository? productRepository,
    RateRepository? rateRepository,
    ShopSettingsRepository? shopSettingsRepository,
    CatalogDisplayRepository? catalogDisplayRepository,
    BannerRepository? bannerRepository,
  })  : productRepository = productRepository ?? ProductRepository(),
        rateRepository = rateRepository ?? RateRepository(),
        shopSettingsRepository =
            shopSettingsRepository ?? ShopSettingsRepository(),
        catalogDisplayRepository =
            catalogDisplayRepository ?? CatalogDisplayRepository(),
        bannerRepository = bannerRepository ?? BannerRepository() {
    _products = _CachedBroadcastStream(this.productRepository.watchProducts());
    _rates = _CachedBroadcastStream(this.rateRepository.watchRates());
    _shopSettings =
        _CachedBroadcastStream(this.shopSettingsRepository.watch());
    _catalogDisplay =
        _CachedBroadcastStream(this.catalogDisplayRepository.watch());
    _banners =
        _CachedBroadcastStream(this.bannerRepository.watchActiveBanners());
  }

  final ProductRepository productRepository;
  final RateRepository rateRepository;
  final ShopSettingsRepository shopSettingsRepository;
  final CatalogDisplayRepository catalogDisplayRepository;
  final BannerRepository bannerRepository;

  late final _CachedBroadcastStream<List<ProductModel>> _products;
  late final _CachedBroadcastStream<MetalRates> _rates;
  late final _CachedBroadcastStream<ShopSettings> _shopSettings;
  late final _CachedBroadcastStream<CatalogDisplaySettings> _catalogDisplay;
  late final _CachedBroadcastStream<List<BannerModel>> _banners;

  Stream<List<ProductModel>> get productsStream => _products.stream;
  Stream<MetalRates> get ratesStream => _rates.stream;
  Stream<ShopSettings> get shopSettingsStream => _shopSettings.stream;
  Stream<CatalogDisplaySettings> get catalogDisplayStream =>
      _catalogDisplay.stream;
  Stream<List<BannerModel>> get bannersStream => _banners.stream;

  /// Only called if this controller is ever recreated (e.g. in a test); the
  /// app-root instance normally lives for the whole process.
  void dispose() {
    _products.dispose();
    _rates.dispose();
    _shopSettings.dispose();
    _catalogDisplay.dispose();
    _banners.dispose();
  }
}

/// Wraps a source [Stream] with a permanent listener and a cache of its most
/// recent value/error, re-exposed as a broadcast stream that replays that
/// last value to every new listener as soon as it subscribes.
///
/// This is what keeps the source subscription (a Firestore snapshot
/// listener) alive even while nothing is currently listening to [stream],
/// and lets a screen that (re)mounts later render instantly from the cache
/// instead of waiting for a fresh round trip.
///
/// Built on [Stream.multi] rather than `StreamController.broadcast()`: a
/// plain broadcast controller only runs its `onListen` callback on the
/// 0-\>1 listener transition, so if a stray extra subscriber is ever left
/// around (e.g. a widget that should have been disposed but wasn't), every
/// *later* subscriber would silently miss the cache replay and just hang
/// waiting for the next upstream event. `Stream.multi` invokes its callback
/// once per `listen()` call regardless of how many other listeners already
/// exist, so every new subscriber is guaranteed its own replay of the
/// current cached value.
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
        if (_hasValue) controller.addSync(_lastValue as T);
        final error = _lastError;
        if (error != null) controller.addErrorSync(error, _lastStackTrace);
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

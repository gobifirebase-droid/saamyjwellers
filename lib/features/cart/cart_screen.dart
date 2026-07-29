import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import 'package:sj_app/core/responsive/responsive.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/enquiry_form_dialog.dart';
import 'package:sj_app/data/models/shop_settings.dart';
import 'package:sj_app/data/repositories/enquiry_repository.dart';
import 'package:sj_app/data/repositories/order_repository.dart';
import 'package:sj_app/data/repositories/shop_settings_repository.dart';
import 'package:sj_app/features/auth/auth_gate.dart';
import 'package:sj_app/features/auth/login_screen.dart';
import 'package:sj_app/features/cart/order_success_screen.dart';
import 'package:sj_app/features/cart/widgets/cart_item_tile.dart';
import 'package:sj_app/features/cart/widgets/checkout_details_dialog.dart';
import 'package:sj_app/features/cart/widgets/interest_details_dialog.dart';
import 'package:sj_app/state/auth_controller.dart';
import 'package:sj_app/state/cart_controller.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  bool _buying = false;
  late final OrderRepository _orderRepository;
  late final EnquiryRepository _enquiryRepository;
  late final ShopSettingsRepository _shopSettingsRepository;
  late final Stream<ShopSettings> _shopSettingsStream;
  /// Latest settings from the cart stream — thank-you must not block on a fresh get.
  ShopSettings _cachedSettings = ShopSettings.defaults();

  @override
  void initState() {
    super.initState();
    _orderRepository = context.read<OrderRepository>();
    _enquiryRepository = context.read<EnquiryRepository>();
    _shopSettingsRepository = context.read<ShopSettingsRepository>();
    _shopSettingsStream = _shopSettingsRepository.watch();
  }

  Future<void> _showInterestThanks({String customerName = ''}) async {
    if (!mounted) return;
    await showEnquirySubmittedDialog(
      context: context,
      settings: _cachedSettings,
      customerName: customerName,
    );
  }

  Future<void> _submitInterest() async {
    final cart = context.read<CartController>();
    if (cart.items.isEmpty) return;

    final user = context.read<AuthController>().user;
    final details = await showInterestDetailsDialog(
      context: context,
      defaultName: user?.name ?? '',
      defaultMobile: user?.contact ?? '',
    );
    if (details == null || !mounted) return;

    final items = List.of(cart.items);
    setState(() => _buying = true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(),
          ),
        ),
      ),
    );

    try {
      await _enquiryRepository.submitInterest(
        customerName: details.name,
        mobileNumber: details.mobile,
        city: details.city,
        email: details.email,
        notes: details.notes,
        items: items,
        userId: user?.id,
        username: user?.username,
      );
      cart.clear();
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // loading
      if (mounted) setState(() => _buying = false);
      await _showInterestThanks(customerName: details.name);
      if (!mounted) return;
      Navigator.of(context).pop(); // leave cart
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // loading
      setState(() => _buying = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _placeOrder() async {
    final cart = context.read<CartController>();

    if (cart.items.isEmpty) return;

    final ok = await ensureLoggedInForOrder(context);
    if (!ok || !mounted) return;

    var user = context.read<AuthController>().user;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please sign in to place your order.'),
        ),
      );
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => const LoginScreen(popOnSuccess: true),
        ),
      );
      if (!mounted) return;
      user = context.read<AuthController>().user;
      if (user == null) return;
    }

    final delivery = await showCheckoutDetailsDialog(
      context: context,
      defaultMobile: user.contact,
    );
    if (delivery == null || !mounted) return;

    final items = List.of(cart.items);
    final placeFuture = _orderRepository.placeOrder(
      user: user,
      items: items,
      deliveryAddress: delivery.address,
      mobileNumber: delivery.mobile,
      city: delivery.city,
      pincode: delivery.pincode,
    );

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => OrderSuccessScreen(
          placeOrderFuture: placeFuture,
          onPlaced: cart.clear,
        ),
      ),
    );
  }

  Future<void> _onPrimaryAction(bool onlineMode) async {
    if (onlineMode) {
      await _placeOrder();
    } else {
      await _submitInterest();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartController>();
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final isWideScreen = AppResponsive.of(context).isTablet ||
        AppResponsive.of(context).isDesktop;
    final itemCount = cart.items.fold<int>(0, (s, i) => s + i.quantity);

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: Text(
          'Your Cart',
          style: GoogleFonts.cinzel(
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: AppColors.headerGradient),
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
        child: cart.items.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [
                              AppColors.champagne,
                              AppColors.softGoldBg,
                            ],
                          ),
                          border: Border.all(
                            color: AppColors.gold.withValues(alpha: 0.55),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.gold.withValues(alpha: 0.2),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.shopping_bag_outlined,
                          size: 40,
                          color: AppColors.deepGold.withValues(alpha: 0.85),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Your cart is empty',
                        style: GoogleFonts.cinzel(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.deepGold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Browse the catalogue and add pieces you love.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.black.withValues(alpha: 0.55),
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 20),
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(
                          'Continue shopping',
                          style: GoogleFonts.cinzel(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : StreamBuilder<ShopSettings>(
                stream: _shopSettingsStream,
                builder: (context, settingsSnap) {
                  final settings = settingsSnap.data ?? ShopSettings.defaults();
                  _cachedSettings = settings;
                  final canBuy = settings.allowsOrderCheckout(
                    cart.items.map((i) => i.product),
                  );
                  final content = Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            gradient: LinearGradient(
                              colors: [
                                Colors.white,
                                AppColors.champagne.withValues(alpha: 0.9),
                              ],
                            ),
                            border: Border.all(
                              color: AppColors.gold.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                canBuy
                                    ? Icons.shopping_bag_outlined
                                    : Icons.support_agent_outlined,
                                color: AppColors.deepGold,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      canBuy
                                          ? 'Ready to order'
                                          : 'Share your interest',
                                      style: GoogleFonts.cinzel(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                        color: AppColors.charcoal,
                                      ),
                                    ),
                                    Text(
                                      '$itemCount item${itemCount == 1 ? '' : 's'} · Pay at store',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.black.withValues(
                                          alpha: 0.55,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!settings.onlineMode)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                            decoration: BoxDecoration(
                              color: AppColors.softGoldBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.gold.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.info_outline,
                                  color: AppColors.deepGold,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    canBuy
                                        ? 'Store is offline, but these products can still be ordered.'
                                        : 'Online ordering is paused. Share your details and our sales team will contact you.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.black.withValues(alpha: 0.7),
                                      height: 1.3,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Expanded(
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                          itemCount: cart.items.length,
                          separatorBuilder: (_, i) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final item = cart.items[index];
                            return CartItemTile(
                              item: item,
                              onIncrement: () => cart.updateQty(
                                item.product.id,
                                item.quantity + 1,
                              ),
                              onDecrement: () => cart.updateQty(
                                item.product.id,
                                item.quantity - 1,
                              ),
                              onRemove: () => cart.remove(item.product.id),
                            );
                          },
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: AppColors.headerGradient,
                          ),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(22),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.gold.withValues(alpha: 0.35),
                              blurRadius: 16,
                              offset: const Offset(0, -4),
                            ),
                          ],
                        ),
                        child: SafeArea(
                          top: false,
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Total',
                                    style: GoogleFonts.cinzel(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerRight,
                                      child: Text(
                                        currency.format(cart.total),
                                        maxLines: 1,
                                        style: GoogleFonts.cinzel(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.lightGold,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: _buying
                                      ? null
                                      : () => _onPrimaryAction(canBuy),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: AppColors.deepGold,
                                    minimumSize: const Size(0, 50),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  child: _buying
                                      ? const SizedBox(
                                          height: 22,
                                          width: 22,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Text(
                                          canBuy ? 'Buy now' : 'I am interested',
                                          style: GoogleFonts.cinzel(
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 1,
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );

                  if (!isWideScreen) return content;
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: content,
                    ),
                  );
                },
              ),
      ),
    );
  }
}

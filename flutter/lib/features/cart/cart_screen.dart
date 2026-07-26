import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import 'package:sammy_jewellers/core/responsive/responsive.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/enquiry_form_dialog.dart';
import 'package:sammy_jewellers/data/models/shop_settings.dart';
import 'package:sammy_jewellers/data/repositories/enquiry_repository.dart';
import 'package:sammy_jewellers/data/repositories/order_repository.dart';
import 'package:sammy_jewellers/data/repositories/shop_settings_repository.dart';
import 'package:sammy_jewellers/features/auth/auth_gate.dart';
import 'package:sammy_jewellers/features/auth/login_screen.dart';
import 'package:sammy_jewellers/features/cart/order_success_screen.dart';
import 'package:sammy_jewellers/features/cart/widgets/cart_item_tile.dart';
import 'package:sammy_jewellers/features/cart/widgets/checkout_details_dialog.dart';
import 'package:sammy_jewellers/features/cart/widgets/interest_details_dialog.dart';
import 'package:sammy_jewellers/state/auth_controller.dart';
import 'package:sammy_jewellers/state/cart_controller.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  bool _buying = false;
  final _orderRepository = OrderRepository();
  final _enquiryRepository = EnquiryRepository();
  final _shopSettingsRepository = ShopSettingsRepository();
  // Cached once so cart-quantity setStates don't resubscribe the stream.
  late final Stream<ShopSettings> _shopSettingsStream =
      _shopSettingsRepository.watch();

  Future<void> _showInterestThanks() async {
    if (!mounted) return;
    final settings = await _shopSettingsRepository.get();
    if (!mounted) return;
    await showEnquirySubmittedDialog(
      context: context,
      settings: settings,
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

    setState(() => _buying = true);
    try {
      await _enquiryRepository.submitInterest(
        customerName: details.name,
        mobileNumber: details.mobile,
        city: details.city,
        email: details.email,
        notes: details.notes,
        items: cart.items,
        userId: user?.id,
        username: user?.username,
      );
      cart.clear();
      if (!mounted) return;
      // Shop email is sent in the background by the repository.
      await _showInterestThanks();
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _buying = false);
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
            gradient: LinearGradient(
              colors: [
                Color(0xFF7A6210),
                AppColors.deepGold,
                AppColors.richGold,
              ],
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
        child: cart.items.isEmpty
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.shopping_bag_outlined,
                      size: 56,
                      color: AppColors.gold.withValues(alpha: 0.7),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Your cart is empty',
                      style: GoogleFonts.cinzel(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.deepGold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Add jewellery from the catalogue',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              )
            : StreamBuilder<ShopSettings>(
                stream: _shopSettingsStream,
                builder: (context, settingsSnap) {
                  final settings = settingsSnap.data ?? ShopSettings.defaults();
                  final canBuy = settings.allowsOrderCheckout(
                    cart.items.map((i) => i.product),
                  );
                  final content = Column(
                    children: [
                      if (!settings.onlineMode)
                        Material(
                          color: AppColors.softGoldBg,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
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
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                          itemCount: cart.items.length,
                          separatorBuilder: (_, i) => const SizedBox(height: 12),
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
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        decoration: BoxDecoration(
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
                              color: AppColors.gold.withValues(alpha: 0.35),
                              blurRadius: 14,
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
                                          fontSize: 20,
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
                                    minimumSize: const Size(0, 48),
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

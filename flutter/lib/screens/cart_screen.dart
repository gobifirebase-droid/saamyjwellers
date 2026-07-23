import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../controllers/auth_controller.dart';
import '../controllers/cart_controller.dart';
import '../models/shop_settings.dart';
import '../services/order_service.dart';
import '../services/product_service.dart';
import '../theme/app_theme.dart';
import '../utils/auth_gate.dart';
import '../widgets/enquiry_form_dialog.dart';
import '../widgets/product_image.dart';
import 'login_screen.dart';
import 'order_success_screen.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  bool _buying = false;
  final _orderService = OrderService();
  final _productService = ProductService();
  // Cached once so cart-quantity setStates don't tear down and restart the
  // underlying poll/REST-fallback loop before it can finish (see
  // CatalogScreen for the full explanation).
  late final Stream<ShopSettings> _shopSettingsStream =
      _productService.watchShopSettings();

  Future<_CheckoutDetails?> _askDeliveryDetails(String defaultMobile) async {
    return showDialog<_CheckoutDetails>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _CheckoutDetailsDialog(defaultMobile: defaultMobile),
    );
  }

  Future<_InterestDetails?> _askInterestDetails({
    String defaultName = '',
    String defaultMobile = '',
  }) async {
    return showDialog<_InterestDetails>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _InterestDetailsDialog(
        defaultName: defaultName,
        defaultMobile: defaultMobile,
      ),
    );
  }

  Future<void> _showInterestThanks() async {
    if (!mounted) return;
    final settings = await _productService.getShopSettings();
    if (!mounted) return;
    await showEnquirySubmittedDialog(context: context, settings: settings);
  }

  Future<void> _submitInterest() async {
    final cart = context.read<CartController>();
    if (cart.items.isEmpty) return;

    final user = context.read<AuthController>().user;
    final details = await _askInterestDetails(
      defaultName: user?.name ?? '',
      defaultMobile: user?.contact ?? '',
    );
    if (details == null || !mounted) return;

    setState(() => _buying = true);
    try {
      await _orderService.submitInterest(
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
        SnackBar(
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

    final delivery = await _askDeliveryDetails(user.contact);
    if (delivery == null || !mounted) return;

    setState(() => _buying = true);
    try {
      final order = await _orderService.placeOrder(
        user: user,
        items: cart.items,
        deliveryAddress: delivery.address,
        mobileNumber: delivery.mobile,
        city: delivery.city,
        pincode: delivery.pincode,
      );
      cart.clear();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => OrderSuccessScreen(order: order),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _buying = false);
    }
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
        flexibleSpace: Container(
          decoration: const BoxDecoration(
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
                    Text(
                      'Add jewellery from the catalogue',
                      style: const TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              )
            : StreamBuilder<ShopSettings>(
                stream: _shopSettingsStream,
                builder: (context, settingsSnap) {
                  final online = settingsSnap.data?.onlineMode ?? true;
                  return Column(
                children: [
                  if (!online)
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
                                'Online ordering is paused. Share your details and our sales team will contact you.',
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
                        return Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Colors.white,
                                AppColors.champagne.withValues(alpha: 0.75),
                              ],
                            ),
                            border: Border.all(
                              color: AppColors.gold.withValues(alpha: 0.55),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.gold.withValues(alpha: 0.2),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: SizedBox(
                                    width: 72,
                                    height: 72,
                                    child: ProductImage(
                                      imageUrl: item.product.imageUrl,
                                      emoji: item.product.imageEmoji,
                                      borderRadius: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.product.displayProductId,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.cinzel(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15,
                                          color: AppColors.charcoal,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${item.product.forLabel} · '
                                        '${item.product.weightGrams.toStringAsFixed(1)}g',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.black54,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        currency.format(item.lineTotal),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                          color: AppColors.deepGold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _QtyButton(
                                          icon: Icons.remove,
                                          onTap: () => cart.updateQty(
                                            item.product.id,
                                            item.quantity - 1,
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          child: Text(
                                            '${item.quantity}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 15,
                                            ),
                                          ),
                                        ),
                                        _QtyButton(
                                          icon: Icons.add,
                                          onTap: () => cart.updateQty(
                                            item.product.id,
                                            item.quantity + 1,
                                          ),
                                        ),
                                      ],
                                    ),
                                    IconButton(
                                      tooltip: 'Remove',
                                      onPressed: () =>
                                          cart.remove(item.product.id),
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: AppColors.deepGold,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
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
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                                  : () => _onPrimaryAction(online),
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
                                      online ? 'Buy now' : 'I am interested',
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
                },
              ),
      ),
    );
  }
}

class _CheckoutDetails {
  const _CheckoutDetails({
    required this.address,
    required this.mobile,
    required this.city,
    required this.pincode,
  });

  final String address;
  final String mobile;
  final String city;
  final String pincode;
}

class _CheckoutDetailsDialog extends StatefulWidget {
  const _CheckoutDetailsDialog({required this.defaultMobile});

  final String defaultMobile;

  @override
  State<_CheckoutDetailsDialog> createState() => _CheckoutDetailsDialogState();
}

class _CheckoutDetailsDialogState extends State<_CheckoutDetailsDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _mobileCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _pincodeCtrl;

  @override
  void initState() {
    super.initState();
    _mobileCtrl = TextEditingController(text: widget.defaultMobile);
    _addressCtrl = TextEditingController();
    _cityCtrl = TextEditingController();
    _pincodeCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _mobileCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _pincodeCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      _CheckoutDetails(
        address: _addressCtrl.text.trim(),
        mobile: _mobileCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        pincode: _pincodeCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Delivery details',
        style: GoogleFonts.cinzel(fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.softGoldBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.storefront_outlined,
                      color: AppColors.deepGold,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Payment: Pay at store\n'
                        'No online payment — settle when you visit.',
                        style: GoogleFonts.cinzel(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.charcoal,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _mobileCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Mobile number *',
                  prefixIcon: const Icon(Icons.phone_outlined),
                ),
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (t.isEmpty) return 'Enter mobile number';
                  if (t.length < 10) return 'Enter a valid mobile number';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _addressCtrl,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Delivery / contact address *',
                  alignLabelWithHint: true,
                  prefixIcon: const Icon(Icons.location_on_outlined),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Enter address';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _cityCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'City *',
                  prefixIcon: const Icon(Icons.location_city_outlined),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Enter city';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _pincodeCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Pincode *',
                  prefixIcon: const Icon(Icons.pin_outlined),
                ),
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (t.isEmpty) return 'Enter pincode';
                  if (!RegExp(r'^\d{6}$').hasMatch(t)) {
                    return 'Enter a valid 6-digit pincode';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text('Place order'),
        ),
      ],
    );
  }
}

class _InterestDetails {
  const _InterestDetails({
    required this.name,
    required this.mobile,
    required this.city,
    this.email = '',
    this.notes = '',
  });

  final String name;
  final String mobile;
  final String city;
  final String email;
  final String notes;
}

class _InterestDetailsDialog extends StatefulWidget {
  const _InterestDetailsDialog({
    this.defaultName = '',
    this.defaultMobile = '',
  });

  final String defaultName;
  final String defaultMobile;

  @override
  State<_InterestDetailsDialog> createState() => _InterestDetailsDialogState();
}

class _InterestDetailsDialogState extends State<_InterestDetailsDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _mobileCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _notesCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.defaultName);
    _mobileCtrl = TextEditingController(text: widget.defaultMobile);
    _emailCtrl = TextEditingController();
    _cityCtrl = TextEditingController();
    _notesCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _emailCtrl.dispose();
    _cityCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      _InterestDetails(
        name: _nameCtrl.text.trim(),
        mobile: _mobileCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        notes: _notesCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Your details',
        style: GoogleFonts.cinzel(fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Online ordering is currently off. Leave your details and we will contact you about the products in your cart.',
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.black54,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Name *',
                  prefixIcon: const Icon(Icons.person_outline),
                ),
                validator: (v) =>
                    (v?.trim().isEmpty ?? true) ? 'Enter your name' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _mobileCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Mobile number *',
                  prefixIcon: const Icon(Icons.phone_outlined),
                ),
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (t.isEmpty) return 'Enter mobile number';
                  if (t.length < 10) return 'Enter a valid mobile number';
                  return null;
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Email (optional)',
                  prefixIcon: const Icon(Icons.email_outlined),
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _cityCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'City *',
                  prefixIcon: const Icon(Icons.location_city_outlined),
                ),
                validator: (v) =>
                    (v?.trim().isEmpty ?? true) ? 'Enter city' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Notes (optional)',
                  prefixIcon: const Icon(Icons.notes_outlined),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text('Submit'),
        ),
      ],
    );
  }
}

class _QtyButton extends StatelessWidget {
  const _QtyButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.softGoldBg,
      shape: const CircleBorder(
        side: BorderSide(color: AppColors.gold),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 16, color: AppColors.deepGold),
        ),
      ),
    );
  }
}

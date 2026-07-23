import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:sammy_jewellers/core/theme/app_theme.dart';
import 'package:sammy_jewellers/core/widgets/sammy_logo.dart';
import 'package:sammy_jewellers/data/models/cart_item.dart';
import 'package:sammy_jewellers/features/catalog/catalog_screen.dart';

class OrderSuccessScreen extends StatelessWidget {
  const OrderSuccessScreen({super.key, required this.order});

  final OrderModel order;

  static const storePhoneDisplay = '0452 2415267';
  static const storePhoneDigits = '04522415267';

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');
    final size = MediaQuery.sizeOf(context);
    final logoSize = (size.width * 0.55).clamp(160.0, 240.0);

    return Scaffold(
      backgroundColor: const Color(0xFF1A0A0A),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: logoSize,
                              maxHeight: logoSize * 1.4,
                            ),
                            child: Image.asset(
                              BrandLogoMark.assetPath,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.lightGold,
                          size: 56,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Order placed successfully',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.cinzel(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: AppColors.lightGold,
                            letterSpacing: 0.6,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color: AppColors.deepGold.withValues(alpha: 0.28),
                            border: Border.all(
                              color: AppColors.lightGold.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Text(
                            'Note down the order details below for future reference.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.cinzel(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.lightGold,
                              height: 1.45,
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        _DarkCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Order details',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.cinzel(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                  color: AppColors.lightGold,
                                  letterSpacing: 1,
                                ),
                              ),
                              const SizedBox(height: 14),
                              _detail('Order ID', order.id),
                              _detail(
                                'Placed at',
                                dateFmt.format(order.placedAt),
                              ),
                              _detail(
                                'Customer',
                                order.customerName.isEmpty
                                    ? order.username
                                    : order.customerName,
                              ),
                              _detail('Mobile', order.mobileNumber),
                              _detail('Address', order.deliveryAddress),
                              _detail('City', order.city),
                              _detail('Pincode', order.pincode),
                              _detail('Payment', 'Pay at store'),
                              _detail(
                                'Amount due',
                                currency.format(order.paidAmount),
                                emphasize: true,
                              ),
                              if (order.items.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Divider(
                                  color: AppColors.gold.withValues(alpha: 0.35),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Items',
                                  style: GoogleFonts.cinzel(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: AppColors.lightGold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                ...order.items.map((item) {
                                  final code = item.productCode.isEmpty
                                      ? item.productId
                                      : item.productCode;
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      '• $code · '
                                      '${item.weightGrams.toStringAsFixed(1)}g × '
                                      '${item.quantity} · '
                                      '${currency.format(item.linePaidAmount)}',
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.88,
                                        ),
                                        fontSize: 13,
                                        height: 1.35,
                                      ),
                                    ),
                                  );
                                }),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Thank you for choosing Saamy Jewellers.\n'
                          'Your order has been placed.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.82),
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _DarkCard(
                          child: Column(
                            children: [
                              Text(
                                'Confirm your order',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.cinzel(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: AppColors.lightGold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Please contact the store to confirm your order.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.8),
                                  fontSize: 13,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 12),
                              InkWell(
                                onTap: () async {
                                  await Clipboard.setData(
                                    const ClipboardData(
                                      text: storePhoneDigits,
                                    ),
                                  );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Store number copied'),
                                    ),
                                  );
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                    horizontal: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    color: AppColors.deepGold.withValues(
                                      alpha: 0.35,
                                    ),
                                    border: Border.all(
                                      color: AppColors.lightGold.withValues(
                                        alpha: 0.55,
                                      ),
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        'Contact store',
                                        style: GoogleFonts.cinzel(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white70,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        storePhoneDisplay,
                                        textAlign: TextAlign.center,
                                        style: GoogleFonts.cinzel(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.lightGold,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Tap to copy',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.white.withValues(
                                            alpha: 0.55,
                                          ),
                                        ),
                                      ),
                                    ],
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
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(
                            builder: (_) => const CatalogScreen(),
                          ),
                          (_) => false,
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.deepGold,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 48),
                      ),
                      child: Text(
                        'Back to catalog',
                        style: GoogleFonts.cinzel(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail(String label, String value, {bool emphasize = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.55),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: emphasize ? 15 : 13,
                fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
                color: emphasize ? AppColors.lightGold : Colors.white,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DarkCard extends StatelessWidget {
  const _DarkCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: const Color(0xFF2A1515),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.45),
        ),
      ),
      child: child,
    );
  }
}

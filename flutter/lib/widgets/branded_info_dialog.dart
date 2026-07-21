import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/shop_settings.dart';
import '../services/product_service.dart';
import '../theme/app_theme.dart';
import 'sammy_logo.dart';

Future<void> showBrandedInfoDialog({
  required BuildContext context,
  required String title,
  required Widget body,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (ctx) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFFFCF6),
                  AppColors.cream,
                  AppColors.softGoldBg,
                ],
              ),
              border: Border.all(
                color: AppColors.gold.withValues(alpha: 0.45),
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.deepGold.withValues(alpha: 0.22),
                  blurRadius: 28,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Stack(
                children: [
                  Positioned(
                    top: -50,
                    right: -40,
                    child: Container(
                      width: 140,
                      height: 140,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            AppColors.richGold.withValues(alpha: 0.22),
                            AppColors.richGold.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(ctx).height * 0.82,
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            BrandLogoMark.assetPath,
                            height: 96,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.high,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'SINCE 1956',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.cinzel(
                              color: AppColors.deepGold,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                              letterSpacing: 3,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            width: 36,
                            height: 3,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              gradient: const LinearGradient(
                                colors: [
                                  AppColors.deepGold,
                                  AppColors.lightGold,
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.cinzel(
                              fontWeight: FontWeight.w700,
                              fontSize: 20,
                              color: AppColors.charcoal,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 16),
                          body,
                          const SizedBox(height: 22),
                          SizedBox(
                            width: double.infinity,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF7A6210),
                                    AppColors.deepGold,
                                    AppColors.richGold,
                                  ],
                                ),
                              ),
                              child: TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  textStyle: GoogleFonts.cinzel(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                                child: const Text('Close'),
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
          ),
        ),
      );
    },
  );
}

class ContactInfoBody extends StatelessWidget {
  const ContactInfoBody({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ShopSettings>(
      stream: ProductService().watchShopSettings(),
      builder: (context, snap) {
        final settings = snap.data ?? ShopSettings.defaults();
        return Column(
          children: [
            _InfoTile(
              icon: Icons.location_on_outlined,
              title: 'Visit us',
              detail: '202 Alagar kovil road,\nMelur, Madurai 625106',
            ),
            const SizedBox(height: 12),
            _InfoTile(
              icon: Icons.phone_outlined,
              title: 'Call us',
              detail: settings.storeContactPhone,
            ),
            const SizedBox(height: 12),
            _InfoTile(
              icon: Icons.email_outlined,
              title: 'Email us',
              detail: settings.storeContactEmail,
            ),
          ],
        );
      },
    );
  }
}

class AboutInfoBody extends StatelessWidget {
  const AboutInfoBody({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.gold.withValues(alpha: 0.28)),
          ),
          child: Text(
            'Saamy Jewellers is a trusted 916 hallmark jewellery store in Melur, Madurai. '
            'We craft and curate gold and silver jewellery with honesty, quality, and care — since 1956.',
            textAlign: TextAlign.center,
            style: GoogleFonts.lato(
              height: 1.5,
              fontSize: 14.5,
              color: AppColors.charcoal.withValues(alpha: 0.85),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.gold.withValues(alpha: 0.28)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                'Our Founder',
                textAlign: TextAlign.center,
                style: GoogleFonts.cinzel(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: AppColors.deepGold,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Arunachalam G',
                textAlign: TextAlign.center,
                style: GoogleFonts.cinzel(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: AppColors.charcoal,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Son of Guru Saamy',
                textAlign: TextAlign.center,
                style: GoogleFonts.lato(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.deepGold.withValues(alpha: 0.9),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Guru Saamy founded Saamy Jewellers and built its foundation of trust. '
                'Today, his son Arunachalam G continues as the current founder, '
                'guiding the store forward and growing the business with the same dedication.',
                textAlign: TextAlign.center,
                style: GoogleFonts.lato(
                  height: 1.5,
                  fontSize: 14,
                  color: AppColors.charcoal.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  AppColors.deepGold.withValues(alpha: 0.15),
                  AppColors.lightGold.withValues(alpha: 0.35),
                ],
              ),
            ),
            child: Icon(icon, color: AppColors.deepGold, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.cinzel(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: AppColors.deepGold,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: GoogleFonts.lato(
                    fontSize: 14,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                    color: AppColors.charcoal,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

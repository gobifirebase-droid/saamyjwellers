import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// Branded full-screen / inline loader: Sammy logo + Loading… message.
class BrandedLoading extends StatelessWidget {
  const BrandedLoading({
    super.key,
    this.message = 'Loading...',
    this.logoSize = 140,
    this.fullScreen = true,
  });

  final String message;
  final double logoSize;
  final bool fullScreen;

  static const logoAsset = 'assets/images/sammy_jewellers_logo.png';

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          logoAsset,
          width: logoSize,
          height: logoSize,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
        ),
        const SizedBox(height: 22),
        Text(
          message,
          textAlign: TextAlign.center,
          style: GoogleFonts.cinzel(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.4,
            color: AppColors.deepGold,
          ),
        ),
        const SizedBox(height: 16),
        const SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(
            strokeWidth: 2.4,
            color: AppColors.deepGold,
          ),
        ),
      ],
    );

    if (!fullScreen) {
      return Center(child: content);
    }

    return ColoredBox(
      color: AppColors.cream,
      child: Container(
        width: double.infinity,
        height: double.infinity,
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
        child: SafeArea(child: Center(child: content)),
      ),
    );
  }
}

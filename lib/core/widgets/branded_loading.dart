import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/sammy_logo.dart';

/// Branded full-screen / inline loader: logo + message + spinner / percent.
class BrandedLoading extends StatelessWidget {
  const BrandedLoading({
    super.key,
    this.message = 'Loading...',
    this.logoSize = 140,
    this.fullScreen = true,
    this.progress,
  });

  final String message;
  final double logoSize;
  final bool fullScreen;

  /// When set (0–1), shows a determinate bar + percentage instead of a spinner.
  final double? progress;

  static const logoAsset = BrandLogoMark.assetPath;

  @override
  Widget build(BuildContext context) {
    Widget buildContent(BoxConstraints constraints) {
      final height = constraints.maxHeight.isFinite
          ? constraints.maxHeight
          : MediaQuery.sizeOf(context).height;
      final compact = height < 420;
      final effectiveLogoSize = compact ? logoSize.clamp(96.0, 120.0) : logoSize;
      final p = progress?.clamp(0.0, 1.0);
      final percent = p == null ? null : (p * 100).round().clamp(0, 100);

      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                BrandLogoMark(size: effectiveLogoSize),
                SizedBox(height: compact ? 14 : 22),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cinzel(
                    fontSize: compact ? 13 : 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.4,
                    color: AppColors.deepGold,
                  ),
                ),
                if (percent != null) ...[
                  SizedBox(height: compact ? 6 : 8),
                  Text(
                    '$percent%',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.lato(
                      fontSize: compact ? 18 : 22,
                      fontWeight: FontWeight.w700,
                      color: AppColors.deepGold,
                    ),
                  ),
                ],
                SizedBox(height: compact ? 12 : 16),
                if (p != null)
                  SizedBox(
                    width: compact ? 180 : 220,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: p,
                        minHeight: 6,
                        backgroundColor: AppColors.gold.withValues(alpha: 0.22),
                        color: AppColors.deepGold,
                      ),
                    ),
                  )
                else
                  const SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: AppColors.deepGold,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    if (!fullScreen) {
      return LayoutBuilder(
        builder: (context, constraints) => buildContent(constraints),
      );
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
            colors: [AppColors.softGoldBg, AppColors.cream, AppColors.ivory],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => buildContent(constraints),
          ),
        ),
      ),
    );
  }
}

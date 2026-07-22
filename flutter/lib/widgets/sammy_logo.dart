import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// Centered brand: logo + Saamy Jewellers + 916 Hallmark Jewellers.
class SammyLogo extends StatelessWidget {
  const SammyLogo({
    super.key,
    this.height = 96,
    this.showSince = true,
    this.horizontalPadding = 0,
    this.dark = false,
  });

  final double height;
  final bool showSince;
  final double horizontalPadding;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final titleColor = dark ? Colors.white : AppColors.deepGold;
    final accent = dark ? AppColors.lightGold : AppColors.gold;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          BrandLogoMark(size: height * 0.95),
          const SizedBox(height: 12),
          BrandWordmark(
            compact: height < 80,
            color: titleColor,
            accent: accent,
            centered: true,
          ),
          const SizedBox(height: 10),
          Bis916TextBadge(compact: height < 80, dark: dark),
          if (showSince) ...[
            const SizedBox(height: 8),
            Text(
              'SINCE 1956',
              textAlign: TextAlign.center,
              style: GoogleFonts.cinzel(
                fontSize: 11,
                letterSpacing: 3,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// App-bar brand in rate-card gold style (legacy compact title).
class SammyLogoBar extends StatelessWidget {
  const SammyLogoBar({super.key, this.height = 44});

  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height + 6,
      child: Row(
        children: [
          BrandLogoMark(size: height * 0.95),
          const SizedBox(width: 8),
          const Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                LogoStyleWordmark(compact: true),
                SizedBox(height: 2),
                Bis916TextBadge(compact: true, dark: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Single gold header: centered brand + stacked Sign in / Contact / About.
class CatalogHeaderBar extends StatelessWidget {
  const CatalogHeaderBar({
    super.key,
    required this.cartCount,
    required this.isAdmin,
    required this.isSignedIn,
    required this.onContact,
    required this.onAbout,
    required this.onCart,
    required this.onSignIn,
    required this.onAdmin,
    required this.onLogout,
    required this.onHome,
    this.userName,
  });

  final int cartCount;
  final bool isAdmin;
  final bool isSignedIn;
  final String? userName;
  final VoidCallback onContact;
  final VoidCallback onAbout;
  final VoidCallback onCart;
  final VoidCallback onSignIn;
  final VoidCallback onAdmin;
  final VoidCallback onLogout;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 420;
    final veryNarrow = width < 360;
    final showWelcome =
        isSignedIn && (userName?.trim().isNotEmpty ?? false);
    final barHeight = (narrow ? 138.0 : 132.0) + (isAdmin ? 26.0 : 0.0);
    final logoHeight = veryNarrow ? 72.0 : (narrow ? 88.0 : 108.0);
    final logoWidth = veryNarrow ? 64.0 : (narrow ? 78.0 : 96.0);
    final sidePad = veryNarrow ? 78.0 : (logoWidth + 12).clamp(86.0, 120.0);

    return Container(
      width: double.infinity,
      height: barHeight,
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF7A6210),
            AppColors.deepGold,
            AppColors.richGold,
          ],
        ),
        border: Border.all(
          color: AppColors.lightGold.withValues(alpha: 0.55),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.gold.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: sidePad),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LogoStyleWordmark(compact: veryNarrow),
                  if (showWelcome) ...[
                    SizedBox(height: veryNarrow ? 6 : 10),
                    Text(
                      'Welcome ${_shortName(userName!)}, happy shopping!',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.95),
                        fontSize: veryNarrow ? 12 : (narrow ? 13 : 14),
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.3,
                        height: 1.0,
                      ),
                    ),
                  ],
                  if (isAdmin) ...[
                    const SizedBox(height: 2),
                    IconButton(
                      tooltip: 'Admin mode',
                      onPressed: onAdmin,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      icon: const Icon(
                        Icons.admin_panel_settings_outlined,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              button: true,
              label: 'Home',
              child: Tooltip(
                message: 'Home',
                child: InkWell(
                  onTap: onHome,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: SizedBox(
                      width: logoWidth,
                      height: logoHeight,
                      child: Image.asset(
                        BrandLogoMark.assetPath,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        gaplessPlayback: true,
                        errorBuilder: (_, error, stack) => const Icon(
                          Icons.home_outlined,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: veryNarrow
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PopupMenuButton<String>(
                        tooltip: 'Menu',
                        color: Colors.white,
                        onSelected: (value) {
                          switch (value) {
                            case 'auth':
                              if (isSignedIn) {
                                onLogout();
                              } else {
                                onSignIn();
                              }
                            case 'contact':
                              onContact();
                            case 'about':
                              onAbout();
                          }
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'auth',
                            child: Text(
                              isSignedIn ? 'Sign out' : 'Sign in',
                            ),
                          ),
                          PopupMenuItem(
                            value: 'contact',
                            child: Text('Contact us'),
                          ),
                          PopupMenuItem(
                            value: 'about',
                            child: Text('About us'),
                          ),
                        ],
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.more_vert,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cart',
                        onPressed: onCart,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        icon: Badge(
                          isLabelVisible: cartCount > 0,
                          label: Text('$cartCount'),
                          child: const Icon(
                            Icons.shopping_cart_outlined,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _HeaderLink(
                        label: isSignedIn ? 'Sign out' : 'Sign in',
                        onTap: isSignedIn ? onLogout : onSignIn,
                      ),
                      _HeaderLink(label: 'Contact us', onTap: onContact),
                      _HeaderLink(label: 'About us', onTap: onAbout),
                      IconButton(
                        tooltip: 'Cart',
                        onPressed: onCart,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 26,
                        ),
                        icon: Badge(
                          isLabelVisible: cartCount > 0,
                          label: Text('$cartCount'),
                          child: const Icon(
                            Icons.shopping_cart_outlined,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  static String _shortName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return trimmed;
    final first = trimmed.split(RegExp(r'\s+')).first;
    return first.length > 14 ? '${first.substring(0, 14)}…' : first;
  }
}

class _HeaderLink extends StatelessWidget {
  const _HeaderLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
        minimumSize: const Size(0, 22),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
      child: Text(
        label,
        style: GoogleFonts.cinzel(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}



/// Compact rate-card style chip for app-bar actions (Sign in / Cart).
class GoldActionChip extends StatelessWidget {
  const GoldActionChip({
    super.key,
    this.onTap,
    required this.child,
    this.tooltip,
  });

  final VoidCallback? onTap;
  final Widget child;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final content = Ink(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF7A6210),
            AppColors.deepGold,
            AppColors.richGold,
          ],
        ),
        border: Border.all(
          color: AppColors.lightGold.withValues(alpha: 0.55),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.gold.withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: DefaultTextStyle(
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
        child: IconTheme(
          data: const IconThemeData(color: Colors.white, size: 20),
          child: child,
        ),
      ),
    );

    final chip = Material(
      color: Colors.transparent,
      child: onTap == null
          ? content
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: content,
            ),
    );

    if (tooltip == null) return chip;
    return Tooltip(message: tooltip!, child: chip);
  }
}

/// Text hallmark: 916 HALLMARK JEWELLERS
class Bis916TextBadge extends StatelessWidget {
  const Bis916TextBadge({
    super.key,
    this.compact = false,
    this.dark = false,
  });

  final bool compact;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final bg = dark
        ? Colors.black.withValues(alpha: 0.22)
        : AppColors.champagne;
    final border = dark ? AppColors.lightGold : AppColors.deepGold;
    final color = dark ? AppColors.lightGold : AppColors.deepGold;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border, width: 1.2),
      ),
      child: Text(
        '916 HALLMARK JEWELLERS',
        textAlign: TextAlign.center,
        style: GoogleFonts.cinzel(
          fontSize: compact ? 9 : 11,
          fontWeight: FontWeight.w700,
          letterSpacing: compact ? 1.0 : 1.6,
          color: color,
        ),
      ),
    );
  }
}

/// Brand mark used in compact slots (admin bar, legacy crest slots).
/// Uses the full Saamy Jewellers logo asset for consistent branding.
class BrandCrestMark extends StatelessWidget {
  const BrandCrestMark({super.key, this.size = 72, this.fill = false});

  final double size;
  final bool fill;

  /// Same file as [BrandLogoMark] — one logo for the whole app.
  static const assetPath = 'assets/images/sammy_jewellers_logo.png';

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      assetPath,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
      errorBuilder: (_, error, stackTrace) =>
          SjMonogram(size: (fill ? 72 : size) * 0.85, dark: true),
    );

    if (fill) {
      return SizedBox.expand(child: image);
    }

    return SizedBox(width: size, height: size, child: image);
  }
}

/// Full logo image (splash / login / loading / dialogs).
class BrandLogoMark extends StatelessWidget {
  const BrandLogoMark({super.key, this.size = 72});

  final double size;

  static const assetPath = 'assets/images/sammy_jewellers_logo.png';

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cachePx = (size * dpr).round().clamp(64, 512);
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.asset(
          assetPath,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          gaplessPlayback: true,
          cacheWidth: cachePx,
          cacheHeight: cachePx,
          errorBuilder: (_, error, stackTrace) =>
              SjMonogram(size: size * 0.85, dark: true),
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
            if (wasSynchronouslyLoaded || frame != null) return child;
            return SjMonogram(size: size * 0.85, dark: true);
          },
        ),
      ),
    );
  }
}

/// Logo-style stacked gold wordmark: SAAMY over JEWELLERS + diamond & 916.
class LogoStyleWordmark extends StatelessWidget {
  const LogoStyleWordmark({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final nameSize = compact ? 22.0 : 28.0;
    final subSize = compact ? 11.0 : 13.0;
    final markSize = compact ? 15.0 : 17.0;
    const gold = Color(0xFFFFE08A);
    const goldDeep = Color(0xFFE6C35C);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFF1C1), gold, goldDeep],
          ).createShader(bounds),
          child: Text(
            'SAAMY',
            textAlign: TextAlign.center,
            style: GoogleFonts.cinzelDecorative(
              fontSize: nameSize,
              fontWeight: FontWeight.w700,
              letterSpacing: compact ? 3.2 : 5.0,
              height: 1.0,
              color: Colors.white,
            ),
          ),
        ),
        SizedBox(height: compact ? 2 : 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _DiamondRule(compact: compact),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10),
              child: ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (bounds) => const LinearGradient(
                  colors: [gold, goldDeep],
                ).createShader(bounds),
                child: Text(
                  'JEWELLERS',
                  style: GoogleFonts.cinzel(
                    fontSize: subSize,
                    fontWeight: FontWeight.w600,
                    letterSpacing: compact ? 2.4 : 3.6,
                    height: 1.0,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            _DiamondRule(compact: compact),
          ],
        ),
        SizedBox(height: compact ? 3 : 5),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.diamond_outlined,
                size: markSize,
                color: gold.withValues(alpha: 0.95),
              ),
              SizedBox(width: compact ? 6 : 8),
              ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (bounds) => const LinearGradient(
                  colors: [gold, goldDeep],
                ).createShader(bounds),
                child: Text(
                  '916 Hall mark products',
                  style: GoogleFonts.cinzel(
                    fontSize: markSize,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                    height: 1.0,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: compact ? 2 : 4),
        Text(
          'SINCE 1956',
          textAlign: TextAlign.center,
          style: GoogleFonts.cinzel(
            fontSize: compact ? 9 : 11,
            fontWeight: FontWeight.w600,
            letterSpacing: compact ? 2.2 : 3,
            height: 1.0,
            color: gold.withValues(alpha: 0.95),
          ),
        ),
      ],
    );
  }
}

/// Visible gold BIS 916 triangle for the header.
class Bis916Mark extends StatelessWidget {
  const Bis916Mark({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        'assets/images/bis_916_gold.png',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, error, stackTrace) => CustomPaint(
          painter: _Fallback916Painter(),
        ),
      ),
    );
  }
}

class _Fallback916Painter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.5, size.height * 0.08)
      ..lineTo(size.width * 0.92, size.height * 0.88)
      ..lineTo(size.width * 0.08, size.height * 0.88)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFD4AF37)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFFE08A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DiamondRule extends StatelessWidget {
  const _DiamondRule({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final w = compact ? 22.0 : 36.0;
    return SizedBox(
      width: w,
      height: 8,
      child: CustomPaint(painter: _DiamondRulePainter()),
    );
  }
}

class _DiamondRulePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFE6C35C)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final midY = size.height / 2;
    canvas.drawLine(Offset(0, midY), Offset(size.width - 5, midY), paint);

    final path = Path()
      ..moveTo(size.width - 4, midY)
      ..lineTo(size.width - 1.5, midY - 2.2)
      ..lineTo(size.width, midY)
      ..lineTo(size.width - 1.5, midY + 2.2)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFFE08A)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Monogram: S above J.
class SjMonogram extends StatelessWidget {
  const SjMonogram({super.key, this.size = 56, this.dark = false});

  final double size;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final topColor = dark ? Colors.white : AppColors.deepGold;
    final bottomColor = dark ? AppColors.champagne : AppColors.charcoal;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [AppColors.richGold, AppColors.deepGold]
              : [AppColors.lightGold, AppColors.gold],
        ),
        border: Border.all(
          color: dark ? AppColors.lightGold : AppColors.deepGold,
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.gold.withValues(alpha: 0.4),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'S',
            style: GoogleFonts.cinzelDecorative(
              fontSize: size * 0.38,
              fontWeight: FontWeight.w700,
              color: topColor,
              height: 0.85,
            ),
          ),
          Text(
            'J',
            style: GoogleFonts.cinzelDecorative(
              fontSize: size * 0.42,
              fontWeight: FontWeight.w700,
              color: bottomColor,
              height: 0.85,
            ),
          ),
        ],
      ),
    );
  }
}

/// Floral centered wordmark: ❀ SAAMY JEWELLERS ❀
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({
    super.key,
    this.compact = false,
    required this.color,
    required this.accent,
    this.centered = false,
    this.nameSize,
    this.flowerSize,
  });

  final bool compact;
  final Color color;
  final Color accent;
  final bool centered;
  final double? nameSize;
  final double? flowerSize;

  @override
  Widget build(BuildContext context) {
    final resolvedName = nameSize ?? (compact ? 14.0 : 20.0);
    final resolvedFlower = flowerSize ?? (compact ? 11.0 : 14.0);
    final textAlign = centered ? TextAlign.center : TextAlign.start;

    return Row(
      mainAxisAlignment:
          centered ? MainAxisAlignment.center : MainAxisAlignment.start,
      mainAxisSize: centered ? MainAxisSize.max : MainAxisSize.min,
      children: [
        Text('❀', style: TextStyle(color: accent, fontSize: resolvedFlower)),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            'SAAMY JEWELLERS',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: textAlign,
            style: GoogleFonts.cinzel(
              fontSize: resolvedName,
              fontWeight: FontWeight.w700,
              letterSpacing: compact || resolvedName <= 15 ? 1.4 : 3.2,
              color: color,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text('❀', style: TextStyle(color: accent, fontSize: resolvedFlower)),
      ],
    );
  }
}

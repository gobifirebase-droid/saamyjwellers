import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/sammy_logo.dart';
import 'package:sj_app/data/models/shop_settings.dart';
import 'package:sj_app/data/repositories/shop_settings_repository.dart';
import 'package:url_launcher/url_launcher.dart';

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
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFFFCF6), AppColors.cream, AppColors.softGoldBg],
              ),
              border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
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
                    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.82),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            BrandLogoMark.assetPath,
                            height: 88,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.high,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'SINCE 1965',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.cinzel(
                              color: AppColors.deepGold,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                              letterSpacing: 3,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            width: 36,
                            height: 3,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              gradient: const LinearGradient(colors: [AppColors.deepGold, AppColors.lightGold]),
                            ),
                          ),
                          const SizedBox(height: 12),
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
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                gradient: const LinearGradient(colors: AppColors.headerGradient),
                              ),
                              child: TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 14),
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

  static const _address = '202 Alagar kovil road,\nMelur, Madurai 625106';

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ShopSettings>(
      stream: context.read<ShopSettingsRepository>().watch(),
      builder: (context, snap) {
        final settings = snap.data ?? ShopSettings.defaults();
        final phone = settings.storeContactPhone.trim();
        final email = settings.storeContactEmail.trim();

        return Column(
          children: [
            Text(
              'We’d love to hear from you. Visit our Melur store or reach us anytime.',
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                height: 1.45,
                fontSize: 13.5,
                color: AppColors.charcoal.withValues(alpha: 0.75),
              ),
            ),
            const SizedBox(height: 14),
            _InfoTile(
              icon: Icons.location_on_outlined,
              title: 'Visit us',
              detail: _address,
              onTap: () => _openUri(
                context,
                Uri.parse(
                  'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(_address.replaceAll('\n', ' '))}',
                ),
              ),
            ),
            const SizedBox(height: 10),
            _InfoTile(
              icon: Icons.phone_outlined,
              title: 'Call us',
              detail: phone,
              onTap: phone.isEmpty
                  ? null
                  : () => _openUri(context, Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'[^\d+]'), ''))),
            ),
            const SizedBox(height: 10),
            _InfoTile(
              icon: Icons.email_outlined,
              title: 'Email us',
              detail: email,
              onTap: email.isEmpty ? null : () => _openUri(context, Uri(scheme: 'mailto', path: email)),
            ),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: const [
                _TrustChip(label: '916 Hallmark'),
                _TrustChip(label: 'Melur · Madurai'),
                _TrustChip(label: 'Since 1965'),
              ],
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
    final width = MediaQuery.sizeOf(context).width;
    final portraitSize = width < 360 ? 112.0 : 132.0;

    return Column(
      children: [
        _SurfaceCard(
          child: Text(
            'Saamy Jewellers is a trusted 916 hallmark jewellery store in Melur, Madurai. '
            'We craft and curate gold and silver jewellery with honesty, quality, and care — since 1965.',
            textAlign: TextAlign.center,
            style: GoogleFonts.lato(
              height: 1.55,
              fontSize: 14.5,
              color: AppColors.charcoal.withValues(alpha: 0.88),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _SurfaceCard(
          child: Column(
            children: [
              Text(
                'Our Founder',
                textAlign: TextAlign.center,
                style: GoogleFonts.cinzel(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: AppColors.deepGold,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: portraitSize,
                height: portraitSize,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.gold.withValues(alpha: 0.85), width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.deepGold.withValues(alpha: 0.22),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset(
                    CatalogHeaderBar.founderAsset,
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, -0.45),
                    filterQuality: FilterQuality.high,
                    gaplessPlayback: true,
                    errorBuilder: (_, error, stack) => ColoredBox(
                      color: AppColors.softGoldBg,
                      child: Icon(Icons.person, size: portraitSize * 0.4, color: AppColors.deepGold),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Arunachalam G',
                textAlign: TextAlign.center,
                style: GoogleFonts.cinzel(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  color: AppColors.charcoal,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Son of Guru Saamy',
                textAlign: TextAlign.center,
                style: GoogleFonts.lato(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.deepGold.withValues(alpha: 0.95),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: 28,
                height: 2,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  color: AppColors.gold.withValues(alpha: 0.55),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Guru Saamy founded Saamy Jewellers and built its foundation of trust. '
                'Today, his son Arunachalam G continues as the current founder, guiding the store '
                'forward and growing the business with the same dedication.',
                textAlign: TextAlign.center,
                style: GoogleFonts.lato(
                  height: 1.55,
                  fontSize: 14,
                  color: AppColors.charcoal.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: const [
            _TrustChip(label: '916 Hallmark'),
            _TrustChip(label: 'Gold & Silver'),
            _TrustChip(label: 'Since 1965'),
          ],
        ),
      ],
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: AppColors.deepGold.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _TrustChip extends StatelessWidget {
  const _TrustChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: AppColors.deepGold.withValues(alpha: 0.08),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: GoogleFonts.cinzel(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.deepGold,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.title,
    required this.detail,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tile = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: AppColors.deepGold.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  AppColors.deepGold.withValues(alpha: 0.14),
                  AppColors.lightGold.withValues(alpha: 0.4),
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
          if (onTap != null)
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 8),
              child: Icon(
                Icons.chevron_right_rounded,
                color: AppColors.deepGold.withValues(alpha: 0.55),
                size: 22,
              ),
            ),
        ],
      ),
    );

    if (onTap == null) return tile;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: tile,
      ),
    );
  }
}

Future<void> _openUri(BuildContext context, Uri uri) async {
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open link')),
      );
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open link')),
      );
    }
  }
}

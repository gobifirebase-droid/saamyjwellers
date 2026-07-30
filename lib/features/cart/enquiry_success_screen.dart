import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/core/widgets/sammy_logo.dart';
import 'package:sj_app/data/models/shop_settings.dart';
import 'package:sj_app/data/repositories/enquiry_repository.dart';
import 'package:sj_app/features/catalog/catalog_screen.dart';

/// Shows while an enquiry is being saved, then a thank-you confirmation.
class EnquirySuccessScreen extends StatefulWidget {
  const EnquirySuccessScreen({
    super.key,
    required this.submitFuture,
    required this.settings,
    this.customerName = '',
    this.onSubmitted,
  });

  final Future<SubmitEnquiryResult> submitFuture;
  final ShopSettings settings;
  final String customerName;

  /// Called once when [submitFuture] completes successfully (e.g. clear cart).
  final VoidCallback? onSubmitted;

  @override
  State<EnquirySuccessScreen> createState() => _EnquirySuccessScreenState();
}

class _EnquirySuccessScreenState extends State<EnquirySuccessScreen> {
  String? _error;
  var _loading = true;
  var _done = false;

  @override
  void initState() {
    super.initState();
    _runSubmit(widget.submitFuture);
  }

  Future<void> _runSubmit(Future<SubmitEnquiryResult> future) async {
    try {
      await future;
      if (!mounted) return;
      widget.onSubmitted?.call();
      setState(() {
        _loading = false;
        _done = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _done = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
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
                        if (_loading)
                          ..._buildProgress()
                        else if (_error != null)
                          ..._buildError(_error!)
                        else if (_done)
                          ..._buildSuccess(),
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
                      onPressed: _loading
                          ? null
                          : () {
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
                        disabledBackgroundColor:
                            AppColors.deepGold.withValues(alpha: 0.35),
                        disabledForegroundColor: Colors.white54,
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

  List<Widget> _buildProgress() {
    return [
      const SizedBox(
        width: 48,
        height: 48,
        child: CircularProgressIndicator(
          strokeWidth: 3,
          color: AppColors.lightGold,
        ),
      ),
      const SizedBox(height: 18),
      Text(
        'Enquiry submission in progress',
        textAlign: TextAlign.center,
        style: GoogleFonts.cinzel(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: AppColors.lightGold,
          letterSpacing: 0.6,
          height: 1.25,
        ),
      ),
      const SizedBox(height: 10),
      Text(
        'Please wait while we save your enquiry.\nDo not close this page.',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.75),
          fontSize: 14,
          height: 1.4,
        ),
      ),
    ];
  }

  List<Widget> _buildError(String error) {
    return [
      const Icon(
        Icons.error_outline_rounded,
        color: Color(0xFFFF8A80),
        size: 56,
      ),
      const SizedBox(height: 10),
      Text(
        'Could not submit enquiry',
        textAlign: TextAlign.center,
        style: GoogleFonts.cinzel(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: AppColors.lightGold,
          letterSpacing: 0.6,
        ),
      ),
      const SizedBox(height: 12),
      _DarkCard(
        child: Text(
          error,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.88),
            fontSize: 13,
            height: 1.4,
          ),
        ),
      ),
      const SizedBox(height: 12),
      Text(
        'Your enquiry was not saved. Go back and try again.',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.65),
          fontSize: 13,
          height: 1.35,
        ),
      ),
    ];
  }

  List<Widget> _buildSuccess() {
    final name = widget.customerName.trim();
    final greeting = name.isEmpty ? 'Dear Customer,' : 'Dear $name,';
    final email = widget.settings.storeContactEmail.trim();
    final phone = widget.settings.storeContactPhone.trim();
    final phoneDigits = phone.replaceAll(RegExp(r'[^\d+]'), '');

    return [
      const Icon(
        Icons.check_circle_rounded,
        color: AppColors.lightGold,
        size: 56,
      ),
      const SizedBox(height: 10),
      Text(
        'Enquiry submitted successfully',
        textAlign: TextAlign.center,
        style: GoogleFonts.cinzel(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: AppColors.lightGold,
          letterSpacing: 0.6,
          height: 1.25,
        ),
      ),
      const SizedBox(height: 18),
      _DarkCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              greeting,
              textAlign: TextAlign.center,
              style: GoogleFonts.cinzel(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: AppColors.lightGold,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Thank you for your enquiry with Saamy Jewellers.\n'
              'We’ve received your details and our sales team will contact you shortly.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.82),
                fontSize: 14,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
      if (email.isNotEmpty || phone.isNotEmpty) ...[
        const SizedBox(height: 16),
        _DarkCard(
          child: Column(
            children: [
              Text(
                'Need help sooner?',
                textAlign: TextAlign.center,
                style: GoogleFonts.cinzel(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: AppColors.lightGold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Feel free to contact the store.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.75),
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
              if (email.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  email,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (phone.isNotEmpty) ...[
                const SizedBox(height: 12),
                InkWell(
                  onTap: phoneDigits.isEmpty
                      ? null
                      : () async {
                          await Clipboard.setData(
                            ClipboardData(text: phoneDigits),
                          );
                          if (!mounted) return;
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
                      color: AppColors.deepGold.withValues(alpha: 0.35),
                      border: Border.all(
                        color: AppColors.lightGold.withValues(alpha: 0.55),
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
                          phone,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.cinzel(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: AppColors.lightGold,
                            letterSpacing: 1.2,
                          ),
                        ),
                        if (phoneDigits.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Tap to copy',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.white.withValues(alpha: 0.55),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ];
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

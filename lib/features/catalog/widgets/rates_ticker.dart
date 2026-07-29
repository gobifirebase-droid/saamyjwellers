import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:sj_app/core/theme/app_theme.dart';
import 'package:sj_app/data/models/product_model.dart';

/// Auto-scrolling ticker showing the live silver / gold 22K / gold 24K
/// rates just below the catalog header.
class MetalRatesTicker extends StatelessWidget {
  const MetalRatesTicker({super.key, required this.ratesStream});

  final Stream<MetalRates> ratesStream;

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

    return StreamBuilder<MetalRates>(
      stream: ratesStream,
      builder: (context, snap) {
        // Prefer last good rates over a transient Firestore error.
        if (snap.hasData) {
          final rates = snap.data!;
          final g24 = rates.gold24kPerGram > 0
              ? rates.gold24kPerGram
              : rates.gold22kPerGram * 24 / 22;
          final message =
              'Silver ${currency.format(rates.silverPerGram)}/g  ·  Gold 22K ${currency.format(rates.gold22kPerGram)}/g  ·  Gold 24K ${currency.format(g24)}/g';

          return Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SizedBox(
              height: 26,
              width: double.infinity,
              child: _ScrollingTextBanner(
                text: message,
                style: GoogleFonts.lato(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.deepGold,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          );
        }

        if (snap.hasError) {
          return _statusBanner(
            'Rates unavailable',
            AppColors.deepGold.withValues(alpha: 0.75),
          );
        }

        return _statusBanner(
          'Loading live rates…',
          AppColors.deepGold.withValues(alpha: 0.7),
        );
      },
    );
  }

  Widget _statusBanner(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: SizedBox(
        height: 26,
        width: double.infinity,
        child: Center(
          child: Text(
            text,
            style: GoogleFonts.lato(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ),
    );
  }
}

class _ScrollingTextBanner extends StatefulWidget {
  const _ScrollingTextBanner({
    required this.text,
    required this.style,
  });

  final String text;
  final TextStyle style;

  @override
  State<_ScrollingTextBanner> createState() => _ScrollingTextBannerState();
}

class _ScrollingTextBannerState extends State<_ScrollingTextBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  double _textWidth = 0;
  double _viewportWidth = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didUpdateWidget(covariant _ScrollingTextBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _measureAndStart());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _measureAndStart() {
    if (!mounted || _viewportWidth <= 0) return;

    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: widget.style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    _textWidth = painter.width;

    // One full loop: text starts just off the right edge and exits left.
    final distance = _viewportWidth + _textWidth + 40;
    final seconds = (distance / 55).clamp(12.0, 40.0);
    _controller
      ..duration = Duration(milliseconds: (seconds * 1000).round())
      ..repeat();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if ((width - _viewportWidth).abs() > 0.5) {
          _viewportWidth = width;
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _measureAndStart());
        }

        return ClipRect(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final start = _viewportWidth;
              final end = -_textWidth - 24;
              final dx = start + (end - start) * _controller.value;
              return Stack(
                children: [
                  Positioned(
                    left: dx,
                    top: 0,
                    bottom: 0,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: child,
                    ),
                  ),
                ],
              );
            },
            child: Text(
              widget.text,
              maxLines: 1,
              softWrap: false,
              style: widget.style,
            ),
          ),
        );
      },
    );
  }
}

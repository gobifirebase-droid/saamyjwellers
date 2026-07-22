import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';

/// Shared gold look for all admin screens.
class AdminPageScaffold extends StatelessWidget {
  const AdminPageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.floatingActionButton,
    this.bottomNavigationBar,
  });

  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            title,
            style: GoogleFonts.cinzel(
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
        ),
        actions: actions,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF7A6210),
                AppColors.deepGold,
                AppColors.richGold,
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: bottomNavigationBar,
      body: Container(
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
        child: body,
      ),
    );
  }
}

/// Soft gold panel used for filters / cards in admin lists.
BoxDecoration adminPanelDecoration({double radius = 14}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Colors.white,
        AppColors.champagne.withValues(alpha: 0.85),
      ],
    ),
    border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
    boxShadow: [
      BoxShadow(
        color: AppColors.gold.withValues(alpha: 0.16),
        blurRadius: 10,
        offset: const Offset(0, 4),
      ),
    ],
  );
}

import 'package:flutter/material.dart';

/// Shared breakpoints and spacing so every screen adapts consistently across
/// phone, tablet and desktop widths.
class AppResponsive {
  AppResponsive._(this.width);

  factory AppResponsive.of(BuildContext context) =>
      AppResponsive._(MediaQuery.sizeOf(context).width);

  factory AppResponsive.fromWidth(double width) => AppResponsive._(width);

  final double width;

  bool get isPhone => width < 600;
  bool get isTablet => width >= 600 && width < 1024;
  bool get isDesktop => width >= 1024;
  bool get isNarrowPhone => width < 380;

  double get pagePadding => isPhone ? 12 : (isTablet ? 20 : 28);

  double get sectionGap => isPhone ? 10 : 16;

  /// Target width for a catalog / product grid column.
  double get catalogMaxExtent {
    if (width >= 1200) return 300;
    if (width >= 900) return 280;
    if (width >= 600) return 260;
    return isNarrowPhone ? 220.0 : 280.0;
  }

  int get adminGridColumns {
    if (width >= 1100) return 4;
    if (width >= 600) return 3;
    return 2;
  }

  double scale(double phone, [double? tablet, double? desktop]) {
    if (isDesktop) return desktop ?? tablet ?? phone;
    if (isTablet) return tablet ?? phone;
    return phone;
  }
}

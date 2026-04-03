import 'package:flutter/material.dart';

abstract final class AppColors {
  static const Color pageGradientStart = Color(0xFFFAFBFF);
  static const Color pageGradientEnd = Color(0xFFF3F5FB);

  static const Color pillSurface = Color(0xFFF1F4FA);
  static const Color pillContent = Color(0xFF5B6B84);

  static const Color bottomBarBackground = Color(0xFF10131A);
  static const Color bottomBarShadow = Color(0x2910131A);
  static const Color bottomBarSecondaryText = Color(0xFFE4E8F2);
}

abstract final class AppInsets {
  static const EdgeInsets listPage = EdgeInsets.fromLTRB(16, 8, 16, 24);
  static const EdgeInsets bottomBarSafeArea = EdgeInsets.fromLTRB(
    16,
    8,
    16,
    16,
  );
  static const EdgeInsets bottomBarContent = EdgeInsets.fromLTRB(
    14,
    12,
    14,
    12,
  );

  static const EdgeInsets card = EdgeInsets.all(16);
  static const EdgeInsets cardCompact = EdgeInsets.all(14);

  static const EdgeInsets messageHorizontal = EdgeInsets.symmetric(
    horizontal: 28,
  );

  static const EdgeInsets pillCompact = EdgeInsets.symmetric(
    horizontal: 8,
    vertical: 4,
  );
  static const EdgeInsets pillDefault = EdgeInsets.symmetric(
    horizontal: 9,
    vertical: 5,
  );
}

abstract final class AppRadii {
  static const double card = 24;
  static const double bottomBar = 22;
  static const double pill = 999;
}

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 6;
  static const double md = 8;
  static const double lg = 12;
  static const double xl = 14;
}

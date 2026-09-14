import 'package:flutter/material.dart';

abstract final class AppColors {
  // France blue is the product identity color. Semantic feedback colors keep
  // living in ColorScheme.error and the dedicated success colors.
  static const Color franceBlue = Color(0xFF0055A4);
  static const Color franceBlueDark = Color(0xFF9CCAFF);
  static const Color franceBlueContainer = Color(0xFFD4E8FF);
  static const Color onFranceBlueContainer = Color(0xFF001D36);
  static const Color franceBlueContainerDark = Color(0xFF003258);
  static const Color onFranceBlueContainerDark = Color(0xFFD4E8FF);
}

abstract final class AppInsets {
  static const EdgeInsets listPage = EdgeInsets.fromLTRB(20, 12, 20, 32);
  static const EdgeInsets bottomBarSafeArea = EdgeInsets.fromLTRB(
    20,
    8,
    20,
    16,
  );
  static const EdgeInsets bottomBarContent = EdgeInsets.fromLTRB(
    16,
    12,
    16,
    12,
  );

  static const EdgeInsets card = EdgeInsets.all(16);
  static const EdgeInsets cardCompact = EdgeInsets.all(16);

  static const EdgeInsets messageHorizontal = EdgeInsets.symmetric(
    horizontal: 20,
  );

  static const EdgeInsets pillCompact = EdgeInsets.symmetric(
    horizontal: 8,
    vertical: 4,
  );
  static const EdgeInsets pillDefault = EdgeInsets.symmetric(
    horizontal: 10,
    vertical: 6,
  );
}

abstract final class AppRadii {
  static const double small = 10;
  static const double medium = 16;
  static const double large = 24;

  static const double card = medium;
  static const double bottomBar = large;
  static const double pill = 999;
}

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

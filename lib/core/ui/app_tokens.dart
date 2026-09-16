import 'package:flutter/material.dart';

abstract final class AppColors {
  // Shared ecosystem palette. Keep semantic names here so feature widgets do
  // not need to know the concrete colour values used by the brand.
  static const Color primary = Color(0xFF2452B8);
  static const Color primaryDark = Color(0xFF192F8F);
  static const Color primaryLight = Color(0xFFE2EEFF);
  static const Color background = Color(0xFFDCEEFF);
  static const Color surface = Color(0xFFF9FCFF);
  static const Color surfaceSecondary = Color(0xFFE8F3FD);
  static const Color textPrimary = Color(0xFF171827);
  static const Color textSecondary = Color(0xFF778096);
  static const Color border = Color(0xFFBCD2EE);
  static const Color success = Color(0xFF0AB879);
  static const Color warning = Color(0xFFC77A00);
  static const Color error = Color(0xFFC62828);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color secondary = Color(0xFF0DB27A);
  static const Color secondaryContainer = Color(0xFFD9F7EE);
  static const Color onSecondaryContainer = Color(0xFF08734F);
  static const Color tertiary = Color(0xFF0AAE70);
  static const Color tertiaryContainer = Color(0xFFC8F4E4);
  static const Color onTertiaryContainer = Color(0xFF087A50);
  static const Color errorContainer = Color(0xFFFFDAD6);
  static const Color onErrorContainer = Color(0xFF410002);

  // Light custom-delivery palette. The page intentionally uses a saturated
  // blue treatment in light mode to match the delivery-flow visual language.
  static const Color customDeliveryLightBackground = Color(0xFF2145AE);
  static const Color customDeliveryLightSurface = Color(0xFF142D76);
  static const Color customDeliveryLightField = Color(0xFF0C225D);
  static const Color customDeliveryLightAccent = Color(0xFF82A7FF);
  static const Color customDeliveryLightTextSecondary = Color(0xFFB8C6E8);
  static const Color customDeliveryLightBorder = Color(0xFF3656A1);

  // Legacy aliases kept for existing feature code and older integrations.
  static const Color franceBlue = primary;
  static const Color franceBlueDark = Color(0xFF9CCAFF);
  static const Color franceBlueContainer = primaryLight;
  static const Color onFranceBlueContainer = Color(0xFF06275F);
  static const Color franceBlueContainerDark = Color(0xFF123E8C);
  static const Color onFranceBlueContainerDark = primaryLight;

  static const Color darkBackground = Color(0xFF0B1220);
  static const Color darkSurface = Color(0xFF121C2D);
  static const Color darkSurfaceSecondary = Color(0xFF1A2940);
  static const Color darkTextPrimary = Color(0xFFF5F8FF);
  static const Color darkTextSecondary = Color(0xFFB7C4D8);
  static const Color darkBorder = Color(0xFF2C3C55);
  static const Color darkSecondary = Color(0xFF9CCAFF);
  static const Color darkOnPrimary = Color(0xFF003258);
  static const Color darkOnSecondary = Color(0xFF003352);
  static const Color darkSecondaryContainer = Color(0xFF164A70);
  static const Color darkOnSecondaryContainer = Color(0xFFCFE5FF);
  static const Color darkTertiary = Color(0xFF56DBC2);
  static const Color darkOnTertiary = Color(0xFF00382F);
  static const Color darkTertiaryContainer = Color(0xFF005143);
  static const Color darkOnTertiaryContainer = Color(0xFF77F8DC);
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

  static const EdgeInsets screen = EdgeInsets.fromLTRB(20, 16, 20, 32);
  static const EdgeInsets control = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 14,
  );
  static const EdgeInsets controlCompact = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 8,
  );
}

abstract final class AppRadii {
  static const double small = 10;
  static const double medium = 16;
  static const double large = 24;

  static const double card = medium;
  static const double bottomBar = large;
  static const double pill = 999;
  static const double control = medium;
  static const double sheet = large;
}

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double inline = 5;
}

abstract final class AppIconSizes {
  static const double small = 14;
  static const double medium = 18;
  static const double large = 24;
  static const double role = 30;
}

abstract final class AppLayout {
  static const double formMaxWidth = 430;
  static const double contentMaxWidth = 560;
}

abstract final class AppControlHeights {
  static const double compact = 40;
  static const double standard = 52;
  static const double large = 56;
}

/// Stable dimensions used by promotional loading placeholders. Keeping these
/// in the design system prevents a campaign loading state from shifting the
/// surrounding scroll layout when its final content arrives.
abstract final class AppPromoSizes {
  static const double servicesFiltersPlaceholder = 176;
  static const double heroPlaceholder = 112;
}

abstract final class AppTypeScale {
  static const double display = 44;
  static const double displayMedium = 30;
  static const double title = 22;
  static const double heading = 26;
  static const double titleLarge = 20;
  static const double titleMedium = 17;
  static const double titleSmall = 15;
  static const double body = 16;
  static const double bodySmall = 14;
  static const double captionSmall = 13;
  static const double label = 15;
  static const double caption = 12;
}

abstract final class AppShadows {
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x140B3B91), blurRadius: 18, offset: Offset(0, 6)),
  ];

  static const List<BoxShadow> elevated = [
    BoxShadow(color: Color(0x1F0B3B91), blurRadius: 24, offset: Offset(0, 10)),
  ];
}

abstract final class AppElevations {
  static const double none = 0;
  static const double card = 1;
  static const double bottomBar = 2;
  static const double modal = 4;
  static const double toast = 8;
}

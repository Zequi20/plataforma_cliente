import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// Shared component recipes for both customer and courier experiences.
///
/// Feature screens should consume these recipes through the Material theme
/// instead of introducing one-off colours, radii or control heights.
abstract final class AppTheme {
  static ThemeData elPonceLightTheme(ThemeData baseTheme) {
    if (baseTheme.brightness == Brightness.dark) return baseTheme;

    final colorScheme = baseTheme.colorScheme.copyWith(
      primary: AppColors.customDeliveryLightAccent,
      onPrimary: Colors.white,
      primaryContainer: AppColors.customDeliveryLightAccent,
      onPrimaryContainer: Colors.white,
      secondary: AppColors.customDeliveryLightAccent,
      onSecondary: Colors.white,
      secondaryContainer: AppColors.customDeliveryLightSurface,
      onSecondaryContainer: Colors.white,
      surface: AppColors.customDeliveryLightSurface,
      onSurface: Colors.white,
      surfaceContainerHighest: AppColors.customDeliveryLightField,
      onSurfaceVariant: AppColors.customDeliveryLightTextSecondary,
      outline: AppColors.customDeliveryLightBorder,
      outlineVariant: AppColors.customDeliveryLightBorder,
      surfaceTint: Colors.transparent,
    );
    final textTheme = baseTheme.textTheme.apply(
      bodyColor: colorScheme.onSurface,
      displayColor: colorScheme.onSurface,
    );

    return baseTheme.copyWith(
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.customDeliveryLightBackground,
      textTheme: textTheme,
      appBarTheme: baseTheme.appBarTheme.copyWith(
        backgroundColor: AppColors.customDeliveryLightBackground,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: baseTheme.appBarTheme.titleTextStyle?.copyWith(
          color: Colors.white,
        ),
      ),
      cardTheme: baseTheme.cardTheme.copyWith(
        color: AppColors.customDeliveryLightSurface,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: cardShape(colorScheme),
      ),
      inputDecorationTheme: inputDecoration(
        colorScheme,
        textTheme,
      ).copyWith(fillColor: AppColors.customDeliveryLightField),
      dividerTheme: baseTheme.dividerTheme.copyWith(
        color: AppColors.customDeliveryLightBorder,
      ),
    );
  }

  static RoundedRectangleBorder cardShape(ColorScheme scheme) {
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.card),
      side: BorderSide(color: scheme.outlineVariant),
    );
  }

  static RoundedRectangleBorder controlShape(Color color, {double width = 1}) {
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
      side: BorderSide(color: color, width: width),
    );
  }

  static InputDecorationTheme inputDecoration(
    ColorScheme scheme,
    TextTheme text,
  ) {
    final enabledBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
      borderSide: BorderSide(color: scheme.outlineVariant),
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
      borderSide: BorderSide(color: scheme.primary, width: 1.4),
    );
    return InputDecorationTheme(
      filled: true,
      // Inputs share the same clean, white surface as the Home search field.
      fillColor: scheme.surface,
      contentPadding: AppInsets.control,
      labelStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      hintStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      border: enabledBorder,
      enabledBorder: enabledBorder,
      focusedBorder: focusedBorder,
      errorBorder: enabledBorder.copyWith(
        borderSide: BorderSide(color: scheme.error),
      ),
      focusedErrorBorder: focusedBorder.copyWith(
        borderSide: BorderSide(color: scheme.error, width: 1.4),
      ),
    );
  }

  static FilledButtonThemeData filledButtons(TextTheme text) {
    return FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, AppControlHeights.standard),
        padding: AppInsets.control,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
        textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }

  static OutlinedButtonThemeData outlinedButtons(TextTheme text) {
    return OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        // Outlined controls stay compact so dense forms remain scrollable.
        minimumSize: const Size(0, AppControlHeights.compact),
        padding: AppInsets.controlCompact,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
        textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }

  static ChipThemeData chips(ColorScheme scheme, TextTheme text) {
    return ChipThemeData(
      side: BorderSide(color: scheme.outlineVariant),
      shape: const StadiumBorder(),
      backgroundColor: scheme.surfaceContainerHighest,
      selectedColor: scheme.primaryContainer,
      secondarySelectedColor: scheme.primaryContainer,
      labelStyle: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
      padding: AppInsets.pillCompact,
    );
  }

  static NavigationBarThemeData navigation(ColorScheme scheme, TextTheme text) {
    return NavigationBarThemeData(
      elevation: 0,
      height: AppControlHeights.large,
      backgroundColor: scheme.surface,
      indicatorColor: scheme.primaryContainer,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>(
        (states) => text.labelMedium?.copyWith(
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

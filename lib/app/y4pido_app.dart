import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ui/app_theme.dart';
import '../core/ui/app_tokens.dart';
import '../core/widgets/app_toast.dart';
import '../features/auth/domain/entities/app_role.dart';
import '../features/auth/presentation/pages/login_page.dart';
import '../features/auth/presentation/pages/profile_form_page.dart';
import '../features/auth/presentation/viewmodels/auth_viewmodel.dart';
import '../features/catalog/presentation/pages/home_page.dart';
import '../features/catalog/presentation/realtime/catalog_realtime_service.dart';
import '../features/courier/presentation/pages/courier_home_page.dart';
import '../features/experience_feedback/presentation/widgets/experience_feedback_prompt_host.dart';
import '../features/merchant/presentation/pages/merchant_home_page.dart';
import '../features/notifications/data/notification_device_service.dart';
import '../features/notifications/data/notifications_realtime_service.dart';
import '../features/notifications/data/remote_notification_interaction_source.dart';
import '../features/notifications/data/remote_message_notification_mapper.dart';
import '../features/notifications/presentation/navigation/notification_navigation.dart';
import '../features/notifications/presentation/viewmodels/notification_center_viewmodel.dart';
import '../features/notifications/presentation/viewmodels/notification_navigation_viewmodel.dart';
import '../features/orders/presentation/realtime/orders_realtime_service.dart';
import '../features/orders/presentation/viewmodels/operational_messages_viewmodel.dart';

class Y4PidoApp extends StatelessWidget {
  const Y4PidoApp({super.key});

  static const Color _lightBackgroundColor = AppColors.background;
  static const Color _darkBackgroundColor = AppColors.darkBackground;

  static final ColorScheme _lightColorScheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        brightness: Brightness.light,
      ).copyWith(
        primary: AppColors.primary,
        onPrimary: AppColors.onPrimary,
        primaryContainer: AppColors.primaryLight,
        onPrimaryContainer: AppColors.onFranceBlueContainer,
        secondary: AppColors.secondary,
        onSecondary: AppColors.onPrimary,
        secondaryContainer: AppColors.secondaryContainer,
        onSecondaryContainer: AppColors.onSecondaryContainer,
        tertiary: AppColors.tertiary,
        onTertiary: AppColors.onPrimary,
        tertiaryContainer: AppColors.tertiaryContainer,
        onTertiaryContainer: AppColors.onTertiaryContainer,
        surface: AppColors.surface,
        onSurface: AppColors.textPrimary,
        surfaceContainerHighest: AppColors.surfaceSecondary,
        onSurfaceVariant: AppColors.textSecondary,
        outline: AppColors.border,
        outlineVariant: AppColors.border,
        error: AppColors.error,
        onError: AppColors.onPrimary,
        errorContainer: AppColors.errorContainer,
        onErrorContainer: AppColors.onErrorContainer,
        surfaceTint: AppColors.primary,
      );

  static final ColorScheme _darkColorScheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        brightness: Brightness.dark,
      ).copyWith(
        primary: AppColors.franceBlueDark,
        onPrimary: AppColors.darkOnPrimary,
        primaryContainer: AppColors.franceBlueContainerDark,
        onPrimaryContainer: AppColors.onFranceBlueContainerDark,
        secondary: AppColors.darkSecondary,
        onSecondary: AppColors.darkOnSecondary,
        secondaryContainer: AppColors.darkSecondaryContainer,
        onSecondaryContainer: AppColors.darkOnSecondaryContainer,
        tertiary: AppColors.darkTertiary,
        onTertiary: AppColors.darkOnTertiary,
        tertiaryContainer: AppColors.darkTertiaryContainer,
        onTertiaryContainer: AppColors.darkOnTertiaryContainer,
        surface: AppColors.darkSurface,
        onSurface: AppColors.darkTextPrimary,
        surfaceContainerHighest: AppColors.darkSurfaceSecondary,
        onSurfaceVariant: AppColors.darkTextSecondary,
        outline: AppColors.darkBorder,
        outlineVariant: AppColors.darkBorder,
        surfaceTint: AppColors.franceBlueDark,
      );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Múltiples el Ponce',
      theme: _buildTheme(_lightColorScheme),
      darkTheme: _buildTheme(_darkColorScheme),
      themeMode: ThemeMode.system,
      home: const AuthGate(),
    );
  }

  ThemeData _buildTheme(ColorScheme colorScheme) {
    final textTheme = _buildTextTheme(colorScheme);
    final backgroundColor = colorScheme.brightness == Brightness.dark
        ? _darkBackgroundColor
        : _lightBackgroundColor;
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: backgroundColor,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: backgroundColor,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.headlineSmall,
      ),
      cardTheme: CardThemeData(
        color: colorScheme.surface,
        elevation: 0,
        shadowColor: Colors.transparent,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: AppTheme.cardShape(colorScheme),
      ),
      inputDecorationTheme: AppTheme.inputDecoration(colorScheme, textTheme),
      filledButtonTheme: AppTheme.filledButtons(textTheme),
      outlinedButtonTheme: AppTheme.outlinedButtons(textTheme),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colorScheme.primary,
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w500,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.small),
          ),
        ),
      ),
      chipTheme: AppTheme.chips(colorScheme, textTheme),
      dropdownMenuTheme: DropdownMenuThemeData(
        inputDecorationTheme: AppTheme.inputDecoration(colorScheme, textTheme),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(colorScheme.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(AppTheme.cardShape(colorScheme)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: AppTheme.navigation(colorScheme, textTheme),
      badgeTheme: BadgeThemeData(
        backgroundColor: colorScheme.error,
        textColor: colorScheme.onError,
        smallSize: 8,
        largeSize: 18,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        textStyle: textTheme.labelMedium?.copyWith(
          color: colorScheme.onError,
          fontWeight: FontWeight.w700,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorScheme.surface,
        elevation: AppElevations.bottomBar,
        modalElevation: AppElevations.modal,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadii.large),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: AppTheme.cardShape(colorScheme),
      ),
      snackBarTheme: AppToastTheme.build(
        colorScheme: colorScheme,
        textTheme: textTheme,
      ),
    );
  }

  TextTheme _buildTextTheme(ColorScheme colorScheme) {
    final base = colorScheme.brightness == Brightness.dark
        ? Typography.material2021(platform: TargetPlatform.android).white
        : Typography.material2021(platform: TargetPlatform.android).black;

    return base.copyWith(
      displayLarge: base.displayLarge?.copyWith(
        fontSize: AppTypeScale.display,
        height: 1.08,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.7,
        color: colorScheme.onSurface,
      ),
      headlineLarge: base.headlineLarge?.copyWith(
        fontSize: AppTypeScale.displayMedium,
        height: 1.12,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.5,
        color: colorScheme.onSurface,
      ),
      headlineMedium: base.headlineMedium?.copyWith(
        fontSize: AppTypeScale.heading,
        height: 1.15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.35,
        color: colorScheme.onSurface,
      ),
      headlineSmall: base.headlineSmall?.copyWith(
        fontSize: AppTypeScale.title,
        height: 1.18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.25,
        color: colorScheme.onSurface,
      ),
      titleLarge: base.titleLarge?.copyWith(
        fontSize: AppTypeScale.titleLarge,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: colorScheme.onSurface,
      ),
      titleMedium: base.titleMedium?.copyWith(
        fontSize: AppTypeScale.titleMedium,
        height: 1.22,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: colorScheme.onSurface,
      ),
      titleSmall: base.titleSmall?.copyWith(
        fontSize: AppTypeScale.titleSmall,
        height: 1.25,
        fontWeight: FontWeight.w600,
        color: colorScheme.onSurface,
      ),
      bodyLarge: base.bodyLarge?.copyWith(
        fontSize: AppTypeScale.body,
        height: 1.35,
        fontWeight: FontWeight.w400,
        color: colorScheme.onSurface,
      ),
      bodyMedium: base.bodyMedium?.copyWith(
        fontSize: AppTypeScale.bodySmall,
        height: 1.35,
        fontWeight: FontWeight.w400,
        color: colorScheme.onSurface,
      ),
      bodySmall: base.bodySmall?.copyWith(
        fontSize: AppTypeScale.captionSmall,
        height: 1.35,
        fontWeight: FontWeight.w400,
        color: colorScheme.onSurfaceVariant,
      ),
      labelLarge: base.labelLarge?.copyWith(
        fontSize: AppTypeScale.label,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
      labelMedium: base.labelMedium?.copyWith(
        fontSize: AppTypeScale.caption,
        height: 1.2,
        fontWeight: FontWeight.w400,
        color: colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<String?>(
      authViewModelProvider.select((state) => state.user?.email),
      (previous, next) {
        if (previous == next) return;
        ref.read(notificationCenterProvider.notifier).clear();
        if (previous != null) {
          ref.read(notificationNavigationProvider.notifier).clear();
        }
      },
    );

    ref.listen<bool>(
      authViewModelProvider.select((state) => state.isAuthenticated),
      (previous, next) {
        if (next) {
          _openPendingNotification(context, ref);
        }
      },
    );

    ref.listen(notificationNavigationProvider, (previous, next) {
      if (next != null) {
        _openPendingNotification(context, ref);
      }
    });

    ref.listen(notificationInteractionProvider, (previous, next) {
      next.whenData((message) {
        final notification = appNotificationFromRemoteMessage(message);
        if (notification == null) return;
        ref.read(notificationNavigationProvider.notifier).request(notification);
      });
    });

    ref.listen(foregroundNotificationProvider, (previous, next) {
      next.whenData((message) {
        if (!ref.read(authViewModelProvider).isAuthenticated) return;

        final notification = appNotificationFromRemoteMessage(message);
        if (notification == null) return;
        ref.read(notificationCenterProvider.notifier).add(notification);
        final orderId = notification.orderId?.trim();
        if (isOperationalMessageNotification(notification) &&
            orderId != null &&
            orderId.isNotEmpty) {
          ref.invalidate(operationalMessagesViewModelProvider(orderId));
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          final canOpenOrder = notificationOrderId(notification) != null;
          AppToast.show(
            context,
            title: notification.title,
            message: notification.body,
            duration: const Duration(seconds: 5),
            actionLabel: canOpenOrder ? 'Ver pedido' : null,
            onAction: canOpenOrder
                ? () {
                    ref.read(notificationCenterProvider.notifier).markAsRead(
                      <String>[notification.id],
                    );
                    openNotificationOrder(context, notification);
                  }
                : null,
          );
        });
      });
    });

    ref.watch(ordersRealtimeBootstrapProvider);
    ref.watch(notificationsRealtimeBootstrapProvider);
    ref.watch(catalogRealtimeBootstrapProvider);

    final authState = ref.watch(authViewModelProvider);
    final user = authState.user;

    if (authState.isInitializing) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(
            key: ValueKey('auth_session_loading'),
          ),
        ),
      );
    }

    if (!authState.isAuthenticated || user == null) {
      return const LoginPage();
    }

    switch (user.role) {
      case AppRole.customer:
        if (authState.needsProfileCompletion) {
          return const ProfileFormPage.onboarding();
        }
        return ExperienceFeedbackPromptHost(
          user: user,
          child: const HomePage(),
        );
      case AppRole.merchant:
        return const MerchantHomePage();
      case AppRole.courier:
        return ExperienceFeedbackPromptHost(
          user: user,
          child: const CourierHomePage(),
        );
    }
  }
}

void _openPendingNotification(BuildContext context, WidgetRef ref) {
  if (!ref.read(authViewModelProvider).isAuthenticated) return;

  final notification = ref.read(notificationNavigationProvider.notifier).take();
  if (notification == null) return;

  ref
      .read(notificationCenterProvider.notifier)
      .add(notification.copyWith(isRead: true));
  if (notificationOrderId(notification) == null) return;

  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    openNotificationOrder(context, notification);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ui/app_tokens.dart';
import '../core/widgets/app_toast.dart';
import '../features/auth/domain/entities/app_role.dart';
import '../features/auth/presentation/pages/login_page.dart';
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

  static const Color _lightBackgroundColor = Color(0xFFFCFCFC);
  static const Color _darkBackgroundColor = Color(0xFF0F0F10);

  static final ColorScheme _lightColorScheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.franceBlue,
        brightness: Brightness.light,
      ).copyWith(
        primary: AppColors.franceBlue,
        onPrimary: const Color(0xFFFFFFFF),
        primaryContainer: AppColors.franceBlueContainer,
        onPrimaryContainer: AppColors.onFranceBlueContainer,
        secondary: const Color(0xFF316A97),
        onSecondary: const Color(0xFFFFFFFF),
        secondaryContainer: const Color(0xFFCFE5FF),
        onSecondaryContainer: const Color(0xFF001D32),
        tertiary: const Color(0xFF006B5B),
        onTertiary: const Color(0xFFFFFFFF),
        tertiaryContainer: const Color(0xFF77F8DC),
        onTertiaryContainer: const Color(0xFF00201A),
        surface: const Color(0xFFFFFFFF),
        onSurface: const Color(0xFF151515),
        surfaceContainerHighest: const Color(0xFFF4F4F5),
        onSurfaceVariant: const Color(0xFF5F5F63),
        outline: const Color(0xFFD7D7DB),
        outlineVariant: const Color(0xFFECECEF),
        error: const Color(0xFFBA1A1A),
        onError: const Color(0xFFFFFFFF),
        errorContainer: const Color(0xFFFFDAD6),
        onErrorContainer: const Color(0xFF410002),
        surfaceTint: AppColors.franceBlue,
      );

  static final ColorScheme _darkColorScheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.franceBlue,
        brightness: Brightness.dark,
      ).copyWith(
        primary: AppColors.franceBlueDark,
        onPrimary: const Color(0xFF003258),
        primaryContainer: AppColors.franceBlueContainerDark,
        onPrimaryContainer: AppColors.onFranceBlueContainerDark,
        secondary: const Color(0xFF9CCAFF),
        onSecondary: const Color(0xFF003352),
        secondaryContainer: const Color(0xFF164A70),
        onSecondaryContainer: const Color(0xFFCFE5FF),
        tertiary: const Color(0xFF56DBC2),
        onTertiary: const Color(0xFF00382F),
        tertiaryContainer: const Color(0xFF005143),
        onTertiaryContainer: const Color(0xFF77F8DC),
        surface: const Color(0xFF151517),
        onSurface: const Color(0xFFF2F2F3),
        surfaceContainerHighest: const Color(0xFF242428),
        onSurfaceVariant: const Color(0xFFC6C6CC),
        outline: const Color(0xFF44444A),
        outlineVariant: const Color(0xFF2D2D31),
        surfaceTint: AppColors.franceBlueDark,
      );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Pedidos',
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
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.medium),
      borderSide: BorderSide(color: colorScheme.outlineVariant),
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.medium),
      borderSide: BorderSide(color: colorScheme.primary, width: 1.2),
    );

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
        margin: EdgeInsets.zero,
        surfaceTintColor: colorScheme.surfaceTint,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.medium),
          side: BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceContainerHighest,
        labelStyle: textTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: focusedBorder,
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: colorScheme.error),
        ),
        focusedErrorBorder: focusedBorder.copyWith(
          borderSide: BorderSide(color: colorScheme.error, width: 1.4),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.medium),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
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
      chipTheme: ChipThemeData(
        side: BorderSide(color: colorScheme.outlineVariant),
        shape: const StadiumBorder(),
        backgroundColor: colorScheme.surfaceContainerHighest,
        selectedColor: colorScheme.primaryContainer,
        secondarySelectedColor: colorScheme.primaryContainer,
        labelStyle: textTheme.labelMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        backgroundColor: colorScheme.surface,
        indicatorColor: colorScheme.primaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>(
          (states) => textTheme.labelMedium?.copyWith(
            color: states.contains(WidgetState.selected)
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorScheme.surface,
        elevation: 3,
        modalElevation: 4,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadii.large),
          ),
        ),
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
        fontSize: 44,
        height: 1.08,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.7,
        color: colorScheme.onSurface,
      ),
      headlineLarge: base.headlineLarge?.copyWith(
        fontSize: 30,
        height: 1.12,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.5,
        color: colorScheme.onSurface,
      ),
      headlineMedium: base.headlineMedium?.copyWith(
        fontSize: 26,
        height: 1.15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.35,
        color: colorScheme.onSurface,
      ),
      headlineSmall: base.headlineSmall?.copyWith(
        fontSize: 22,
        height: 1.18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.25,
        color: colorScheme.onSurface,
      ),
      titleLarge: base.titleLarge?.copyWith(
        fontSize: 20,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: colorScheme.onSurface,
      ),
      titleMedium: base.titleMedium?.copyWith(
        fontSize: 17,
        height: 1.22,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: colorScheme.onSurface,
      ),
      titleSmall: base.titleSmall?.copyWith(
        fontSize: 15,
        height: 1.25,
        fontWeight: FontWeight.w600,
        color: colorScheme.onSurface,
      ),
      bodyLarge: base.bodyLarge?.copyWith(
        fontSize: 16,
        height: 1.35,
        fontWeight: FontWeight.w400,
        color: colorScheme.onSurface,
      ),
      bodyMedium: base.bodyMedium?.copyWith(
        fontSize: 14,
        height: 1.35,
        fontWeight: FontWeight.w400,
        color: colorScheme.onSurface,
      ),
      bodySmall: base.bodySmall?.copyWith(
        fontSize: 13,
        height: 1.35,
        fontWeight: FontWeight.w400,
        color: colorScheme.onSurfaceVariant,
      ),
      labelLarge: base.labelLarge?.copyWith(
        fontSize: 15,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
      labelMedium: base.labelMedium?.copyWith(
        fontSize: 12,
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

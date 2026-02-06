import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ui/platform.dart';
import '../features/auth/presentation/pages/login_page.dart';
import '../features/auth/presentation/viewmodels/auth_viewmodel.dart';
import '../features/catalog/presentation/pages/home_page.dart';

class Y4PidoApp extends StatelessWidget {
  const Y4PidoApp({super.key});

  @override
  Widget build(BuildContext context) {
    const home = AuthGate();

    if (isApplePlatform) {
      return CupertinoApp(
        debugShowCheckedModeBanner: false,
        title: 'Y4Pido',
        theme: const CupertinoThemeData(
          primaryColor: CupertinoColors.systemOrange,
          scaffoldBackgroundColor: CupertinoColors.systemGroupedBackground,
        ),
        home: home,
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Y4Pido',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.orange),
        useMaterial3: true,
      ),
      home: home,
    );
  }
}

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAuthenticated = ref.watch(
      authViewModelProvider.select((state) => state.isAuthenticated),
    );

    if (!isAuthenticated) {
      return const LoginPage();
    }

    return const HomePage();
  }
}

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'auth/login_screen.dart';
import 'auth/session_controller.dart';
import 'catalog/repository/catalog_repository.dart';
import 'catalog/repository/fake_catalog_repository.dart';
import 'catalog/screens/home_screen.dart';
import 'ui/platform.dart';

class Y4PidoApp extends StatefulWidget {
  const Y4PidoApp({super.key});

  @override
  State<Y4PidoApp> createState() => _Y4PidoAppState();
}

class _Y4PidoAppState extends State<Y4PidoApp> {
  final SessionController _sessionController = SessionController();
  final CatalogRepository _catalogRepository = const FakeCatalogRepository();

  @override
  void dispose() {
    _sessionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final home = AuthGate(
      sessionController: _sessionController,
      catalogRepository: _catalogRepository,
    );

    if (isApplePlatform) {
      return CupertinoApp(
        title: 'Y4Pido',
        theme: const CupertinoThemeData(
          primaryColor: CupertinoColors.systemOrange,
          scaffoldBackgroundColor: CupertinoColors.systemGroupedBackground,
        ),
        home: home,
      );
    }

    return MaterialApp(
      title: 'Y4Pido',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.orange),
        useMaterial3: true,
      ),
      home: home,
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.sessionController,
    required this.catalogRepository,
  });

  final SessionController sessionController;
  final CatalogRepository catalogRepository;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: sessionController,
      builder: (context, _) {
        if (!sessionController.isAuthenticated) {
          return LoginScreen(sessionController: sessionController);
        }
        return HomeScreen(
          sessionController: sessionController,
          catalogRepository: catalogRepository,
        );
      },
    );
  }
}

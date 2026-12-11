import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'providers/auth_provider.dart';
import 'screens/login_screen.dart';
import 'services/api_service.dart';
import 'services/auth_service.dart';
import 'models/user.dart';
import 'screens/admin/admin_screen.dart';
import 'screens/bar/bar_screen.dart';
import 'screens/kitchen/kitchen_screen.dart';
import 'screens/waiter/waiter_screen.dart';
import 'providers/table_provider.dart';
import 'repositories/table_repository.dart';
import 'theme/app_theme.dart';
import 'providers/bill_provider.dart';
import 'providers/menu_provider.dart';
import 'repositories/bill_repository.dart';
import 'repositories/menu_repository.dart';
import 'providers/production_provider.dart';
import 'repositories/production_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiService();
  final authProvider = AuthProvider(AuthService(api));
  api.onUnauthorized = authProvider.logout;
  unawaited(authProvider.restoreSession());
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: authProvider),
        ChangeNotifierProvider(
          create: (_) => TableProvider(TableRepository(api)),
        ),
        ChangeNotifierProvider(
          create: (_) => BillProvider(BillRepository(api)),
        ),
        ChangeNotifierProvider(
          create: (_) => MenuProvider(MenuRepository(api)),
        ),
        ChangeNotifierProvider(
          create: (_) => ProductionProvider(ProductionRepository(api)),
        ),
      ],
      child: const OperaApp(),
    ),
  );
}

class OperaApp extends StatelessWidget {
  const OperaApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Opera',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark,
    home: const AuthGate(),
  );
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String? _orientationRole;
  bool _orientationSet = false;

  @override
  Widget build(BuildContext context) => Consumer<AuthProvider>(
    builder: (context, auth, _) {
      final role = auth.status == AuthStatus.authenticated
          ? auth.user?.role
          : null;
      _setOrientationFor(role);
      switch (auth.status) {
        case AuthStatus.loading:
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        case AuthStatus.authenticated:
          return _screenFor(auth.user!);
        case AuthStatus.unauthenticated:
        case AuthStatus.error:
          return const LoginScreen();
      }
    },
  );

  void _setOrientationFor(String? role) {
    if (_orientationSet && role == _orientationRole) return;
    _orientationSet = true;
    _orientationRole = role;
    final orientations = role == 'kitchen' || role == 'bar'
        ? const [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]
        : DeviceOrientation.values;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(SystemChrome.setPreferredOrientations(orientations));
      }
    });
  }

  Widget _screenFor(User user) {
    switch (user.role) {
      case 'admin':
        return AdminScreen(user: user);
      case 'waiter':
        return WaiterScreen(user: user);
      case 'kitchen':
        return KitchenScreen(user: user);
      case 'bar':
        return BarScreen(user: user);
      default:
        return const LoginScreen();
    }
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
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

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiService();
  final authProvider = AuthProvider(AuthService(api));
  api.onUnauthorized = authProvider.logout;
  unawaited(authProvider.restoreSession());
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: authProvider),
      ChangeNotifierProvider(create: (_) => TableProvider(TableRepository(api))),
      ChangeNotifierProvider(create: (_) => BillProvider(BillRepository(api))),
      ChangeNotifierProvider(create: (_) => MenuProvider(MenuRepository(api))),
    ],
    child: const OperaApp(),
  ));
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

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) => Consumer<AuthProvider>(
        builder: (context, auth, _) {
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

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'ui/choose_password_screen.dart';
import 'ui/home_screen.dart';
import 'ui/lock_gate.dart';
import 'ui/sign_in_screen.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  runApp(AppScope(state: state, child: const LhmisApp()));
  state.load();
}

class LhmisApp extends StatelessWidget {
  const LhmisApp({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return MaterialApp(
      title: 'LHMIS',
      theme: buildTheme(),
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: app.messenger,
      builder: (context, child) => LockGate(child: child!),
      home: !app.loaded
          ? const _Loading()
          : app.user == null
          ? const SignInScreen()
          : app.user!.mustChangePassword
          ? const ChoosePasswordScreen() // a temporary password: choose your own first
          : const HomeScreen(),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: Brand.primary,
    body: Center(child: CircularProgressIndicator(color: Colors.white)),
  );
}

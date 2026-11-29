import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'providers/auth_provider.dart';
import 'screens/login_screen.dart';
import 'screens/shell.dart';

final navKey = GlobalKey<NavigatorState>();

Future<void> bootstrap({
  required String appTitle,
  required String loginSubtitle,
  required Set<String> roles,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final auth = AuthProvider(roles);
  // Show UI immediately (loading spinner); auth.init() notifies when done.
  runApp(
    ChangeNotifierProvider.value(
      value: auth,
      child: MaterialApp(
        navigatorKey: navKey,
        title: appTitle,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: _Root(title: appTitle, subtitle: loginSubtitle),
      ),
    ),
  );
  unawaited(auth.init());
}

class _Root extends StatelessWidget {
  const _Root({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(builder: (_, auth, __) {
      switch (auth.status) {
        case AuthStatus.loading:
          return const Scaffold(
            backgroundColor: AppColors.background,
            body: Center(child: CircularProgressIndicator()),
          );
        case AuthStatus.signedOut:
          WidgetsBinding.instance.addPostFrameCallback(
                  (_) => navKey.currentState?.popUntil((r) => r.isFirst));
          return LoginScreen(title: title, subtitle: subtitle);
        case AuthStatus.signedIn:
          return const HomeShell();
      }
    });
  }
}
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'screens/auth_screen.dart';
import 'screens/customer_shell.dart';
import 'theme/customer_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const CafeMayraCustomerApp());
}

class CafeMayraCustomerApp extends StatelessWidget {
  const CafeMayraCustomerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cafe Mayra — Customer',
      debugShowCheckedModeBanner: false,
      theme: buildCustomerTheme(),
      scrollBehavior: const SmoothScrollBehavior(),
      home: const _CustomerAuthGate(),
    );
  }
}

class _CustomerAuthGate extends StatefulWidget {
  const _CustomerAuthGate();

  @override
  State<_CustomerAuthGate> createState() => _CustomerAuthGateState();
}

class _CustomerAuthGateState extends State<_CustomerAuthGate> {
  final _authService = AuthService();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authService.authStateChanges(),
      builder: (context, authSnap) {
        if (authSnap.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final fbUser = authSnap.data;
        if (fbUser == null) {
          return CustomerAuthScreen(authService: _authService);
        }

        return StreamBuilder<AppUser?>(
          stream: _authService.watchUserProfile(fbUser.uid),
          builder: (context, profileSnap) {
            if (profileSnap.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            final profile = profileSnap.data ??
                AppUser(
                  uid: fbUser.uid,
                  nama: fbUser.displayName ??
                      (fbUser.isAnonymous ? 'Tamu Cafe Mayra' : 'Pelanggan'),
                  email: fbUser.email ?? '',
                  role: UserRole.customer,
                  isGuest: fbUser.isAnonymous,
                  createdAt: DateTime.now(),
                );
            return CustomerShell(
              user: profile,
              authService: _authService,
            );
          },
        );
      },
    );
  }
}

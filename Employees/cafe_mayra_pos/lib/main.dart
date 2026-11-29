import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'screens/customer_display_window_page.dart';
import 'screens/pos_shell.dart';
import 'screens/staff_auth_screen.dart';
import 'theme/pos_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const CafeMayraPosApp());
}

class CafeMayraPosApp extends StatelessWidget {
  const CafeMayraPosApp({super.key});

  @override
  Widget build(BuildContext context) {
    final isCustomerDisplay =
        Uri.base.queryParameters['view'] == 'customer-display';
    return MaterialApp(
      title: isCustomerDisplay
          ? 'Cafe Mayra — Layar Customer'
          : 'Cafe Mayra — POS & Management',
      debugShowCheckedModeBanner: false,
      theme: buildPosTheme(),
      scrollBehavior: const SmoothScrollBehavior(),
      home: isCustomerDisplay
          ? const CustomerDisplayWindowPage()
          : const _StaffAuthGate(),
    );
  }
}

class _StaffAuthGate extends StatefulWidget {
  const _StaffAuthGate();

  @override
  State<_StaffAuthGate> createState() => _StaffAuthGateState();
}

class _StaffAuthGateState extends State<_StaffAuthGate> {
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
          return StaffAuthScreen(authService: _authService);
        }

        return StreamBuilder<AppUser?>(
          stream: _authService.watchUserProfile(fbUser.uid),
          builder: (context, profileSnap) {
            if (profileSnap.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            final profile = profileSnap.data;
            if (profile == null || !profile.role.isStaff || !profile.isActive) {
              return StaffAuthScreen(
                authService: _authService,
                externalError: profile == null
                    ? 'Profil staf tidak ditemukan di Firestore (users/${fbUser.uid}).'
                    : !profile.isActive
                        ? 'Akun staf dinonaktifkan. Hubungi Admin.'
                        : 'Akun Customer tidak diizinkan mengakses portal POS/Staf.',
              );
            }

            return PosShell(
              currentUser: profile,
              authService: _authService,
            );
          },
        );
      },
    );
  }
}

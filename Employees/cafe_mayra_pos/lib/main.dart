import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'screens/customer_display_window_page.dart';
import 'screens/pos_shell.dart';
import 'screens/staff_auth_screen.dart';
import 'theme/pos_theme.dart';

const String _kRecaptchaEnterpriseSiteKey =
    '6LfCDVUuAAAAAGMmlyDMH2Shdfdk-4X_L9zVQKpR';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  try {
    await FirebaseAppCheck.instance.activate(
      providerWeb: ReCaptchaEnterpriseProvider(_kRecaptchaEnterpriseSiteKey),
      providerAndroid: kDebugMode
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
      providerApple: kDebugMode
          ? const AppleDebugProvider()
          : const AppleDeviceCheckProvider(),
    );
  } catch (e) {
    debugPrint('Firebase App Check activation skipped: $e');
  }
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
  late final Stream<User?> _authStream = _authService.authStateChanges();
  String? _profileUid;
  Stream<AppUser?>? _profileStream;

  Stream<AppUser?> _profileStreamFor(String uid) {
    if (_profileUid != uid || _profileStream == null) {
      _profileUid = uid;
      _profileStream = _authService.watchUserProfile(uid);
    }
    return _profileStream!;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authStream,
      builder: (context, authSnap) {
        if (authSnap.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final fbUser = authSnap.data;
        if (fbUser == null) {
          _profileUid = null;
          _profileStream = null;
          return StaffAuthScreen(authService: _authService);
        }

        return StreamBuilder<AppUser?>(
          stream: _profileStreamFor(fbUser.uid),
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

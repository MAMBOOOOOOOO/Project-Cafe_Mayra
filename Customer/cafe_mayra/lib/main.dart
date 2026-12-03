import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'screens/customer_shell.dart';
import 'state/cart_controller.dart';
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
      home: const _CustomerHomeRoot(),
    );
  }
}

class _CustomerHomeRoot extends StatefulWidget {
  const _CustomerHomeRoot();

  @override
  State<_CustomerHomeRoot> createState() => _CustomerHomeRootState();
}

class _CustomerHomeRootState extends State<_CustomerHomeRoot> {
  final _authService = AuthService();
  final _cart = CartController();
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
  void dispose() {
    _cart.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authStream,
      builder: (context, authSnap) {
        final fbUser = authSnap.data;
        if (fbUser == null) {
          _profileUid = null;
          _profileStream = null;
          return CustomerShell(
            user: null,
            authService: _authService,
            cart: _cart,
          );
        }

        return StreamBuilder<AppUser?>(
          stream: _profileStreamFor(fbUser.uid),
          builder: (context, profileSnap) {
            final fbEmail = fbUser.email ?? '';
            final isPhoneAlias = AuthService.isSyntheticPhoneAuthEmail(fbEmail);
            final fallbackPhone = AuthService.phoneFromAuthAlias(fbEmail) ?? '';
            final profile = profileSnap.data ??
                AppUser(
                  uid: fbUser.uid,
                  nama: fbUser.displayName ??
                      (fbUser.isAnonymous ? 'Tamu Cafe Mayra' : 'Pelanggan'),
                  email: isPhoneAlias ? '' : fbEmail,
                  whatsapp: fallbackPhone,
                  role: UserRole.customer,
                  isGuest: fbUser.isAnonymous,
                  createdAt: DateTime.now(),
                );
            return CustomerShell(
              user: profile,
              authService: _authService,
              cart: _cart,
            );
          },
        );
      },
    );
  }
}

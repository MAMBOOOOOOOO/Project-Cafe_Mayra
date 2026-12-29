import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'screens/auth_screen.dart';
import 'screens/customer_shell.dart';
import 'screens/email_verification_gate_page.dart';
import 'screens/onboarding_page.dart';
import 'services/onboarding_preferences.dart';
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
      home: const CustomerHomeRoot(),
    );
  }
}

class CustomerHomeRoot extends StatefulWidget {
  const CustomerHomeRoot({
    super.key,
    this.authService,
    this.onboardingPreferences,
    this.isWebOverride,
    this.menuRepo,
    this.inventoryRepo,
    this.orderRepo,
    this.settingsRepo,
  });

  final AuthService? authService;
  final OnboardingPreferences? onboardingPreferences;
  final bool? isWebOverride;
  final MenuRepository? menuRepo;
  final InventoryRepository? inventoryRepo;
  final OrderRepository? orderRepo;
  final SettingsRepository? settingsRepo;

  @override
  State<CustomerHomeRoot> createState() => _CustomerHomeRootState();
}

class _CustomerHomeRootState extends State<CustomerHomeRoot> {
  late final AuthService _authService = widget.authService ?? AuthService();
  final _cart = CartController();
  late final Stream<User?> _authStream = _authService.authStateChanges();
  String? _profileUid;
  Stream<AppUser?>? _profileStream;
  String? _verifiedUidOverride;
  OnboardingPreferences? _onboardingPrefs;
  bool _prefsReady = false;
  bool _sessionOnboardingDismissed = false;

  bool get _effectiveIsWeb => widget.isWebOverride ?? kIsWeb;

  @override
  void initState() {
    super.initState();
    final injected = widget.onboardingPreferences;
    if (injected != null) {
      _onboardingPrefs = injected;
      _prefsReady = true;
    } else {
      OnboardingPreferences.load().then((loaded) {
        if (!mounted) return;
        setState(() {
          _onboardingPrefs = loaded;
          _prefsReady = true;
        });
      });
    }
  }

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

  Future<void> _completeOnboarding({bool openLoginAfter = false}) async {
    await _onboardingPrefs?.markOnboardingCompleted(isWeb: _effectiveIsWeb);
    if (!mounted) return;
    setState(() => _sessionOnboardingDismissed = true);
    if (openLoginAfter) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).push<AppUser?>(
          MaterialPageRoute(
            builder: (_) => CustomerAuthScreen(
              authService: _authService,
              popOnSuccess: true,
            ),
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_prefsReady) {
      return const Scaffold(backgroundColor: CustomerColors.cream);
    }

    return StreamBuilder<User?>(
      stream: _authStream,
      builder: (context, authSnap) {
        // Wait for the initial auth state emission on Web so a returning
        // logged-in browser session never flashes Onboarding for 1 frame.
        if (authSnap.connectionState == ConnectionState.waiting &&
            _effectiveIsWeb &&
            !(_onboardingPrefs?.webHasEverLoggedIn ?? false)) {
          return const Scaffold(backgroundColor: CustomerColors.cream);
        }

        final fbUser = authSnap.data;
        if (fbUser != null) {
          _onboardingPrefs?.recordUserLoggedIn();
        }

        final showOnboarding = _onboardingPrefs?.shouldShowOnboarding(
              isWeb: _effectiveIsWeb,
              isCurrentlyLoggedIn: fbUser != null,
              sessionDismissed: _sessionOnboardingDismissed,
            ) ??
            false;

        if (showOnboarding) {
          return CustomerOnboardingPage(
            onCompleted: _completeOnboarding,
            onOpenLogin: () => _completeOnboarding(openLoginAfter: true),
          );
        }

        if (fbUser == null) {
          _profileUid = null;
          _profileStream = null;
          _verifiedUidOverride = null;
          return CustomerShell(
            user: null,
            authService: _authService,
            cart: _cart,
            menuRepo: widget.menuRepo,
            inventoryRepo: widget.inventoryRepo,
            orderRepo: widget.orderRepo,
            settingsRepo: widget.settingsRepo,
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
                  emailVerified: fbUser.emailVerified,
                  isGuest: fbUser.isAnonymous,
                  createdAt: DateTime.now(),
                );
            final authVerified =
                fbUser.emailVerified || _verifiedUidOverride == fbUser.uid;
            if (AuthService.requiresEmailVerificationFor(
              user: profile,
              authEmailVerified: authVerified,
            )) {
              return EmailVerificationGatePage(
                email: profile.email.isNotEmpty ? profile.email : fbEmail,
                nickname: profile.nama,
                authService: _authService,
                onVerified: () {
                  if (mounted) {
                    setState(() => _verifiedUidOverride = fbUser.uid);
                  }
                },
              );
            }
            return CustomerShell(
              user: authVerified && !profile.emailVerified
                  ? profile.copyWith(emailVerified: true)
                  : profile,
              authService: _authService,
              cart: _cart,
              menuRepo: widget.menuRepo,
              inventoryRepo: widget.inventoryRepo,
              orderRepo: widget.orderRepo,
              settingsRepo: widget.settingsRepo,
            );
          },
        );
      },
    );
  }
}

import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../theme/customer_theme.dart';
import 'email_verification_gate_page.dart';

class CustomerAuthScreen extends StatefulWidget {
  const CustomerAuthScreen({
    super.key,
    required this.authService,
    this.popOnSuccess = false,
  });

  final AuthService authService;
  final bool popOnSuccess;

  @override
  State<CustomerAuthScreen> createState() => _CustomerAuthScreenState();
}

class _CustomerAuthScreenState extends State<CustomerAuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _loginCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _isRegister = false;
  bool _loading = false;
  bool _obscurePassword = true;
  String? _error;
  AppUser? _pendingVerificationUser;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _loginCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitAuth() async {
    if (_loading) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    await _performAuth(
      identifier: _isRegister ? _emailCtrl.text : _loginCtrl.text,
      password: _passwordCtrl.text,
      isRegister: _isRegister,
      nama: _nameCtrl.text,
    );
  }

  Future<void> _quickLoginCustomer() async {
    if (_loading) return;
    const demoEmail = 'customer@cafemayra.com';
    const demoPass = 'mayra123';
    setState(() => _isRegister = false);
    _loginCtrl.text = demoEmail;
    _passwordCtrl.text = demoPass;
    await _performAuth(
      identifier: demoEmail,
      password: demoPass,
      isRegister: false,
      nama: '',
    );
  }

  Future<void> _performAuth({
    required String identifier,
    required String password,
    required bool isRegister,
    required String nama,
  }) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final AppUser signedUser;
      if (isRegister) {
        final cleanEmail = AuthService.normalizeEmail(identifier);
        signedUser = await widget.authService.registerCustomer(
          nama: nama,
          email: cleanEmail,
          password: password,
          sendVerificationEmail: true,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Akun berhasil dibuat! Link verifikasi telah dikirim ke $cleanEmail.',
              ),
            ),
          );
        }
      } else {
        signedUser = await widget.authService.signInWithEmail(
          email: identifier,
          password: password,
        );
      }
      bool authVerified = false;
      try {
        authVerified = widget.authService.isCurrentEmailVerified;
      } catch (_) {}
      final needsVerification = AuthService.requiresEmailVerificationFor(
        user: signedUser,
        authEmailVerified: authVerified,
      );
      if (needsVerification) {
        if (mounted) {
          setState(() => _pendingVerificationUser = signedUser);
        }
        return;
      }
      if (mounted && widget.popOnSuccess) {
        Navigator.of(context).pop(signedUser);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = _mapAuthError(e));
    } catch (e) {
      if (mounted) setState(() => _error = 'Gagal memproses akun: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _mapAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email atau kata sandi salah.';
      case 'email-already-in-use':
        return 'Email ini sudah terdaftar. Silakan masuk.';
      case 'weak-password':
        return 'Kata sandi minimal 6 karakter.';
      case 'invalid-email':
        return 'Format email tidak valid.';
      case 'too-many-requests':
        return 'Terlalu banyak percobaan. Silakan tunggu sebentar.';
      case 'operation-not-allowed':
        return 'Login email belum diaktifkan di Firebase Console.';
      default:
        return e.message ?? 'Terjadi kesalahan autentikasi (${e.code}).';
    }
  }

  void _switchMode(bool register) {
    if (_isRegister == register) return;
    setState(() {
      _isRegister = register;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pendingUser = _pendingVerificationUser;
    if (pendingUser != null) {
      return EmailVerificationGatePage(
        email: pendingUser.email,
        nickname: pendingUser.nama,
        authService: widget.authService,
        onVerified: () {
          if (!mounted) return;
          if (widget.popOnSuccess) {
            Navigator.of(context).pop(pendingUser.copyWith(emailVerified: true));
          } else {
            setState(() => _pendingVerificationUser = null);
          }
        },
        onSignedOut: () {
          if (!mounted) return;
          setState(() => _pendingVerificationUser = null);
        },
      );
    }

    final authFormContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildModeSwitchBar(),
        const SizedBox(height: 14),
        Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: CustomerColors.border),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_isRegister) ...[
                    TextFormField(
                      key: const ValueKey('register_name'),
                      controller: _nameCtrl,
                      autocorrect: false,
                      enableSuggestions: false,
                      keyboardType: TextInputType.name,
                      textCapitalization: TextCapitalization.words,
                      inputFormatters: InputValidators.personName(maxLength: 50),
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.username],
                      decoration: const InputDecoration(
                        labelText: 'Username',
                        hintText: 'Nama pengguna (mis. Budi)',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (v) => InputValidators.validatePersonName(
                        v ?? '',
                        label: 'Username',
                        minLength: 2,
                        maxLength: 50,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: const ValueKey('register_email'),
                      controller: _emailCtrl,
                      autocorrect: false,
                      enableSuggestions: false,
                      keyboardType: TextInputType.emailAddress,
                      inputFormatters: InputValidators.loginEmail(maxLength: 50),
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Email',
                        hintText: 'contoh@email.com',
                        prefixIcon: const Icon(Icons.email_outlined),
                        suffixIcon: _emailCtrl.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'Hapus email',
                                onPressed: () {
                                  _emailCtrl.clear();
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close_rounded, size: 18),
                              )
                            : null,
                      ),
                      validator: (v) => InputValidators.validateLoginEmail(
                        v ?? '',
                        required: true,
                        maxLength: 50,
                        label: 'Email',
                      ),
                    ),
                    const SizedBox(height: 12),
                  ] else ...[
                    TextFormField(
                      key: const ValueKey('login_identifier'),
                      controller: _loginCtrl,
                      autocorrect: false,
                      enableSuggestions: false,
                      keyboardType: TextInputType.emailAddress,
                      inputFormatters: InputValidators.loginEmail(maxLength: 50),
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Email',
                        hintText: 'contoh@email.com',
                        prefixIcon: const Icon(Icons.email_outlined),
                        suffixIcon: _loginCtrl.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'Hapus email',
                                onPressed: () {
                                  _loginCtrl.clear();
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close_rounded, size: 18),
                              )
                            : null,
                      ),
                      validator: (v) => InputValidators.validateLoginEmail(
                        v ?? '',
                        required: true,
                        maxLength: 50,
                        label: 'Email',
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _passwordCtrl,
                    obscureText: _obscurePassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    inputFormatters:
                        InputValidators.loginPassword(maxLength: 255),
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    onFieldSubmitted: (_) => _submitAuth(),
                    decoration: InputDecoration(
                      labelText: 'Kata Sandi',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                    validator: (v) => InputValidators.validateLoginPassword(
                      v ?? '',
                      minLength: 6,
                      maxLength: 255,
                      label: 'Kata Sandi',
                    ),
                  ),
                  if (_isRegister) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Link verifikasi email akan dikirim otomatis ke kotak masuk Anda setelah mendaftar.',
                      style: TextStyle(
                        fontSize: 12,
                        color: CustomerColors.mutedText,
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: CustomerColors.danger.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: CustomerColors.danger,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _loading ? null : _submitAuth,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: _loading
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            _isRegister
                                ? Icons.person_add_alt_1_rounded
                                : Icons.login_rounded,
                            size: 20,
                          ),
                    label: Text(
                      _isRegister ? 'Daftar Akun Customer' : 'Masuk Sekarang',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Row(
          children: [
            Expanded(child: Divider()),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'atau lanjut cepat',
                style: TextStyle(
                  fontSize: 12,
                  color: CustomerColors.mutedText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: _loading ? null : _quickLoginCustomer,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            backgroundColor: CustomerColors.surface,
            side: const BorderSide(color: CustomerColors.espresso),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          icon: const Icon(
            Icons.person_outline_rounded,
            color: CustomerColors.espresso,
          ),
          label: const Text(
            'Masuk Otomatis Akun Customer',
            style: TextStyle(
              color: CustomerColors.espresso,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );

    return Scaffold(
      appBar: widget.popOnSuccess
          ? AppBar(
              title: Text(_isRegister ? 'Daftar Akun' : 'Masuk Akun'),
            )
          : null,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 860;
            if (isDesktop) {
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 940),
                    child: Container(
                      key: const ValueKey('auth_desktop_split_card'),
                      decoration: BoxDecoration(
                        color: CustomerColors.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: CustomerColors.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 5,
                              child: Container(
                                color: CustomerColors.cream,
                                padding: const EdgeInsets.all(32),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Row(
                                      children: [
                                        CafeMayraLogo.customer(size: 38),
                                        SizedBox(width: 10),
                                        Text(
                                          'Cafe Mayra',
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w700,
                                            color: CustomerColors.espresso,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const Spacer(),
                                    Center(
                                      child: Container(
                                        width: 170,
                                        height: 170,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: CustomerColors.surface,
                                          border: Border.all(
                                            color: CustomerColors.border,
                                          ),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: Image.asset(
                                          'assets/mascot/mayra_fox_mascot.jpg',
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) =>
                                              const Center(
                                            child: CafeMayraFoxMascot(
                                              size: 112,
                                              showMedallion: false,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 20),
                                    Text(
                                      _isRegister
                                          ? 'Mulai racik kopi favoritmu'
                                          : 'Pesan cepat tanpa antre',
                                      style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w700,
                                        color: CustomerColors.espresso,
                                        height: 1.25,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    const Text(
                                      'Pilih cabang terdekat, bayar via QRIS atau kasir, dan pantau progres racikan Barista langsung dari browser.',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        height: 1.5,
                                        color: CustomerColors.mutedText,
                                      ),
                                    ),
                                    const Spacer(),
                                  ],
                                ),
                              ),
                            ),
                            const VerticalDivider(width: 1),
                            Expanded(
                              flex: 6,
                              child: Padding(
                                padding: const EdgeInsets.all(32),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      _isRegister
                                          ? 'Buat Akun Customer'
                                          : 'Masuk ke Akun Anda',
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                        color: CustomerColors.espresso,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    authFormContent,
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }

            return Center(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeaderBanner(),
                      const SizedBox(height: 16),
                      authFormContent,
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeaderBanner() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CustomerColors.espresso,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const CafeMayraLogo.customer(size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isRegister ? 'Buat Akun Cafe Mayra' : 'Selamat Datang',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _isRegister
                      ? 'Daftar cepat untuk nikmati promo & pantau pesanan'
                      : 'Masuk untuk checkout & lacak status Barista',
                  style: const TextStyle(
                    color: Color(0xFFE5D4C8),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeSwitchBar() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: CustomerColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CustomerColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _AuthModePill(
              icon: Icons.login_rounded,
              label: 'Masuk',
              selected: !_isRegister,
              onTap: () => _switchMode(false),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _AuthModePill(
              icon: Icons.person_add_alt_1_rounded,
              label: 'Daftar',
              selected: _isRegister,
              onTap: () => _switchMode(true),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthModePill extends StatelessWidget {
  const _AuthModePill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? CustomerColors.espresso : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? Colors.white : CustomerColors.mutedText,
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? Colors.white : CustomerColors.mutedText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

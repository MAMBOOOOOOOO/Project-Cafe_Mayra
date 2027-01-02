import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';

class StaffAuthScreen extends StatefulWidget {
  const StaffAuthScreen({
    super.key,
    required this.authService,
    this.externalError,
  });

  final AuthService authService;
  final String? externalError;

  @override
  State<StaffAuthScreen> createState() => _StaffAuthScreenState();
}

class _QuickLoginAccount {
  const _QuickLoginAccount({
    required this.label,
    required this.subtitle,
    required this.email,
    required this.password,
    required this.icon,
    required this.accentColor,
  });

  final String label;
  final String subtitle;
  final String email;
  final String password;
  final IconData icon;
  final Color accentColor;
}

class _StaffAuthScreenState extends State<StaffAuthScreen> {
  static const List<_QuickLoginAccount> _demoAccounts = [
    _QuickLoginAccount(
      label: 'Barista',
      subtitle: 'Kasir & Antrean',
      email: 'barista@cafemayra.com',
      password: 'mayra123',
      icon: Icons.coffee_outlined,
      accentColor: PosColors.caramel,
    ),
    _QuickLoginAccount(
      label: 'Manager',
      subtitle: 'Laporan & Stok',
      email: 'manager@cafemayra.com',
      password: 'mayra123',
      icon: Icons.analytics_outlined,
      accentColor: PosColors.sage,
    ),
    _QuickLoginAccount(
      label: 'Admin',
      subtitle: 'Akses Penuh',
      email: 'admin@cafemayra.com',
      password: 'mayra123',
      icon: Icons.admin_panel_settings_outlined,
      accentColor: PosColors.espresso,
    ),
  ];

  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    await _performLogin(_emailCtrl.text.trim(), _passwordCtrl.text.trim());
  }

  Future<void> _quickLogin(_QuickLoginAccount account) async {
    if (_loading) return;
    _emailCtrl.text = account.email;
    _passwordCtrl.text = account.password;
    await _performLogin(account.email.trim(), account.password.trim());
  }

  Future<void> _performLogin(String email, String password) async {
    final cleanEmail = email.trim();
    final cleanPassword = password.trim();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await widget.authService.signInWithEmail(
        email: cleanEmail,
        password: cleanPassword,
      );
      if (!profile.role.isStaff) {
        await widget.authService.signOut();
        if (!mounted) return;
        setState(() {
          _error =
              'Akun Anda terdaftar sebagai Customer dan tidak memiliki akses ke sistem POS & Manajemen Staf.';
        });
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = _mapError(e));
    } catch (e) {
      if (mounted) setState(() => _error = 'Gagal masuk: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _mapError(FirebaseAuthException e) {
    switch (e.code) {
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email atau kata sandi salah.';
      case 'user-disabled':
        return e.message ?? 'Akun dinonaktifkan.';
      default:
        return e.message ?? 'Gagal login (${e.code}).';
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayError = _error ?? widget.externalError;
    return Scaffold(
      backgroundColor: PosColors.sidebar,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const CafeMayraLogo.employees(size: 50),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Cafe Mayra POS',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.espresso,
                                  ),
                                ),
                                Text(
                                  'Portal Kasir, Barista, Manager & Admin',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: PosColors.mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        key: const ValueKey('staff_login_email_field'),
                        controller: _emailCtrl,
                        autocorrect: false,
                        enableSuggestions: false,
                        keyboardType: TextInputType.emailAddress,
                        inputFormatters:
                            InputValidators.loginEmail(maxLength: 50),
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Email Staf',
                          prefixIcon: const Icon(Icons.email_outlined),
                          suffixIcon: _emailCtrl.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Hapus email',
                                  onPressed: () {
                                    _emailCtrl.clear();
                                    setState(() {});
                                  },
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                )
                              : null,
                        ),
                        validator: (v) => InputValidators.validateLoginEmail(
                          v ?? '',
                          required: true,
                          maxLength: 50,
                          label: 'Email Staf',
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const ValueKey('staff_login_password_field'),
                        controller: _passwordCtrl,
                        obscureText: _obscure,
                        autocorrect: false,
                        enableSuggestions: false,
                        inputFormatters:
                            InputValidators.loginPassword(maxLength: 255),
                        onFieldSubmitted: (_) => _login(),
                        decoration: InputDecoration(
                          labelText: 'Kata Sandi',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                            icon: Icon(_obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined),
                          ),
                        ),
                        validator: (v) => InputValidators.validateLoginPassword(
                          v ?? '',
                          minLength: 6,
                          maxLength: 255,
                          label: 'Kata Sandi',
                        ),
                      ),
                      if (displayError != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: PosColors.danger.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            displayError,
                            style: const TextStyle(
                              color: PosColors.danger,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _loading ? null : _login,
                        child: _loading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Masuk ke Sistem POS'),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          const Expanded(child: Divider()),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              'Login Otomatis (1 Klik)',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: PosColors.mutedText,
                              ),
                            ),
                          ),
                          const Expanded(child: Divider()),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          for (int i = 0; i < _demoAccounts.length; i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _loading
                                    ? null
                                    : () => _quickLogin(_demoAccounts[i]),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 12,
                                  ),
                                  backgroundColor: _demoAccounts[i]
                                      .accentColor
                                      .withValues(alpha: 0.06),
                                  side: BorderSide(
                                    color: _demoAccounts[i]
                                        .accentColor
                                        .withValues(alpha: 0.35),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _demoAccounts[i].icon,
                                      size: 20,
                                      color: _demoAccounts[i].accentColor,
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      _demoAccounts[i].label,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: _demoAccounts[i].accentColor,
                                      ),
                                    ),
                                    Text(
                                      _demoAccounts[i].subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: PosColors.mutedText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: PosColors.softCream,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'Akses dibatasi sesuai peran (RBAC): Barista (Kasir & Barista), Manager, dan Admin. Akun staf baru dibuat melalui menu Kelola Staf oleh Admin.',
                          style: TextStyle(
                            fontSize: 12,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

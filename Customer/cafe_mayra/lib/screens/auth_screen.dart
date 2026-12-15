import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../theme/customer_theme.dart';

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
  final _phoneCtrl = TextEditingController();
  final _loginCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _isRegister = false;
  bool _loading = false;
  bool _obscurePassword = true;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _loginCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitAuth() async {
    if (_loading) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    await _performAuth(
      identifier: _isRegister ? _phoneCtrl.text : _loginCtrl.text,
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
        signedUser = await widget.authService.registerCustomer(
          nama: nama,
          whatsapp: identifier,
          password: password,
        );
      } else {
        signedUser = await widget.authService.signInWithEmail(
          email: identifier,
          password: password,
        );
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
        return 'No. telpon / email atau kata sandi salah.';
      case 'email-already-in-use':
        return _isRegister
            ? 'No. telpon ini sudah terdaftar. Silakan masuk.'
            : 'Akun ini sudah terdaftar. Silakan login.';
      case 'weak-password':
        return 'Kata sandi minimal 6 karakter.';
      case 'invalid-email':
      case 'invalid-phone-number':
        return _isRegister
            ? 'Format no. telpon tidak valid.'
            : 'Format no. telpon atau email tidak valid.';
      case 'operation-not-allowed':
        return 'Login metode ini belum diaktifkan di Firebase Console.';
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
    return Scaffold(
      appBar: widget.popOnSuccess
          ? AppBar(
              title: Text(_isRegister ? 'Daftar Akun' : 'Masuk Akun'),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeaderBanner(),
                  const SizedBox(height: 16),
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
                                keyboardType: TextInputType.name,
                                textCapitalization: TextCapitalization.words,
                                inputFormatters: InputValidators.maxLength(80),
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.name],
                                decoration: const InputDecoration(
                                  labelText: 'Nama Lengkap',
                                  prefixIcon: Icon(Icons.person_outline),
                                ),
                                validator: (v) => InputValidators.validateText(
                                  v ?? '',
                                  label: 'Nama Lengkap',
                                  minLength: 2,
                                  maxLength: 80,
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                key: const ValueKey('register_phone'),
                                controller: _phoneCtrl,
                                keyboardType: TextInputType.phone,
                                inputFormatters: InputValidators.phone(),
                                textInputAction: TextInputAction.next,
                                autofillHints: const [
                                  AutofillHints.telephoneNumber,
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'No. Telpon',
                                  hintText: 'Contoh: 081234567890',
                                  prefixIcon: Icon(Icons.phone_outlined),
                                ),
                                validator: (v) => InputValidators.validatePhone(
                                  v ?? '',
                                  required: true,
                                  label: 'No. Telpon',
                                ),
                              ),
                              const SizedBox(height: 12),
                            ] else ...[
                              TextFormField(
                                key: const ValueKey('login_identifier'),
                                controller: _loginCtrl,
                                keyboardType: TextInputType.emailAddress,
                                inputFormatters: InputValidators.maxLength(120),
                                textInputAction: TextInputAction.next,
                                autofillHints: const [
                                  AutofillHints.telephoneNumber,
                                  AutofillHints.email,
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'No. Telpon / Email',
                                  hintText: '08xxxxxxxxxx atau email@contoh.com',
                                  prefixIcon: Icon(Icons.account_circle_outlined),
                                ),
                                validator: (v) {
                                  final raw = (v ?? '').trim();
                                  if (raw.isEmpty) {
                                    return 'Masukkan no. telpon atau email';
                                  }
                                  if (raw.contains('@')) {
                                    return InputValidators.validateEmail(
                                      raw,
                                      required: true,
                                      label: 'Email',
                                    );
                                  }
                                  return InputValidators.validatePhone(
                                    raw,
                                    required: true,
                                    label: 'No. Telpon',
                                  );
                                },
                              ),
                              const SizedBox(height: 12),
                            ],
                            TextFormField(
                              controller: _passwordCtrl,
                              obscureText: _obscurePassword,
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
                              validator: (v) => (v == null || v.length < 6)
                                  ? 'Minimal 6 karakter'
                                  : null,
                            ),
                            if (_isRegister) ...[
                              const SizedBox(height: 10),
                              const Text(
                                'Email bisa ditambahkan nanti di halaman Profil setelah masuk.',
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
                                  color: CustomerColors.danger
                                      .withValues(alpha: 0.1),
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
                                _isRegister
                                    ? 'Daftar Akun Customer'
                                    : 'Masuk Sekarang',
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
              ),
            ),
          ),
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
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: CustomerColors.caramel,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.local_cafe_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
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
                    fontWeight: FontWeight.w800,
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
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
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

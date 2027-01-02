import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../theme/customer_theme.dart';

/// Menampilkan dialog konfirmasi penghapusan akun & email permanen dari
/// Firebase Authentication serta dokumen profil Firestore `users/{uid}`.
/// Mengembalikan `true` jika penghapusan berhasil.
Future<bool> showDeleteAccountDialog(
  BuildContext context, {
  required String email,
  required AuthService authService,
  bool isGuest = false,
}) async {
  final deleted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DeleteAccountDialog(
      email: email,
      authService: authService,
      isGuest: isGuest,
    ),
  );
  return deleted == true;
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({
    required this.email,
    required this.authService,
    required this.isGuest,
  });

  final String email;
  final AuthService authService;
  final bool isGuest;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _deleting = false;
  String? _error;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete() async {
    if (_deleting) return;
    final password = _passwordCtrl.text;
    if (!widget.isGuest && password.isEmpty) {
      setState(() => _error = 'Masukkan kata sandi saat ini untuk konfirmasi.');
      return;
    }
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await widget.authService.deleteOwnCustomerAccount(
        currentPassword: password,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      final msg = switch (e.code) {
        'wrong-password' || 'invalid-credential' =>
          'Kata sandi salah. Silakan coba lagi.',
        'requires-recent-login' =>
          'Sesi login perlu diperbarui. Silakan keluar lalu masuk kembali sebelum menghapus akun.',
        'too-many-requests' =>
          'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.',
        _ => e.message ?? 'Gagal menghapus akun (${e.code}).',
      };
      setState(() {
        _error = msg;
        _deleting = false;
      });
    } on StateError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _deleting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal menghapus akun: $e';
        _deleting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cleanEmail = widget.email.trim();
    return AlertDialog(
      title: const Row(
        children: [
          Icon(
            Icons.delete_forever_rounded,
            color: CustomerColors.danger,
            size: 24,
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Hapus Akun & Email',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              cleanEmail.isNotEmpty
                  ? 'Akun dan email "$cleanEmail" akan dihapus permanen dari Firebase Authentication. Setelah dihapus, email ini dapat dipakai untuk mendaftar lagi.'
                  : 'Akun ini akan dihapus permanen dari Firebase Authentication.',
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: CustomerColors.mutedText,
              ),
            ),
            if (!widget.isGuest) ...[
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('delete_account_password_field'),
                controller: _passwordCtrl,
                autofocus: true,
                obscureText: _obscurePassword,
                autocorrect: false,
                enableSuggestions: false,
                inputFormatters: InputValidators.maxLength(255),
                enabled: !_deleting,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onSubmitted: (_) => _confirmDelete(),
                decoration: InputDecoration(
                  labelText: 'Kata Sandi Saat Ini',
                  hintText: 'Konfirmasi kata sandi Anda',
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
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: CustomerColors.danger.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: CustomerColors.danger,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _deleting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          key: const ValueKey('delete_account_confirm_btn'),
          onPressed: _deleting ? null : _confirmDelete,
          style: FilledButton.styleFrom(
            backgroundColor: CustomerColors.danger,
            foregroundColor: Colors.white,
          ),
          icon: _deleting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.delete_forever_rounded, size: 18),
          label: const Text('Hapus Permanen'),
        ),
      ],
    );
  }
}

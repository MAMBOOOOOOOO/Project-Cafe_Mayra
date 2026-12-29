import 'dart:async';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../theme/customer_theme.dart';
import '../widgets/delete_account_dialog.dart';

/// Halaman gerbang wajib verifikasi email sebelum pengguna dapat masuk
/// ke Beranda aplikasi Customer.
class EmailVerificationGatePage extends StatefulWidget {
  const EmailVerificationGatePage({
    super.key,
    required this.email,
    required this.authService,
    required this.onVerified,
    this.onSignedOut,
    this.nickname = '',
  });

  final String email;
  final String nickname;
  final AuthService authService;
  final VoidCallback onVerified;
  final VoidCallback? onSignedOut;

  @override
  State<EmailVerificationGatePage> createState() =>
      _EmailVerificationGatePageState();
}

class _EmailVerificationGatePageState extends State<EmailVerificationGatePage> {
  bool _checking = false;
  bool _sending = false;
  bool _signingOut = false;
  int _resendCooldownSeconds = 0;
  Timer? _resendTimer;

  @override
  void dispose() {
    _resendTimer?.cancel();
    super.dispose();
  }

  void _startCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendCooldownSeconds = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldownSeconds <= 1) {
        timer.cancel();
        setState(() => _resendCooldownSeconds = 0);
      } else {
        setState(() => _resendCooldownSeconds--);
      }
    });
  }

  Future<void> _handleCheckVerified() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final verified = await widget.authService.reloadAndSyncEmailVerification();
      if (!mounted) return;
      if (verified) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CustomerColors.sage,
            content: Text('Email terverifikasi! Selamat datang di Cafe Mayra.'),
          ),
        );
        widget.onVerified();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Email belum terverifikasi. Silakan klik tautan di kotak masuk atau folder Spam terlebih dahulu.',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memeriksa status verifikasi: $e')),
      );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _handleResendEmail() async {
    if (_sending || _resendCooldownSeconds > 0) return;
    setState(() => _sending = true);
    try {
      await widget.authService.sendEmailVerification();
      if (!mounted) return;
      _startCooldown();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Link verifikasi telah dikirim ulang ke ${widget.email}.',
          ),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      final msg = e.code == 'too-many-requests'
          ? 'Terlalu banyak permintaan kirim email. Silakan tunggu beberapa saat.'
          : (e.message ?? 'Gagal mengirim email verifikasi (${e.code}).');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim ulang verifikasi: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _handleSignOut() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    try {
      await widget.authService.signOut();
      if (!mounted) return;
      widget.onSignedOut?.call();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal keluar akun: $e')),
      );
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final greeting = widget.nickname.trim().isNotEmpty
        ? 'Hai, ${widget.nickname.trim()}!'
        : 'Satu Langkah Lagi!';

    return Scaffold(
      backgroundColor: CustomerColors.cream,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: CustomerColors.border),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: CafeMayraLogo.customer(size: 46)),
                      const SizedBox(height: 16),
                      Center(
                        child: Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: CustomerColors.activePill,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color:
                                  CustomerColors.caramel.withValues(alpha: 0.35),
                            ),
                          ),
                          child: const Icon(
                            Icons.mark_email_unread_rounded,
                            size: 32,
                            color: CustomerColors.caramel,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        greeting,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: CustomerColors.caramel,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Verifikasi Email Anda',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          color: CustomerColors.espresso,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Verifikasi email diperlukan sebelum Anda dapat masuk ke Beranda. Tautan verifikasi telah dikirim ke:',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          color: CustomerColors.mutedText,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: CustomerColors.softLatte,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: CustomerColors.border),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.email_outlined,
                              size: 16,
                              color: CustomerColors.espresso,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                widget.email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: CustomerColors.espresso,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: CustomerColors.cream,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: CustomerColors.border),
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _StepLine(
                              number: '1',
                              text:
                                  'Buka kotak masuk email Anda (cek juga folder Spam / Promosi).',
                            ),
                            SizedBox(height: 6),
                            _StepLine(
                              number: '2',
                              text:
                                  'Klik tautan verifikasi yang dikirim oleh Firebase / Cafe Mayra.',
                            ),
                            SizedBox(height: 6),
                            _StepLine(
                              number: '3',
                              text:
                                  'Kembali ke halaman ini lalu tekan "Saya Sudah Verifikasi".',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        key: const ValueKey('verify_gate_check_btn'),
                        onPressed: _checking ? null : _handleCheckVerified,
                        style: FilledButton.styleFrom(
                          backgroundColor: CustomerColors.espresso,
                          minimumSize: const Size(0, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: _checking
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.verified_rounded, size: 19),
                        label: const Text('Saya Sudah Verifikasi'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        key: const ValueKey('verify_gate_resend_btn'),
                        onPressed: _sending || _resendCooldownSeconds > 0
                            ? null
                            : _handleResendEmail,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: _sending
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send_rounded, size: 17),
                        label: Text(
                          _resendCooldownSeconds > 0
                              ? 'Kirim Ulang (${_resendCooldownSeconds}d)'
                              : 'Kirim Ulang Email Verifikasi',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        key: const ValueKey('verify_gate_logout_btn'),
                        onPressed: _signingOut ? null : _handleSignOut,
                        style: TextButton.styleFrom(
                          foregroundColor: CustomerColors.mutedText,
                        ),
                        icon: const Icon(Icons.logout_rounded, size: 17),
                        label: const Text('Keluar / Ganti Akun'),
                      ),
                      if (!AuthService.isDemoCustomerEmail(widget.email))
                        TextButton.icon(
                          key: const ValueKey('verify_gate_delete_btn'),
                          onPressed: _signingOut
                              ? null
                              : () async {
                                  final deleted = await showDeleteAccountDialog(
                                    context,
                                    email: widget.email,
                                    authService: widget.authService,
                                  );
                                  if (!context.mounted || !deleted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Akun & email berhasil dihapus permanen dari Firebase.',
                                      ),
                                    ),
                                  );
                                  widget.onSignedOut?.call();
                                },
                          style: TextButton.styleFrom(
                            foregroundColor: CustomerColors.danger,
                          ),
                          icon: const Icon(
                            Icons.delete_forever_outlined,
                            size: 18,
                          ),
                          label: const Text(
                            'Hapus Akun & Email Ini',
                            style: TextStyle(fontWeight: FontWeight.w600),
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

class _StepLine extends StatelessWidget {
  const _StepLine({
    required this.number,
    required this.text,
  });

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 18,
          height: 18,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: CustomerColors.espresso,
            shape: BoxShape.circle,
          ),
          child: Text(
            number,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              height: 1.35,
              color: CustomerColors.espresso,
            ),
          ),
        ),
      ],
    );
  }
}

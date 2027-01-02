import 'dart:async';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/customer_theme.dart';
import '../widgets/delete_account_dialog.dart';
import 'auth_screen.dart';

class ProfileTab extends StatefulWidget {
  const ProfileTab({
    super.key,
    required this.user,
    required this.settings,
    required this.authService,
    this.activeOrderCount = 0,
    this.totalOrderCount = 0,
    this.onOpenOrders,
    this.onOpenLogin,
  });

  final AppUser? user;
  final CafeSettings settings;
  final AuthService authService;
  final int activeOrderCount;
  final int totalOrderCount;
  final VoidCallback? onOpenOrders;
  final VoidCallback? onOpenLogin;

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  String? _optimisticName;
  DateTime? _optimisticNicknameUpdatedAt;
  String? _optimisticEmail;
  bool? _optimisticEmailVerified;
  DateTime? _optimisticBirthDate;
  bool _sendingVerification = false;
  bool _checkingVerification = false;
  int _resendCooldownSeconds = 0;
  Timer? _resendTimer;

  @override
  void dispose() {
    _resendTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ProfileTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.user?.uid != oldWidget.user?.uid ||
        widget.user?.nama != oldWidget.user?.nama) {
      _optimisticName = null;
    }
    if (widget.user?.uid != oldWidget.user?.uid ||
        widget.user?.nicknameUpdatedAt != oldWidget.user?.nicknameUpdatedAt) {
      _optimisticNicknameUpdatedAt = null;
    }
    if (widget.user?.uid != oldWidget.user?.uid ||
        widget.user?.email != oldWidget.user?.email) {
      _optimisticEmail = null;
    }
    if (widget.user?.uid != oldWidget.user?.uid ||
        widget.user?.emailVerified != oldWidget.user?.emailVerified) {
      _optimisticEmailVerified = null;
    }
    if (widget.user?.uid != oldWidget.user?.uid ||
        widget.user?.birthDate != oldWidget.user?.birthDate) {
      _optimisticBirthDate = null;
    }
  }

  void _startResendCooldown() {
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

  Future<void> _sendVerificationEmail(
    BuildContext context,
    String email,
  ) async {
    if (_sendingVerification || _resendCooldownSeconds > 0) return;
    setState(() => _sendingVerification = true);
    try {
      await widget.authService.sendEmailVerification();
      if (!mounted) return;
      _startResendCooldown();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Link verifikasi telah dikirim ke $email. Cek kotak masuk atau folder Spam.',
          ),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!context.mounted) return;
      final msg = e.code == 'too-many-requests'
          ? 'Terlalu banyak permintaan kirim email. Tunggu sebentar lalu coba lagi.'
          : (e.message ?? 'Gagal mengirim email verifikasi (${e.code}).');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim email verifikasi: $e')),
      );
    } finally {
      if (mounted) setState(() => _sendingVerification = false);
    }
  }

  Future<void> _checkEmailVerificationStatus(BuildContext context) async {
    if (_checkingVerification) return;
    setState(() => _checkingVerification = true);
    try {
      final verified = await widget.authService.reloadAndSyncEmailVerification();
      if (!mounted) return;
      setState(() => _optimisticEmailVerified = verified);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: verified ? CustomerColors.sage : null,
          content: Text(
            verified
                ? 'Email Anda sudah terverifikasi!'
                : 'Email belum terverifikasi. Pastikan Anda sudah klik tautan di kotak masuk.',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memeriksa status verifikasi: $e')),
      );
    } finally {
      if (mounted) setState(() => _checkingVerification = false);
    }
  }

  void _handleOpenLogin(BuildContext context) {
    if (widget.onOpenLogin != null) {
      widget.onOpenLogin!();
      return;
    }
    Navigator.of(context).push<AppUser?>(
      MaterialPageRoute(
        builder: (_) => CustomerAuthScreen(
          authService: widget.authService,
          popOnSuccess: true,
        ),
      ),
    );
  }

  Future<void> _openEditNicknameDialog(
    BuildContext context,
    AppUser effectiveUser,
    String currentNickname,
  ) async {
    if (!effectiveUser.canChangeNickname()) {
      final daysLeft = effectiveUser.nicknameCooldownDaysRemaining();
      final nextDate = effectiveUser.nextNicknameChangeDate;
      final nextLabel =
          nextDate != null ? ' (${DateFormatter.dateOnly(nextDate)})' : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Nickname hanya bisa diubah 30 hari sekali. Bisa diubah lagi dalam $daysLeft hari$nextLabel.',
          ),
        ),
      );
      return;
    }
    final savedNickname = await showDialog<String>(
      context: context,
      builder: (_) => _EditNicknameDialog(initialNickname: currentNickname),
    );
    if (!context.mounted || savedNickname == null) return;
    if (savedNickname.trim() == currentNickname.trim()) return;
    try {
      await widget.authService.updateOwnCustomerProfile(
        uid: effectiveUser.uid,
        nama: savedNickname,
      );
      if (!mounted) return;
      setState(() {
        _optimisticName = savedNickname;
        _optimisticNicknameUpdatedAt = DateTime.now();
      });
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Nickname berhasil diperbarui. Perubahan berikutnya tersedia dalam 30 hari.',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan nickname: $e')),
      );
    }
  }

  Future<void> _openEditBirthDatePicker(
    BuildContext context,
    AppUser currentUser,
    DateTime? currentBirthDate,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = currentBirthDate != null && !currentBirthDate.isAfter(today)
        ? currentBirthDate
        : DateTime(2000, 1, 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1920, 1, 1),
      lastDate: today,
      helpText: 'Pilih Tanggal Ulang Tahun',
    );
    if (!context.mounted || picked == null) return;
    final normalized = DateTime(picked.year, picked.month, picked.day);
    try {
      await widget.authService.updateOwnCustomerProfile(
        uid: currentUser.uid,
        birthDate: normalized,
      );
      if (!mounted) return;
      setState(() => _optimisticBirthDate = normalized);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tanggal ulang tahun berhasil disimpan')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan ulang tahun: $e')),
      );
    }
  }

  void _copyUid(BuildContext context, String uid) {
    Clipboard.setData(ClipboardData(text: uid));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('UID akun berhasil disalin')),
    );
  }

  Future<void> _openEditEmailDialog(
    BuildContext context,
    AppUser currentUser,
    String currentEmail,
  ) async {
    final result = await showDialog<({String email, String password})>(
      context: context,
      builder: (_) => _EditEmailDialog(initialEmail: currentEmail),
    );
    if (!context.mounted || result == null) return;
    try {
      await widget.authService.requestEmailChangeVerification(
        newEmail: result.email,
        currentPassword: result.password,
      );
      if (!mounted) return;
      setState(() {
        _optimisticEmail = result.email;
        _optimisticEmailVerified = false;
      });
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Link verifikasi telah dikirim ke ${result.email}. Klik tautan di inbox lalu tekan Cek Status.',
          ),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!context.mounted) return;
      final msg = switch (e.code) {
        'requires-recent-login' =>
          'Masukkan kata sandi saat ini pada dialog Ubah Email untuk verifikasi keamanan.',
        'wrong-password' || 'invalid-credential' =>
          'Kata sandi saat ini salah.',
        'email-already-in-use' => 'Email tersebut sudah digunakan akun lain.',
        _ => e.message ?? 'Gagal memperbarui email (${e.code}).',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan email: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = widget.user;
    final effectiveName =
        (_optimisticName ?? currentUser?.nama ?? '').trim();
    final effectiveNicknameUpdatedAt =
        _optimisticNicknameUpdatedAt ?? currentUser?.nicknameUpdatedAt;
    final effectiveEmail =
        (_optimisticEmail ?? currentUser?.email ?? '').trim();
    bool authEmailVerified = false;
    try {
      authEmailVerified = widget.authService.isCurrentEmailVerified;
    } catch (_) {}
    final isEmailVerified = effectiveEmail.isNotEmpty &&
        (_optimisticEmailVerified ??
            ((currentUser?.emailVerified ?? false) || authEmailVerified));
    final effectiveBirthDate = _optimisticBirthDate ?? currentUser?.birthDate;
    final effectiveUser = currentUser?.copyWith(
      nama: effectiveName,
      email: effectiveEmail,
      birthDate: effectiveBirthDate,
      nicknameUpdatedAt: effectiveNicknameUpdatedAt,
    );
    final canEditNickname = effectiveUser?.canChangeNickname() ?? true;
    final nicknameDaysLeft =
        effectiveUser?.nicknameCooldownDaysRemaining() ?? 0;
    final nextNicknameDate = effectiveUser?.nextNicknameChangeDate;
    final identityCard = currentUser == null
        ? Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: const BoxDecoration(
                          color: CustomerColors.softLatte,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.person_outline_rounded,
                          size: 30,
                          color: CustomerColors.espresso,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pengunjung Cafe Mayra',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: CustomerColors.espresso,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Belum masuk akun • Masuk untuk checkout & pantau status pesanan real-time',
                              style: TextStyle(
                                fontSize: 13,
                                color: CustomerColors.mutedText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => _handleOpenLogin(context),
                    icon: const Icon(Icons.login_rounded),
                    label: const Text('Masuk / Daftar Akun'),
                  ),
                ],
              ),
            ),
          )
        : Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  UserProfileAvatar(
                    name: effectiveName,
                    photoUrl: currentUser.effectivePhotoUrl,
                    radius: 28,
                    backgroundColor: CustomerColors.espresso,
                    foregroundColor: Colors.white,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          effectiveName,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (currentUser.isGuest) ...[
                          const SizedBox(height: 2),
                          const Text(
                            'Mode Tamu (Guest)',
                            style: TextStyle(
                              fontSize: 13,
                              color: CustomerColors.mutedText,
                            ),
                          ),
                        ] else ...[
                          if (currentUser.whatsapp.trim().isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                const Icon(
                                  Icons.phone_outlined,
                                  size: 14,
                                  color: CustomerColors.mutedText,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    currentUser.whatsapp,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: CustomerColors.mutedText,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (effectiveEmail.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: (isEmailVerified
                                        ? CustomerColors.sage
                                        : CustomerColors.amber)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isEmailVerified
                                        ? Icons.verified_rounded
                                        : Icons.schedule_rounded,
                                    size: 12,
                                    color: isEmailVerified
                                        ? CustomerColors.sage
                                        : CustomerColors.amber,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      isEmailVerified
                                          ? 'Akun Terverifikasi'
                                          : 'Menunggu Verifikasi Email',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: isEmailVerified
                                            ? CustomerColors.sage
                                            : CustomerColors.amber,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );

    final orderSummaryCard = currentUser == null
        ? null
        : Card(
            key: const ValueKey('profile_order_summary_card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _ProfileStatTile(
                          label: 'Pesanan Aktif',
                          value: '${widget.activeOrderCount}',
                          highlight: widget.activeOrderCount > 0,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 36,
                        color: CustomerColors.border,
                      ),
                      Expanded(
                        child: _ProfileStatTile(
                          label: 'Total Pesanan',
                          value: '${widget.totalOrderCount}',
                        ),
                      ),
                    ],
                  ),
                  if (widget.onOpenOrders != null) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: widget.onOpenOrders,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(
                        Icons.history_rounded,
                        size: 17,
                      ),
                      label: const Text(
                        'Lihat Riwayat Pesanan',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );

    final uidFooterStrip = (currentUser == null || currentUser.isGuest)
        ? null
        : InkWell(
            key: const ValueKey('profile_uid_tile'),
            onTap: () => _copyUid(context, currentUser.uid),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: CustomerColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: CustomerColors.border),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.fingerprint_rounded,
                    size: 16,
                    color: CustomerColors.mutedText,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'UID Akun: ',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: CustomerColors.mutedText,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      currentUser.uid,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: CustomerColors.mutedText,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.copy_rounded,
                        size: 14,
                        color: CustomerColors.caramel,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Salin',
                        style: TextStyle(
                          fontSize: 12,
                          color: CustomerColors.caramel,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );

    final settingsCard = (currentUser == null || currentUser.isGuest)
        ? null
        : Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  key: const ValueKey('profile_nickname_tile'),
                  leading: const CircleAvatar(
                    backgroundColor: CustomerColors.softLatte,
                    child: Icon(
                      Icons.badge_outlined,
                      color: CustomerColors.espresso,
                    ),
                  ),
                  title: const Text(
                    'Nickname',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        effectiveName.isEmpty ? 'Belum diatur' : effectiveName,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: CustomerColors.mutedText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        canEditNickname
                            ? 'Dapat diubah 1× setiap 30 hari'
                            : 'Bisa diubah lagi dalam $nicknameDaysLeft hari'
                                '${nextNicknameDate != null ? ' (${DateFormatter.dateOnly(nextNicknameDate)})' : ''}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: canEditNickname
                              ? FontWeight.w500
                              : FontWeight.w600,
                          color: canEditNickname
                              ? CustomerColors.mutedText
                              : CustomerColors.amber,
                        ),
                      ),
                    ],
                  ),
                  trailing: canEditNickname
                      ? const Text(
                          'Ubah',
                          style: TextStyle(
                            color: CustomerColors.caramel,
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      : Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: CustomerColors.softLatte,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '$nicknameDaysLeft hr',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: CustomerColors.mutedText,
                            ),
                          ),
                        ),
                  onTap: () => _openEditNicknameDialog(
                    context,
                    effectiveUser!,
                    effectiveName,
                  ),
                ),
                const Divider(height: 1, indent: 72),
                ListTile(
                  key: const ValueKey('profile_birthday_tile'),
                  leading: CircleAvatar(
                    backgroundColor: CustomerColors.softLatte,
                    child: Icon(
                      Icons.cake_outlined,
                      color: effectiveBirthDate == null
                          ? CustomerColors.caramel
                          : CustomerColors.espresso,
                    ),
                  ),
                  title: const Text(
                    'Ulang Tahun',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    effectiveBirthDate != null
                        ? DateFormatter.dateOnly(effectiveBirthDate)
                        : 'Belum diatur • Tambahkan tanggal ulang tahun',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: CustomerColors.mutedText,
                    ),
                  ),
                  trailing: Text(
                    effectiveBirthDate == null ? 'Atur' : 'Ubah',
                    style: const TextStyle(
                      color: CustomerColors.caramel,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onTap: () => _openEditBirthDatePicker(
                    context,
                    currentUser,
                    effectiveBirthDate,
                  ),
                ),
                const Divider(height: 1, indent: 72),
                ListTile(
                  key: const ValueKey('profile_email_tile'),
                  leading: CircleAvatar(
                    backgroundColor: CustomerColors.softLatte,
                    child: Icon(
                      isEmailVerified
                          ? Icons.mark_email_read_outlined
                          : Icons.email_outlined,
                      color: isEmailVerified
                          ? CustomerColors.sage
                          : (effectiveEmail.isEmpty
                              ? CustomerColors.caramel
                              : CustomerColors.espresso),
                    ),
                  ),
                  title: Text(
                    effectiveEmail.isEmpty
                        ? 'Tambahkan Email'
                        : 'Email Profil',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        effectiveEmail.isEmpty
                            ? 'Belum ada email • Tambahkan & verifikasi email Anda'
                            : effectiveEmail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: CustomerColors.mutedText,
                        ),
                      ),
                      if (effectiveEmail.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isEmailVerified
                                ? CustomerColors.sage.withValues(alpha: 0.14)
                                : CustomerColors.amber.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isEmailVerified
                                    ? Icons.verified_rounded
                                    : Icons.schedule_rounded,
                                size: 12,
                                color: isEmailVerified
                                    ? CustomerColors.sage
                                    : CustomerColors.amber,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isEmailVerified
                                    ? 'Terverifikasi'
                                    : 'Belum Verifikasi',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: isEmailVerified
                                      ? CustomerColors.sage
                                      : CustomerColors.amber,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  trailing: Text(
                    effectiveEmail.isEmpty ? 'Tambah' : 'Ubah',
                    style: const TextStyle(
                      color: CustomerColors.caramel,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onTap: () => _openEditEmailDialog(
                    context,
                    currentUser,
                    effectiveEmail,
                  ),
                ),
                if (effectiveEmail.isNotEmpty && !isEmailVerified)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(72, 0, 16, 14),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          key: const ValueKey('profile_send_verify_btn'),
                          onPressed: _sendingVerification ||
                                  _resendCooldownSeconds > 0
                              ? null
                              : () => _sendVerificationEmail(
                                    context,
                                    effectiveEmail,
                                  ),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          icon: _sendingVerification
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.send_rounded, size: 15),
                          label: Text(
                            _resendCooldownSeconds > 0
                                ? 'Kirim Ulang (${_resendCooldownSeconds}d)'
                                : 'Kirim Verifikasi',
                          ),
                        ),
                        OutlinedButton.icon(
                          key: const ValueKey('profile_check_verify_btn'),
                          onPressed: _checkingVerification
                              ? null
                              : () => _checkEmailVerificationStatus(context),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          icon: _checkingVerification
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.refresh_rounded,
                                  size: 16,
                                ),
                          label: const Text('Cek Status'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );

    final accountActions = currentUser == null
        ? const <Widget>[]
        : <Widget>[
            OutlinedButton.icon(
              onPressed: () => widget.authService.signOut(),
              style: OutlinedButton.styleFrom(
                foregroundColor: CustomerColors.espresso,
                side: const BorderSide(color: CustomerColors.border),
                backgroundColor: CustomerColors.surface,
                minimumSize: const Size(0, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.logout_rounded, size: 19),
              label: const Text(
                'Keluar',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            if (!AuthService.isDemoCustomerEmail(effectiveEmail)) ...[
              const SizedBox(height: 20),
              const Row(
                children: [
                  Expanded(child: Divider()),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      'Zona Bahaya',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: CustomerColors.mutedText,
                      ),
                    ),
                  ),
                  Expanded(child: Divider()),
                ],
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const ValueKey('profile_delete_account_btn'),
                onPressed: () async {
                  final deleted = await showDeleteAccountDialog(
                    context,
                    email: effectiveEmail,
                    authService: widget.authService,
                    isGuest: currentUser.isGuest,
                  );
                  if (deleted && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Akun & email berhasil dihapus permanen dari Firebase.',
                        ),
                      ),
                    );
                  }
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: CustomerColors.danger,
                  side: BorderSide(
                    color: CustomerColors.danger.withValues(alpha: 0.45),
                  ),
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.delete_forever_outlined, size: 19),
                label: const Text(
                  'Hapus Akun & Email',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 960;
        if (isDesktop && settingsCard != null) {
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1240),
              child: ListView(
                key: const ValueKey('profile_desktop_layout'),
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 36),
                children: [
                  const Text(
                    'Profil Pelanggan',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: CustomerColors.espresso,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Kelola informasi akun, verifikasi email, dan preferensi profil Anda.',
                    style: TextStyle(
                      fontSize: 13,
                      color: CustomerColors.mutedText,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 4,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            identityCard,
                            if (orderSummaryCard != null) ...[
                              const SizedBox(height: 14),
                              orderSummaryCard,
                            ],
                            if (accountActions.isNotEmpty) ...[
                              const SizedBox(height: 18),
                              ...accountActions,
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 22),
                      Expanded(
                        flex: 6,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            settingsCard,
                            if (uidFooterStrip != null) ...[
                              const SizedBox(height: 14),
                              uidFooterStrip,
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 56),
              children: [
                const Text(
                  'Profil Pelanggan',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: CustomerColors.espresso,
                  ),
                ),
                const SizedBox(height: 16),
                identityCard,
                if (orderSummaryCard != null) ...[
                  const SizedBox(height: 14),
                  orderSummaryCard,
                ],
                if (settingsCard != null) ...[
                  const SizedBox(height: 14),
                  settingsCard,
                ],
                if (uidFooterStrip != null) ...[
                  const SizedBox(height: 12),
                  uidFooterStrip,
                ],
                if (accountActions.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  ...accountActions,
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ProfileStatTile extends StatelessWidget {
  const _ProfileStatTile({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: highlight ? CustomerColors.caramel : CustomerColors.espresso,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: CustomerColors.mutedText,
          ),
        ),
      ],
    );
  }
}

class _EditNicknameDialog extends StatefulWidget {
  const _EditNicknameDialog({required this.initialNickname});

  final String initialNickname;

  @override
  State<_EditNicknameDialog> createState() => _EditNicknameDialogState();
}

class _EditNicknameDialogState extends State<_EditNicknameDialog> {
  late final TextEditingController _nameCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialNickname);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final err = InputValidators.validateText(
      _nameCtrl.text,
      label: 'Nickname',
      minLength: 2,
      maxLength: 80,
    );
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.pop(context, _nameCtrl.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ubah Nickname'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _nameCtrl,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.name,
            textCapitalization: TextCapitalization.words,
            inputFormatters: InputValidators.personName(maxLength: 50),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              labelText: 'Nickname',
              hintText: 'Nama panggilan (mis. Budi)',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Catatan: Nickname hanya dapat diubah 1 kali setiap 30 hari.',
            style: TextStyle(
              fontSize: 12,
              color: CustomerColors.mutedText,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(
                color: CustomerColors.danger,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Simpan Nickname'),
        ),
      ],
    );
  }
}

class _EditEmailDialog extends StatefulWidget {
  const _EditEmailDialog({required this.initialEmail});

  final String initialEmail;

  @override
  State<_EditEmailDialog> createState() => _EditEmailDialogState();
}

class _EditEmailDialogState extends State<_EditEmailDialog> {
  late final TextEditingController _emailCtrl;
  final TextEditingController _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final err = InputValidators.validateEmail(
      _emailCtrl.text,
      required: true,
      label: 'Email',
    );
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.pop(
      context,
      (
        email: AuthService.normalizeEmail(_emailCtrl.text),
        password: _passwordCtrl.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.initialEmail.trim().isEmpty;
    return AlertDialog(
      title: Text(isNew ? 'Tambahkan & Verifikasi Email' : 'Ubah Email Profil'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _emailCtrl,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.emailAddress,
            inputFormatters: InputValidators.maxLength(50),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: const InputDecoration(
              labelText: 'Alamat Email',
              hintText: 'contoh@email.com',
              prefixIcon: Icon(Icons.email_outlined),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _passwordCtrl,
            obscureText: _obscurePassword,
            autocorrect: false,
            enableSuggestions: false,
            inputFormatters: InputValidators.maxLength(255),
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Kata Sandi Saat Ini',
              hintText: 'Untuk konfirmasi keamanan Firebase',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Firebase akan mengirim tautan verifikasi ke alamat email tersebut.',
            style: TextStyle(
              fontSize: 12,
              color: CustomerColors.mutedText,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(
                color: CustomerColors.danger,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Kirim Link Verifikasi'),
        ),
      ],
    );
  }
}

import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/customer_theme.dart';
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
  String? _optimisticEmail;

  @override
  void didUpdateWidget(covariant ProfileTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.user?.uid != oldWidget.user?.uid ||
        widget.user?.email != oldWidget.user?.email) {
      _optimisticEmail = null;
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

  Future<void> _openEditEmailDialog(
    BuildContext context,
    AppUser currentUser,
    String currentEmail,
  ) async {
    final savedEmail = await showDialog<String>(
      context: context,
      builder: (_) => _EditEmailDialog(initialEmail: currentEmail),
    );
    if (!context.mounted || savedEmail == null) return;
    try {
      await widget.authService.updateOwnCustomerProfile(
        uid: currentUser.uid,
        email: savedEmail,
      );
      if (!mounted) return;
      setState(() => _optimisticEmail = savedEmail);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Email berhasil disimpan ke profil')),
      );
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
    final effectiveEmail =
        (_optimisticEmail ?? currentUser?.email ?? '').trim();
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.all(20),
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
            if (currentUser == null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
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
            else ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      UserProfileAvatar(
                        name: currentUser.nama,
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
                              currentUser.nama,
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
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.email_outlined,
                                      size: 14,
                                      color: CustomerColors.mutedText,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        effectiveEmail,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: CustomerColors.mutedText,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!currentUser.isGuest) ...[
                const SizedBox(height: 14),
                Card(
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    leading: CircleAvatar(
                      backgroundColor: CustomerColors.softLatte,
                      child: Icon(
                        Icons.email_outlined,
                        color: effectiveEmail.isEmpty
                            ? CustomerColors.caramel
                            : CustomerColors.espresso,
                      ),
                    ),
                    title: Text(
                      effectiveEmail.isEmpty
                          ? 'Tambahkan Email'
                          : 'Email Profil',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      effectiveEmail.isEmpty
                          ? 'Belum ada email • Tambahkan email setelah masuk akun'
                          : effectiveEmail,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: CustomerColors.mutedText,
                      ),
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
                ),
              ],
              if (widget.onOpenOrders != null) ...[
                const SizedBox(height: 14),
                Card(
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    leading: CircleAvatar(
                      backgroundColor: CustomerColors.softLatte,
                      child: Badge(
                        isLabelVisible: widget.activeOrderCount > 0,
                        label: Text('${widget.activeOrderCount}'),
                        child: const Icon(
                          Icons.receipt_long_rounded,
                          color: CustomerColors.espresso,
                        ),
                      ),
                    ),
                    title: const Text(
                      'Pesanan & Status Real-Time',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      widget.activeOrderCount > 0
                          ? '${widget.activeOrderCount} pesanan sedang diproses'
                          : widget.totalOrderCount > 0
                              ? '${widget.totalOrderCount} riwayat transaksi tersimpan'
                              : 'Pantau status pesanan dan lihat struk digital',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: CustomerColors.mutedText,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: widget.onOpenOrders,
                  ),
                ),
              ],
            ],
            if (currentUser != null) ...[
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: () => widget.authService.signOut(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: CustomerColors.danger,
                  side: const BorderSide(color: CustomerColors.danger),
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Keluar'),
              ),
            ],
          ],
        ),
      ),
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
  String? _error;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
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
    Navigator.pop(context, AuthService.normalizeEmail(_emailCtrl.text));
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.initialEmail.trim().isEmpty;
    return AlertDialog(
      title: Text(isNew ? 'Tambahkan Email' : 'Ubah Email Profil'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _emailCtrl,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            inputFormatters: InputValidators.maxLength(120),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              labelText: 'Alamat Email',
              hintText: 'contoh@email.com',
              prefixIcon: Icon(Icons.email_outlined),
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
          child: const Text('Simpan Email'),
        ),
      ],
    );
  }
}

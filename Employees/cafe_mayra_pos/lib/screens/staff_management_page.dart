import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';

class StaffManagementPage extends StatefulWidget {
  const StaffManagementPage({
    super.key,
    required this.currentUser,
    required this.authService,
    this.onClose,
  });

  final AppUser currentUser;
  final AuthService authService;
  final VoidCallback? onClose;

  @override
  State<StaffManagementPage> createState() => _StaffManagementPageState();
}

class _StaffManagementPageState extends State<StaffManagementPage> {
  static const List<UserRole> _staffRoles = [
    UserRole.barista,
    UserRole.manager,
    UserRole.admin,
  ];

  late final Stream<List<AppUser>> _usersStream;

  @override
  void initState() {
    super.initState();
    _usersStream = widget.authService.watchAllUsers();
  }

  Future<void> _createStaffDialog() async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    UserRole role = UserRole.barista;
    String? err;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Tambah Akun Staf Baru'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 410),
            child: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Nama Lengkap'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration:
                          const InputDecoration(labelText: 'Email Staf'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: passCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password Awal (min. 6 karakter)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<UserRole>(
                      initialValue: role,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'Peran (RBAC)'),
                      items: const [
                        DropdownMenuItem(
                          value: UserRole.barista,
                          child: Text('Barista (Kasir, Antrean & Customer)'),
                        ),
                        DropdownMenuItem(
                          value: UserRole.manager,
                          child: Text('Manager (Stok, Menu & Laporan)'),
                        ),
                        DropdownMenuItem(
                          value: UserRole.admin,
                          child: Text('Admin (Akses Penuh & Hak Akses)'),
                        ),
                      ],
                      onChanged: (v) =>
                          setDialogState(() => role = v ?? UserRole.barista),
                    ),
                    if (err != null) ...[
                      const SizedBox(height: 10),
                      Text(err!,
                          style: const TextStyle(color: PosColors.danger)),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty ||
                          !emailCtrl.text.contains('@') ||
                          passCtrl.text.length < 6) {
                        setDialogState(
                          () => err = 'Lengkapi nama, email, dan password.',
                        );
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        err = null;
                      });
                      try {
                        await widget.authService.createStaffAccount(
                          nama: nameCtrl.text,
                          email: emailCtrl.text,
                          password: passCtrl.text,
                          role: role,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (e) {
                        setDialogState(() {
                          saving = false;
                          err = 'Gagal membuat akun: $e';
                        });
                      }
                    },
              child: Text(saving ? 'Menyimpan...' : 'Buat Akun'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    emailCtrl.dispose();
    passCtrl.dispose();
  }

  String _permissionsSummary(UserRole role) {
    switch (role) {
      case UserRole.barista:
        return 'Kasir POS • Antrean Customer • Transaksi • Customer';
      case UserRole.manager:
        return 'Semua akses Barista + Laporan & HPP • Katalog • Promo • Stok • Layar Pelanggan';
      case UserRole.admin:
        return 'Akses Penuh + Kelola Staff & Hak Akses • Pengaturan Kafe';
      case UserRole.customer:
        return 'Aplikasi Customer';
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AppUser>>(
      stream: _usersStream,
      builder: (context, snapshot) {
        final staffUsers = (snapshot.data ?? const <AppUser>[])
            .where((u) => u.role.isStaff)
            .toList();

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'STAFF & HAK AKSES',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                          color: PosColors.espresso,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Pengaturan hak akses (RBAC) karyawan. Akun staff baru hanya bisa dibuat di menu ini oleh Admin.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: PosColors.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton.icon(
                      onPressed: widget.currentUser.role.canManageStaffAndSettings
                          ? _createStaffDialog
                          : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: PosColors.espresso,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                      label: const Text('Tambah Akun Staf'),
                    ),
                    if (widget.onClose != null) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Tutup',
                        onPressed: widget.onClose,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'MATRIKS HAK AKSES PERAN (RBAC)',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                        color: PosColors.espresso,
                      ),
                    ),
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (context, c) {
                        final cols = c.maxWidth >= 760
                            ? 3
                            : c.maxWidth >= 500
                                ? 2
                                : 1;
                        const gap = 10.0;
                        final w = (c.maxWidth - gap * (cols - 1)) / cols;
                        return Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: _staffRoles.map((r) {
                            return SizedBox(
                              width: w,
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: PosColors.softCream,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: PosColors.border),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.label,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: PosColors.espresso,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _permissionsSummary(r),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: PosColors.mutedText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: staffUsers.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(28),
                      child: Center(
                        child: Text(
                          'Belum ada akun staff.',
                          style: TextStyle(color: PosColors.mutedText),
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: staffUsers.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, idx) {
                        final u = staffUsers[idx];
                        final isSelf = u.uid == widget.currentUser.uid;
                        return LayoutBuilder(
                          builder: (context, rowC) {
                            final compact = rowC.maxWidth < 580;
                            final roleDropdown = DropdownButton<UserRole>(
                              value: u.role,
                              underline: const SizedBox.shrink(),
                              onChanged: isSelf
                                  ? null
                                  : (newRole) {
                                      if (newRole == null) return;
                                      widget.authService.updateUserRoleAndStatus(
                                        uid: u.uid,
                                        role: newRole,
                                        isActive: u.isActive,
                                      );
                                    },
                              items: _staffRoles
                                  .map(
                                    (r) => DropdownMenuItem(
                                      value: r,
                                      child: Text(r.label),
                                    ),
                                  )
                                  .toList(),
                            );
                            final statusSwitch = Switch(
                              value: u.isActive,
                              activeTrackColor: PosColors.caramel,
                              onChanged: isSelf
                                  ? null
                                  : (active) =>
                                      widget.authService.updateUserRoleAndStatus(
                                        uid: u.uid,
                                        role: u.role,
                                        isActive: active,
                                      ),
                            );
                            final infoColumn = Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '${u.nama}${isSelf ? ' (Anda)' : ''}',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.espresso,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: u.isActive
                                            ? PosColors.caramel
                                                .withValues(alpha: 0.14)
                                            : PosColors.danger
                                                .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        u.isActive ? 'Aktif' : 'Nonaktif',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: u.isActive
                                              ? PosColors.caramel
                                              : PosColors.danger,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${u.email} • Terdaftar ${DateFormatter.dateOnly(u.createdAt)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: PosColors.mutedText,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _permissionsSummary(u.role),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: PosColors.mutedText,
                                  ),
                                ),
                              ],
                            );
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      UserProfileAvatar(
                                        name: u.nama,
                                        photoUrl: u.effectivePhotoUrl,
                                        radius: 20,
                                        backgroundColor: u.isActive
                                            ? PosColors.espresso
                                            : PosColors.mutedText,
                                        foregroundColor: Colors.white,
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(child: infoColumn),
                                      if (!compact) ...[
                                        const SizedBox(width: 12),
                                        roleDropdown,
                                        const SizedBox(width: 8),
                                        statusSwitch,
                                      ],
                                    ],
                                  ),
                                  if (compact) ...[
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        roleDropdown,
                                        const SizedBox(width: 8),
                                        statusSwitch,
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

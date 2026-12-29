import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';
import '../widgets/pos_action_button.dart';
import '../widgets/searchable_keyword_dropdown.dart';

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
    _usersStream = widget.authService.watchStaffUsers();
  }

  Future<void> _createStaffDialog() async {
    final canChooseAnyRole = widget.currentUser.role.canManageStaffAndSettings;
    final allowedRoles = canChooseAnyRole
        ? _staffRoles
        : const [UserRole.barista];

    await showDialog<void>(
      context: context,
      builder: (_) => _CreateStaffDialog(
        authService: widget.authService,
        canChooseAnyRole: canChooseAnyRole,
        allowedRoles: allowedRoles,
      ),
    );
  }

  String _permissionsSummary(UserRole role) {
    switch (role) {
      case UserRole.barista:
        return 'Kasir POS • Antrean Customer • Transaksi • Customer';
      case UserRole.manager:
        return 'Semua akses operasional, Pengaturan Kafe, lihat staf, daftar & kelola aktif Barista';
      case UserRole.admin:
        return 'Akses Penuh + Kelola Staff & Hak Akses • Pengaturan Kafe';
      case UserRole.customer:
        return 'Aplikasi Customer';
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEditStaffRoles = widget.currentUser.role.canManageStaffAndSettings;
    final canRegisterStaff = widget.currentUser.role.canViewAndRegisterStaff;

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
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.4,
                          color: PosColors.espresso,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Daftar staf & hak akses (RBAC). Admin mengelola seluruh peran; Manager dapat mengatur Pengaturan Kafe, melihat staf, serta mendaftarkan & mengaktifkan/nonaktifkan Barista.',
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
                      onPressed: canRegisterStaff ? _createStaffDialog : null,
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
                      PosIconActionButton.close(
                        onPressed: widget.onClose,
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
                        fontWeight: FontWeight.w700,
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
                                        fontWeight: FontWeight.w700,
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
                            final roleWidget = canEditStaffRoles
                                ? DropdownButton<UserRole>(
                                    value: u.role,
                                    underline: const SizedBox.shrink(),
                                    onChanged: isSelf
                                        ? null
                                        : (newRole) {
                                            if (newRole == null) return;
                                            widget.authService
                                                .updateUserRoleAndStatus(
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
                                  )
                                : Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: PosColors.softCream,
                                      borderRadius: BorderRadius.circular(8),
                                      border:
                                          Border.all(color: PosColors.border),
                                    ),
                                    child: Text(
                                      u.role.label,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.espresso,
                                      ),
                                    ),
                                  );
                            final canToggleStatus = !isSelf &&
                                (canEditStaffRoles ||
                                    (canRegisterStaff &&
                                        u.role == UserRole.barista));
                            final statusWidget =
                                canEditStaffRoles || canToggleStatus
                                    ? Switch(
                                        value: u.isActive,
                                        activeTrackColor: PosColors.caramel,
                                        onChanged: !canToggleStatus
                                            ? null
                                            : (active) => widget.authService
                                                .updateUserRoleAndStatus(
                                                  uid: u.uid,
                                                  role: u.role,
                                                  isActive: active,
                                                ),
                                      )
                                    : const SizedBox.shrink();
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
                                        roleWidget,
                                        if (canEditStaffRoles ||
                                            canToggleStatus) ...[
                                          const SizedBox(width: 8),
                                          statusWidget,
                                        ],
                                      ],
                                    ],
                                  ),
                                  if (compact) ...[
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        roleWidget,
                                        if (canEditStaffRoles ||
                                            canToggleStatus) ...[
                                          const SizedBox(width: 8),
                                          statusWidget,
                                        ],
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

class _CreateStaffDialog extends StatefulWidget {
  const _CreateStaffDialog({
    required this.authService,
    required this.canChooseAnyRole,
    required this.allowedRoles,
  });

  final AuthService authService;
  final bool canChooseAnyRole;
  final List<UserRole> allowedRoles;

  @override
  State<_CreateStaffDialog> createState() => _CreateStaffDialogState();
}

class _CreateStaffDialogState extends State<_CreateStaffDialog> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  late UserRole _role = widget.allowedRoles.first;
  bool _obscurePassword = true;
  String? _err;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  String _roleOptionLabel(UserRole r) {
    switch (r) {
      case UserRole.barista:
        return 'Barista (Kasir, Antrean & Customer)';
      case UserRole.manager:
        return 'Manager (Stok, Menu & Laporan)';
      case UserRole.admin:
        return 'Admin (Akses Penuh & Hak Akses)';
      case UserRole.customer:
        return 'Customer';
    }
  }

  Future<void> _submit() async {
    if (_saving) return;
    final nameErr = InputValidators.validateText(
      _nameCtrl.text,
      label: 'Nama Staf',
      minLength: 2,
      maxLength: 80,
    );
    if (nameErr != null) {
      setState(() => _err = nameErr);
      return;
    }
    final emailErr = InputValidators.validateEmail(
      _emailCtrl.text,
      required: true,
      label: 'Email Staf',
    );
    if (emailErr != null) {
      setState(() => _err = emailErr);
      return;
    }
    if (_passCtrl.text.length < 6) {
      setState(() => _err = 'Password awal minimal 6 karakter.');
      return;
    }
    setState(() {
      _saving = true;
      _err = null;
    });
    try {
      await widget.authService.createStaffAccount(
        nama: _nameCtrl.text,
        email: _emailCtrl.text,
        password: _passCtrl.text,
        role: _role,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _err = 'Gagal membuat akun: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah Akun Staf Baru'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 410),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _nameCtrl,
                  inputFormatters: InputValidators.maxLength(80),
                  decoration: const InputDecoration(labelText: 'Nama Lengkap'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  inputFormatters: InputValidators.maxLength(120),
                  decoration: const InputDecoration(labelText: 'Email Staf'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _passCtrl,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'Password Awal (min. 6 karakter)',
                    suffixIcon: IconButton(
                      tooltip: _obscurePassword
                          ? 'Tampilkan password'
                          : 'Sembunyikan password',
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () => setState(
                        () => _obscurePassword = !_obscurePassword,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SearchableKeywordDropdown<UserRole>(
                  value: _role,
                  enabled: widget.canChooseAnyRole,
                  decoration: const InputDecoration(labelText: 'Peran (RBAC)'),
                  options: widget.allowedRoles
                      .map(
                        (r) => SearchableKeywordOption<UserRole>(
                          value: r,
                          label: _roleOptionLabel(r),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (widget.canChooseAnyRole) {
                      setState(() => _role = v ?? UserRole.barista);
                    }
                  },
                ),
                if (!widget.canChooseAnyRole) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'Sebagai Manager, Anda dapat mendaftarkan akun Barista baru.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: PosColors.mutedText,
                    ),
                  ),
                ],
                if (_err != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _err!,
                    style: const TextStyle(color: PosColors.danger),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Menyimpan...' : 'Buat Akun'),
        ),
      ],
    );
  }
}

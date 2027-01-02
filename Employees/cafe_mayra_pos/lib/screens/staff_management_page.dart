import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';
import '../widgets/pos_action_button.dart';
import '../widgets/searchable_keyword_dropdown.dart';
import '../widgets/staggered_entrance.dart';

class StaffManagementPage extends StatefulWidget {
  const StaffManagementPage({
    super.key,
    required this.currentUser,
    required this.authService,
    this.settings = const CafeSettings(),
    this.settingsRepo,
    this.onSaveSettings,
    this.onClose,
  });

  final AppUser currentUser;
  final AuthService authService;
  final CafeSettings settings;
  final SettingsRepository? settingsRepo;
  final Future<void> Function(CafeSettings next)? onSaveSettings;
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

  Future<void> _openRolePermissionsDialog({
    UserRole initialRole = UserRole.barista,
    required bool canEdit,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _RoleFeaturePermissionsDialog(
        initialRole: initialRole,
        canEdit: canEdit,
        settings: widget.settings,
        onSave: (updated) async {
          if (widget.onSaveSettings != null) {
            await widget.onSaveSettings!(updated);
          } else if (widget.settingsRepo != null) {
            await widget.settingsRepo!.saveSettings(updated);
          }
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: PosColors.sage,
              content: Text('Hak akses fitur peran berhasil disimpan.'),
            ),
          );
        },
      ),
    );
  }

  String _permissionsSummary(UserRole role) {
    if (role == UserRole.admin) {
      return 'Akses Penuh (${PosFeatureKey.all.length} fitur)';
    }
    if (role == UserRole.customer) return 'Aplikasi Customer';
    final active = widget.settings.allowedFeaturesForRole(role);
    if (active.isEmpty) return 'Belum ada fitur aktif';
    final labels = PosFeatureDefinition.catalog
        .where((d) => active.contains(d.key))
        .map((d) => d.label)
        .toList();
    if (labels.length == PosFeatureKey.all.length) {
      return 'Semua fitur aktif (${labels.length}/${PosFeatureKey.all.length})';
    }
    if (labels.length <= 4) return labels.join(' • ');
    return '${labels.take(4).join(' • ')} (+${labels.length - 4} lainnya)';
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

  Widget _buildRoleMatrixCard({required bool canEditRoleMatrix}) {
    final totalFeatures = PosFeatureKey.all.length;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                Column(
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
                    const SizedBox(height: 2),
                    Text(
                      canEditRoleMatrix
                          ? 'Klik peran di bawah atau tombol Atur Hak Akses untuk memilih fitur per role.'
                          : 'Ringkasan fitur yang dapat dilihat setiap peran (hanya Admin yang dapat mengubah).',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: PosColors.mutedText,
                      ),
                    ),
                  ],
                ),
                OutlinedButton.icon(
                  key: const ValueKey('open_role_permissions_btn'),
                  onPressed: () => _openRolePermissionsDialog(
                    initialRole: UserRole.barista,
                    canEdit: canEditRoleMatrix,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: PosColors.espresso,
                    side: const BorderSide(color: PosColors.border),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: Icon(
                    canEditRoleMatrix
                        ? Icons.tune_rounded
                        : Icons.visibility_outlined,
                    size: 16,
                  ),
                  label: Text(
                    canEditRoleMatrix
                        ? 'Atur Hak Akses Fitur'
                        : 'Lihat Detail Fitur',
                  ),
                ),
              ],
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
                    final activeCount =
                        widget.settings.allowedFeaturesForRole(r).length;
                    final isCustom = widget.settings.hasCustomRoleFeatures(r);
                    return SizedBox(
                      width: w,
                      child: Material(
                        color: PosColors.softCream,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(color: PosColors.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => _openRolePermissionsDialog(
                            initialRole: r,
                            canEdit: canEditRoleMatrix,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        r.label,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: PosColors.espresso,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isCustom
                                            ? PosColors.caramel
                                                .withValues(alpha: 0.14)
                                            : Colors.white,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: isCustom
                                              ? PosColors.caramel
                                                  .withValues(alpha: 0.4)
                                              : PosColors.border,
                                        ),
                                      ),
                                      child: Text(
                                        r == UserRole.admin
                                            ? 'Penuh'
                                            : '$activeCount/$totalFeatures fitur',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: isCustom
                                              ? PosColors.caramel
                                              : PosColors.espresso,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _permissionsSummary(r),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: PosColors.mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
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
    );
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
            StaggeredFadeSlideIn(
              order: 0,
              child: Wrap(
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
                        'Daftar staf & pengaturan hak akses fitur per peran (RBAC). Admin dapat mengatur fitur apa saja yang tampil untuk Barista dan Manager secara real-time.',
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
            ),
            const SizedBox(height: 14),
            StaggeredFadeSlideIn(
              order: 1,
              child: _buildRoleMatrixCard(canEditRoleMatrix: canEditStaffRoles),
            ),
            const SizedBox(height: 14),
            StaggeredFadeSlideIn(
              order: 2,
              child: Card(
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
                  autocorrect: false,
                  enableSuggestions: false,
                  inputFormatters: InputValidators.personName(maxLength: 50),
                  decoration: const InputDecoration(labelText: 'Nama Lengkap'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _emailCtrl,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.emailAddress,
                  inputFormatters: InputValidators.maxLength(50),
                  decoration: const InputDecoration(labelText: 'Email Staf'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _passCtrl,
                  obscureText: _obscurePassword,
                  autocorrect: false,
                  enableSuggestions: false,
                  inputFormatters: InputValidators.maxLength(255),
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

class _RoleFeaturePermissionsDialog extends StatefulWidget {
  const _RoleFeaturePermissionsDialog({
    required this.initialRole,
    required this.canEdit,
    required this.settings,
    required this.onSave,
  });

  final UserRole initialRole;
  final bool canEdit;
  final CafeSettings settings;
  final Future<void> Function(CafeSettings updated) onSave;

  @override
  State<_RoleFeaturePermissionsDialog> createState() =>
      _RoleFeaturePermissionsDialogState();
}

class _RoleFeaturePermissionsDialogState
    extends State<_RoleFeaturePermissionsDialog> {
  static const List<UserRole> _staffRoles = [
    UserRole.barista,
    UserRole.manager,
    UserRole.admin,
  ];

  static const List<String> _featureGroups = [
    'Operasional',
    'Menu & Stok',
    'Keuangan',
    'Akun',
    'Pengaturan',
  ];

  late UserRole _selectedRole;
  late Map<String, Set<String>> _draftRoleFeatures;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedRole = widget.initialRole;
    _draftRoleFeatures = {
      UserRole.barista.value:
          widget.settings.allowedFeaturesForRole(UserRole.barista),
      UserRole.manager.value:
          widget.settings.allowedFeaturesForRole(UserRole.manager),
    };
  }

  bool _setEquals(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  Set<String> _activeFeaturesFor(UserRole role) {
    if (role == UserRole.admin) return Set<String>.from(PosFeatureKey.all);
    return _draftRoleFeatures[role.value] ??
        widget.settings.allowedFeaturesForRole(role);
  }

  bool get _hasChanges {
    for (final role in const [UserRole.barista, UserRole.manager]) {
      final current = widget.settings.allowedFeaturesForRole(role);
      final draft = _activeFeaturesFor(role);
      if (!_setEquals(current, draft)) return true;
    }
    return false;
  }

  bool _isRoleAtDefault(UserRole role) {
    if (role == UserRole.admin) return true;
    return _setEquals(
      _activeFeaturesFor(role),
      CafeSettings.defaultFeaturesForRole(role),
    );
  }

  void _toggleFeature(UserRole role, String featureKey, bool enabled) {
    if (role == UserRole.admin) return;
    setState(() {
      final next = Set<String>.from(_activeFeaturesFor(role));
      if (enabled) {
        next.add(featureKey);
      } else {
        next.remove(featureKey);
      }
      _draftRoleFeatures[role.value] = next;
    });
  }

  void _resetSelectedRoleToDefault() {
    if (_selectedRole == UserRole.admin) return;
    setState(() {
      _draftRoleFeatures[_selectedRole.value] =
          CafeSettings.defaultFeaturesForRole(_selectedRole);
    });
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      var updated = widget.settings;
      for (final role in const [UserRole.barista, UserRole.manager]) {
        final draft = _activeFeaturesFor(role);
        final defaults = CafeSettings.defaultFeaturesForRole(role);
        if (_setEquals(draft, defaults)) {
          updated = updated.resetRoleFeatures(role);
        } else {
          updated = updated.withRoleFeatures(role, draft);
        }
      }
      await widget.onSave(updated);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Gagal menyimpan hak akses: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLockedAdmin = _selectedRole == UserRole.admin;
    final canToggle = widget.canEdit && !isLockedAdmin && !_saving;
    final selectedFeatures = _activeFeaturesFor(_selectedRole);
    final totalFeatures = PosFeatureKey.all.length;

    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 720),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Sticky Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 16, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Pengaturan Hak Akses Fitur per Role',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: PosColors.espresso,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.canEdit
                              ? 'Pilih menu & fitur apa saja yang dapat dilihat Barista dan Manager. Perubahan langsung berlaku real-time.'
                              : 'Mode baca saja — hanya Admin yang dapat mengubah hak akses fitur peran.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  PosIconActionButton.close(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Role Selector Chips
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final r in _staffRoles)
                    ChoiceChip(
                      key: ValueKey('role_matrix_tab_${r.value}'),
                      selected: _selectedRole == r,
                      showCheckmark: false,
                      label: Text(
                        r == UserRole.admin
                            ? '${r.label} (Penuh)'
                            : '${r.label} (${_activeFeaturesFor(r).length}/$totalFeatures)',
                      ),
                      onSelected: (_) => setState(() => _selectedRole = r),
                    ),
                  if (isLockedAdmin)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: PosColors.softCream,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 13,
                            color: PosColors.mutedText,
                          ),
                          SizedBox(width: 5),
                          Text(
                            'Admin selalu memiliki akses penuh',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: PosColors.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1, color: PosColors.border),

            // Scrollable Grouped Feature Switches
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: LayoutBuilder(
                  builder: (context, c) {
                    final cols = c.maxWidth >= 640 ? 2 : 1;
                    const gap = 12.0;
                    final colW = (c.maxWidth - gap * (cols - 1)) / cols;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: _featureGroups.map((groupName) {
                        final defs = PosFeatureDefinition.catalog
                            .where((d) => d.group == groupName)
                            .toList();
                        return SizedBox(
                          width: colW,
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFAF7F2),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: PosColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      groupName.toUpperCase(),
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.8,
                                        color: PosColors.mutedText,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      '${defs.where((d) => selectedFeatures.contains(d.key)).length}/${defs.length}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.espresso,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (groupName == 'Keuangan') ...[
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Jika keduanya aktif, tampil tergabung dalam 1 menu Laporan & Transaksi.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: PosColors.mutedText,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                for (int i = 0; i < defs.length; i++) ...[
                                  if (i > 0)
                                    const Divider(
                                      height: 12,
                                      color: PosColors.border,
                                    ),
                                  Row(
                                    children: [
                                      Container(
                                        width: 30,
                                        height: 30,
                                        decoration: BoxDecoration(
                                          color: selectedFeatures
                                                  .contains(defs[i].key)
                                              ? PosColors.espresso
                                                  .withValues(alpha: 0.08)
                                              : Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color: PosColors.border,
                                          ),
                                        ),
                                        child: Icon(
                                          defs[i].icon,
                                          size: 16,
                                          color: selectedFeatures
                                                  .contains(defs[i].key)
                                              ? PosColors.espresso
                                              : PosColors.mutedText,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              defs[i].label,
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                                color: PosColors.espresso,
                                              ),
                                            ),
                                            Text(
                                              defs[i].description,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: PosColors.mutedText,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Transform.scale(
                                        scale: 0.85,
                                        child: Switch(
                                          key: ValueKey(
                                            'role_perm_${_selectedRole.value}_${defs[i].key}',
                                          ),
                                          value: selectedFeatures
                                              .contains(defs[i].key),
                                          onChanged: canToggle
                                              ? (v) => _toggleFeature(
                                                    _selectedRole,
                                                    defs[i].key,
                                                    v,
                                                  )
                                              : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ),
            ),

            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: PosColors.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),

            const Divider(height: 1, color: PosColors.border),
            // Sticky Footer
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  if (widget.canEdit &&
                      !isLockedAdmin &&
                      !_isRoleAtDefault(_selectedRole))
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _resetSelectedRoleToDefault,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: PosColors.espresso,
                        side: const BorderSide(color: PosColors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.restart_alt_rounded, size: 16),
                      label: const Text('Reset Default'),
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    child: Text(widget.canEdit ? 'Batal' : 'Tutup'),
                  ),
                  if (widget.canEdit) ...[
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      key: const ValueKey('save_role_permissions_btn'),
                      onPressed: (_hasChanges && !_saving) ? _submit : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: PosColors.espresso,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: _saving
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.save_outlined, size: 16),
                      label: Text(_saving ? 'Menyimpan...' : 'Simpan Hak Akses'),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

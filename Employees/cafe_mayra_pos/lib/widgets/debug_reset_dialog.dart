import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';

typedef DebugResetExecutor = Future<DebugResetResult> Function({
  required bool clearOrders,
  required bool clearUsers,
  required bool resetCustomerDisplay,
  required bool resetInventory,
  required bool resetMenus,
  required bool resetSettings,
});

class DebugResetDialog extends StatefulWidget {
  const DebugResetDialog({
    super.key,
    required this.canResetCatalog,
    this.canResetUsers = false,
    required this.onConfirmReset,
    this.onOpenSecondDisplay,
    this.onSeedSampleOrders,
    this.onSeedSampleCustomers,
    this.onSeedSampleInventory,
    this.onSeedSampleMenus,
    this.onSeedAddonGroups,
    this.onSeedIntegratedStockAndMenus,
    this.onClearCustomerUsers,
  });

  final bool canResetCatalog;
  final bool canResetUsers;
  final DebugResetExecutor onConfirmReset;
  final VoidCallback? onOpenSecondDisplay;
  final Future<int> Function()? onSeedSampleOrders;
  final Future<int> Function()? onSeedSampleCustomers;
  final Future<int> Function()? onSeedSampleInventory;
  final Future<int> Function()? onSeedSampleMenus;
  final Future<int> Function()? onSeedAddonGroups;
  final Future<({int inventoryCount, int menuCount, int addonGroupCount})>
      Function()? onSeedIntegratedStockAndMenus;
  final Future<int> Function()? onClearCustomerUsers;

  @override
  State<DebugResetDialog> createState() => _DebugResetDialogState();
}

class _DebugResetDialogState extends State<DebugResetDialog> {
  bool _running = false;
  String? _activeActionKey;
  String? _error;

  Future<void> _runGenerator<T>({
    required String actionKey,
    required String actionLabel,
    required Future<T> Function() runner,
    required String Function(T result) successMessage,
  }) async {
    if (_running) return;
    setState(() {
      _running = true;
      _activeActionKey = actionKey;
      _error = null;
    });
    try {
      final result = await runner();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.pop(context);
      messenger?.showSnackBar(
        SnackBar(
          backgroundColor: PosColors.sage,
          content: Text(successMessage(result)),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _running = false;
        _activeActionKey = null;
        _error = 'Gagal menjalankan $actionLabel: $e';
      });
    }
  }

  Future<void> _runReset({
    required String actionKey,
    required String actionLabel,
    bool clearOrders = false,
    bool clearUsers = false,
    bool resetCustomerDisplay = false,
    bool resetInventory = false,
    bool resetMenus = false,
    bool resetSettings = false,
  }) async {
    if (_running) return;
    setState(() {
      _running = true;
      _activeActionKey = actionKey;
      _error = null;
    });
    try {
      final result = await widget.onConfirmReset(
        clearOrders: clearOrders,
        clearUsers: widget.canResetUsers && clearUsers,
        resetCustomerDisplay: resetCustomerDisplay,
        resetInventory: widget.canResetCatalog && resetInventory,
        resetMenus: widget.canResetCatalog && resetMenus,
        resetSettings: widget.canResetCatalog && resetSettings,
      );
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _running = false;
        _activeActionKey = null;
        _error = 'Gagal menjalankan $actionLabel: $e';
      });
    }
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
          color: PosColors.mutedText,
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required String actionKey,
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    bool isDanger = false,
    bool isSoftCream = false,
  }) {
    final isBusy = _running && _activeActionKey == actionKey;
    final fg = isDanger ? PosColors.danger : PosColors.espresso;
    final iconColor = isDanger ? PosColors.danger : PosColors.caramel;
    final borderColor = isDanger
        ? PosColors.danger.withValues(alpha: 0.4)
        : PosColors.border;
    final bgColor = isDanger
        ? PosColors.danger.withValues(alpha: 0.05)
        : (isSoftCream ? PosColors.softCream : null);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OutlinedButton.icon(
        onPressed: _running ? null : onPressed,
        style: OutlinedButton.styleFrom(
          alignment: Alignment.centerLeft,
          foregroundColor: fg,
          side: BorderSide(color: borderColor),
          backgroundColor: bgColor,
          minimumSize: const Size.fromHeight(42),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        icon: isBusy
            ? SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: iconColor,
                ),
              )
            : Icon(icon, size: 18, color: iconColor),
        label: Text(
          isBusy ? 'Memproses...' : label,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasGenerators = widget.onSeedSampleOrders != null ||
        widget.onSeedSampleCustomers != null ||
        widget.onSeedSampleInventory != null ||
        widget.onSeedSampleMenus != null ||
        widget.onSeedAddonGroups != null ||
        widget.onSeedIntegratedStockAndMenus != null;

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.bug_report_outlined, color: PosColors.caramel),
          SizedBox(width: 8),
          Expanded(child: Text('Debug')),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSectionTitle('LAYAR KE-2 KASIR'),
                if (widget.onOpenSecondDisplay != null)
                  _buildActionButton(
                    actionKey: 'open_display',
                    icon: Icons.desktop_windows_outlined,
                    label: 'Tampilkan Monitor ke-2',
                    isSoftCream: true,
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onOpenSecondDisplay!();
                    },
                  ),
                _buildActionButton(
                  actionKey: 'reset_display',
                  icon: Icons.monitor_heart_outlined,
                  label: 'Reset Monitor ke-2 (Customer Display)',
                  isDanger: true,
                  onPressed: () => _runReset(
                    actionKey: 'reset_display',
                    actionLabel: 'Reset Monitor ke-2',
                    resetCustomerDisplay: true,
                  ),
                ),
                if (hasGenerators) ...[
                  const Divider(),
                  _buildSectionTitle('GENERATOR DATA CONTOH'),
                  if (widget.onSeedIntegratedStockAndMenus != null)
                    _buildActionButton(
                      actionKey: 'integrated_catalog',
                      icon: Icons.layers_outlined,
                      isSoftCream: true,
                      label:
                          'Generate Paket Lengkap (Stok, Kemasan, Add-On & Produk)',
                      onPressed: () => _runGenerator<
                          ({
                            int inventoryCount,
                            int menuCount,
                            int addonGroupCount,
                          })>(
                        actionKey: 'integrated_catalog',
                        actionLabel:
                            'Generate Paket Lengkap (Stok, Kemasan, Add-On & Produk)',
                        runner: widget.onSeedIntegratedStockAndMenus!,
                        successMessage: (res) =>
                            '${res.inventoryCount} stok bahan/kemasan, ${res.addonGroupCount} template add-on, & ${res.menuCount} produk terintegrasi berhasil dibuat (termasuk bundling, stok habis & tanpa resep).',
                      ),
                    ),
                  if (widget.onSeedAddonGroups != null)
                    _buildActionButton(
                      actionKey: 'addon_groups',
                      icon: Icons.tune_rounded,
                      label: 'Generate Template Add-On (Gula, Es, Topping)',
                      onPressed: () => _runGenerator(
                        actionKey: 'addon_groups',
                        actionLabel:
                            'Generate Template Add-On (Gula, Es, Topping)',
                        runner: widget.onSeedAddonGroups!,
                        successMessage: (c) =>
                            '$c template grup add-on berbasis bahan baku berhasil dibuat.',
                      ),
                    ),
                  if (widget.onSeedSampleOrders != null)
                    _buildActionButton(
                      actionKey: 'orders',
                      icon: Icons.playlist_add_check_rounded,
                      label: 'Generate 100 Transaksi Contoh',
                      onPressed: () => _runGenerator(
                        actionKey: 'orders',
                        actionLabel: 'Generate 100 Transaksi Contoh',
                        runner: widget.onSeedSampleOrders!,
                        successMessage: (c) =>
                            '$c data transaksi contoh berhasil ditambahkan.',
                      ),
                    ),
                  if (widget.onSeedSampleCustomers != null)
                    _buildActionButton(
                      actionKey: 'customers',
                      icon: Icons.group_add_outlined,
                      label: 'Generate 100 Akun Customer',
                      onPressed: () => _runGenerator(
                        actionKey: 'customers',
                        actionLabel: 'Generate 100 Akun Customer',
                        runner: widget.onSeedSampleCustomers!,
                        successMessage: (c) =>
                            '$c akun customer contoh berhasil dibuat.',
                      ),
                    ),
                  if (widget.onSeedSampleInventory != null)
                    _buildActionButton(
                      actionKey: 'inventory',
                      icon: Icons.inventory_2_outlined,
                      label: 'Generate Bahan Baku',
                      onPressed: () => _runGenerator(
                        actionKey: 'inventory',
                        actionLabel: 'Generate Bahan Baku',
                        runner: widget.onSeedSampleInventory!,
                        successMessage: (c) =>
                            '$c bahan baku contoh berhasil ditambahkan.',
                      ),
                    ),
                  if (widget.onSeedSampleMenus != null)
                    _buildActionButton(
                      actionKey: 'menus',
                      icon: Icons.restaurant_menu_outlined,
                      label: 'Generate Produk / Menu',
                      onPressed: () => _runGenerator(
                        actionKey: 'menus',
                        actionLabel: 'Generate Produk / Menu',
                        runner: widget.onSeedSampleMenus!,
                        successMessage: (c) =>
                            '$c produk menu contoh berhasil ditambahkan.',
                      ),
                    ),
                ],
                const Divider(),
                _buildSectionTitle('HAPUS / RESET DATA'),
                _buildActionButton(
                  actionKey: 'clear_orders',
                  icon: Icons.receipt_long_outlined,
                  label: 'Hapus Semua Pesanan & Antrean Barista',
                  isDanger: true,
                  onPressed: () => _runReset(
                    actionKey: 'clear_orders',
                    actionLabel: 'Hapus Semua Pesanan',
                    clearOrders: true,
                  ),
                ),
                if (widget.canResetCatalog) ...[
                  _buildActionButton(
                    actionKey: 'clear_inventory',
                    icon: Icons.delete_outline_rounded,
                    label: 'Hapus Semua Stok Bahan Baku',
                    isDanger: true,
                    onPressed: () => _runReset(
                      actionKey: 'clear_inventory',
                      actionLabel: 'Hapus Semua Stok Bahan Baku',
                      resetInventory: true,
                    ),
                  ),
                  _buildActionButton(
                    actionKey: 'clear_menus',
                    icon: Icons.no_food_outlined,
                    label: 'Hapus Semua Katalog Menu',
                    isDanger: true,
                    onPressed: () => _runReset(
                      actionKey: 'clear_menus',
                      actionLabel: 'Hapus Semua Katalog Menu',
                      resetMenus: true,
                    ),
                  ),
                  _buildActionButton(
                    actionKey: 'reset_settings',
                    icon: Icons.settings_backup_restore_rounded,
                    label: 'Reset Pengaturan Kafe',
                    isDanger: true,
                    onPressed: () => _runReset(
                      actionKey: 'reset_settings',
                      actionLabel: 'Reset Pengaturan Kafe',
                      resetSettings: true,
                    ),
                  ),
                ],
                if (widget.canResetUsers || widget.onClearCustomerUsers != null)
                  _buildActionButton(
                    actionKey: 'clear_users',
                    icon: Icons.person_remove_outlined,
                    label: 'Hapus Semua Data Users (Customer)',
                    isDanger: true,
                    onPressed: () {
                      if (widget.onClearCustomerUsers != null) {
                        _runGenerator(
                          actionKey: 'clear_users',
                          actionLabel: 'Hapus Semua Data Users (Customer)',
                          runner: widget.onClearCustomerUsers!,
                          successMessage: (c) => c == 0
                              ? 'Tidak ada data user customer di Firestore untuk dihapus.'
                              : '$c profil customer Firestore dihapus (Staff aman). Akun Firebase Auth dikelola di Firebase Console.',
                        );
                      } else {
                        _runReset(
                          actionKey: 'clear_users',
                          actionLabel: 'Hapus Semua Data Users (Customer)',
                          clearUsers: true,
                        );
                      }
                    },
                  ),
                const SizedBox(height: 4),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: PosColors.danger,
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _running
                      ? null
                      : () => _runReset(
                            actionKey: 'reset_all',
                            actionLabel: 'Hapus Semua Data Sekaligus',
                            clearOrders: true,
                            clearUsers: widget.canResetUsers,
                            resetCustomerDisplay: true,
                            resetInventory: widget.canResetCatalog,
                            resetMenus: widget.canResetCatalog,
                            resetSettings: widget.canResetCatalog,
                          ),
                  icon: _running && _activeActionKey == 'reset_all'
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.delete_sweep_rounded, size: 18),
                  label: Text(
                    _running && _activeActionKey == 'reset_all'
                        ? 'Menghapus Semua Data...'
                        : 'Hapus Semua Data Sekaligus',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: PosColors.danger,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _running ? null : () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
      ],
    );
  }
}

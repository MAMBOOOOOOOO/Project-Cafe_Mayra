import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/customer_theme.dart';

/// Mengembalikan cabang aktif dari pengaturan kafe sesuai [selectedBranchId].
CafeBranch resolveActiveCafeBranch(
  CafeSettings settings,
  String? selectedBranchId,
) {
  final branches = settings.resolveBranches();
  if (selectedBranchId != null) {
    for (final b in branches) {
      if (b.branchId == selectedBranchId) return b;
    }
  }
  for (final b in branches) {
    if (b.isOpen) return b;
  }
  return branches.first;
}

/// Mengembalikan label cabang untuk dropdown navbar Desktop agar tidak
/// mengulang nama brand (mis. `Cafe Mayra | Cabang Utama`).
String displayBranchDropdownLabel(CafeBranch branch, CafeSettings settings) {
  final branchName = branch.nama.trim();
  final cafeName = settings.namaKafe.trim();
  if (branchName.isEmpty ||
      (cafeName.isNotEmpty &&
          branchName.toLowerCase() == cafeName.toLowerCase())) {
    return 'Cabang Utama';
  }
  return branchName;
}

/// Delegate header sticky agar kartu pemilihan cabang menempel di atas saat di-scroll.
class PinnedBranchHeaderDelegate extends SliverPersistentHeaderDelegate {
  const PinnedBranchHeaderDelegate({
    this.height = 58,
    required this.child,
  });

  final double height;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return SizedBox.expand(child: child);
  }

  @override
  bool shouldRebuild(covariant PinnedBranchHeaderDelegate oldDelegate) =>
      oldDelegate.height != height || oldDelegate.child != child;
}

/// Kartu pemilihan cabang ringkas (48px) dengan indikator status buka/tutup
/// dan tombol akses Keranjang di sebelah kanan.
class PinnedBranchSelectorBar extends StatelessWidget {
  const PinnedBranchSelectorBar({
    super.key,
    required this.branch,
    required this.user,
    this.activeOrderCount = 0,
    this.cartCount = 0,
    required this.onTapBranch,
    this.onTapOrders,
    this.onTapCart,
  });

  final CafeBranch branch;
  final AppUser? user;
  final int activeOrderCount;
  final int cartCount;
  final VoidCallback onTapBranch;
  final VoidCallback? onTapOrders;
  final VoidCallback? onTapCart;

  @override
  Widget build(BuildContext context) {
    final addressText = branch.alamat.trim().isNotEmpty
        ? branch.alamat.trim()
        : 'Pesan cepat tanpa antre, ambil di counter';
    final isOpen = branch.isOpen;

    return ColoredBox(
      color: CustomerColors.cream,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Container(
          height: 46,
          decoration: BoxDecoration(
            color: CustomerColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: CustomerColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: onTapBranch,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 4, 8, 4),
                    child: Row(
                      children: [
                        const CafeMayraLogo.customer(size: 30),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      branch.nama,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        height: 1.15,
                                        fontWeight: FontWeight.w700,
                                        color: CustomerColors.espresso,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isOpen
                                          ? CustomerColors.sage
                                          : CustomerColors.danger,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    isOpen ? 'Buka' : 'Tutup',
                                    style: TextStyle(
                                      fontSize: 11,
                                      height: 1.15,
                                      fontWeight: FontWeight.w700,
                                      color: isOpen
                                          ? CustomerColors.sage
                                          : CustomerColors.danger,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 1),
                              Text(
                                addressText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  height: 1.15,
                                  color: CustomerColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(
                            color: CustomerColors.softLatte,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 16,
                            color: CustomerColors.espresso,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              InkWell(
                key: const ValueKey('mobile_branch_cart_btn'),
                onTap: onTapCart ??
                    (user != null && onTapOrders != null
                        ? onTapOrders
                        : onTapBranch),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: cartCount > 0
                        ? CustomerColors.caramel.withValues(alpha: 0.14)
                        : CustomerColors.activePill,
                    border: const Border(
                      left: BorderSide(color: CustomerColors.border),
                    ),
                  ),
                  child: Center(
                    child: onTapCart != null
                        ? Badge(
                            isLabelVisible: cartCount > 0,
                            label: Text('$cartCount'),
                            backgroundColor: CustomerColors.caramel,
                            child: Icon(
                              cartCount > 0
                                  ? Icons.shopping_bag_rounded
                                  : Icons.shopping_bag_outlined,
                              size: 20,
                              color: CustomerColors.caramel,
                            ),
                          )
                        : const Icon(
                            Icons.storefront_rounded,
                            size: 20,
                            color: CustomerColors.caramel,
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Membuka bottom sheet (mobile) atau dialog terpusat (desktop) daftar cabang resmi Cafe Mayra.
Future<void> showBranchPickerSheet({
  required BuildContext context,
  required CafeSettings settings,
  required String? selectedBranchId,
  required ValueChanged<String> onSelectBranch,
  String primaryActionLabel = 'Lihat Semua Menu',
  VoidCallback? onPrimaryAction,
}) async {
  var currentId = selectedBranchId;
  final isDesktopDialog = MediaQuery.sizeOf(context).width >= 960;

  Widget buildPickerBody(BuildContext ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final branches = settings.resolveBranches();
          final activeBranch = resolveActiveCafeBranch(settings, currentId);
          return SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isDesktopDialog ? 540 : double.infinity,
                maxHeight: MediaQuery.of(ctx).size.height *
                    (isDesktopDialog ? 0.80 : 0.85),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: CustomerColors.activePill,
                          child: Icon(
                            Icons.storefront_rounded,
                            color: CustomerColors.caramel,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pilih Cabang',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: CustomerColors.espresso,
                                ),
                              ),
                              Text(
                                'Cabang resmi perusahaan Cafe Mayra',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: CustomerColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: CustomerColors.activePill,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: CustomerColors.border),
                          ),
                          child: Text(
                            '${branches.length} Cabang',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: CustomerColors.espresso,
                            ),
                          ),
                        ),
                        if (isDesktopDialog) ...[
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'Tutup',
                            onPressed: () => Navigator.pop(ctx),
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close_rounded, size: 20),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: branches.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final branch = branches[idx];
                          final selected =
                              branch.branchId == activeBranch.branchId;
                          return Material(
                            color: selected
                                ? CustomerColors.activePill
                                : CustomerColors.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: selected
                                    ? CustomerColors.caramel
                                    : CustomerColors.border,
                                width: selected ? 1.5 : 1,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () {
                                currentId = branch.branchId;
                                onSelectBranch(branch.branchId);
                                setSheetState(() {});
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Icon(
                                        selected
                                            ? Icons.radio_button_checked_rounded
                                            : Icons
                                                .radio_button_unchecked_rounded,
                                        size: 20,
                                        color: selected
                                            ? CustomerColors.caramel
                                            : CustomerColors.mutedText,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  branch.nama,
                                                  style: const TextStyle(
                                                    fontSize: 14.5,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        CustomerColors.espresso,
                                                  ),
                                                ),
                                              ),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: (branch.isOpen
                                                          ? CustomerColors.sage
                                                          : CustomerColors
                                                              .danger)
                                                      .withValues(alpha: 0.14),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  branch.isOpen
                                                      ? 'Buka'
                                                      : 'Tutup',
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: branch.isOpen
                                                        ? CustomerColors.sage
                                                        : CustomerColors.danger,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (branch.alamat.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              branch.alamat,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: CustomerColors.mutedText,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 3),
                                          Text(
                                            [
                                              if (branch
                                                  .jamOperasional.isNotEmpty)
                                                branch.jamOperasional,
                                              if (branch.telepon.isNotEmpty)
                                                'Telp: ${branch.telepon}',
                                            ].join(' • '),
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: CustomerColors.mutedText,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        onPrimaryAction?.call();
                      },
                      child: Text(primaryActionLabel),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );

  if (isDesktopDialog) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: CustomerColors.surface,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: CustomerColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: buildPickerBody(ctx),
      ),
    );
    return;
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: CustomerColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: buildPickerBody,
  );
}

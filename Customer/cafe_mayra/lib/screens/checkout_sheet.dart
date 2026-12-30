import 'dart:convert';
import 'dart:typed_data';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../state/cart_controller.dart';
import '../theme/customer_theme.dart';

class CheckoutSheet extends StatefulWidget {
  const CheckoutSheet({
    super.key,
    required this.user,
    required this.cart,
    required this.orderRepo,
    required this.settings,
    required this.menuCatalog,
    this.inventory = const [],
    this.selectedBranchId,
  });

  final AppUser user;
  final CartController cart;
  final OrderRepository orderRepo;
  final CafeSettings settings;
  final List<MenuItemModel> menuCatalog;
  final List<InventoryItem> inventory;
  final String? selectedBranchId;

  @override
  State<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<CheckoutSheet> {
  late final TextEditingController _noteCtrl;
  bool _payWithQris = true;
  bool _submitting = false;

  CafeBranch get _activeBranch =>
      widget.settings.resolveBranchById(widget.selectedBranchId);

  int? _maxQtyForCartItem(
    OrderItem item,
    Map<String, MenuItemModel> menuById,
    Map<String, InventoryItem> invById,
  ) {
    if (widget.inventory.isEmpty) return null;
    final menu = menuById[item.menuId];
    if (menu == null) return null;
    return menu.maxServingsForSelection(
      inventory: widget.inventory,
      inventoryById: invById,
      serviceType: widget.cart.serviceType,
      variantName: item.cupSize,
      selectedAddons: item.selectedAddons,
      addonGroups: widget.settings.addonGroups,
    );
  }

  String? _stockIssueForCart(
    Map<String, MenuItemModel> menuById,
    Map<String, InventoryItem> invById,
  ) {
    if (widget.inventory.isEmpty) return null;
    for (final item in widget.cart.items) {
      final maxQty = _maxQtyForCartItem(item, menuById, invById);
      if (maxQty != null && maxQty <= 0) {
        return '${item.namaMenu} tidak tersedia untuk ${widget.cart.serviceType.label} (stok bahan/kemasan habis).';
      }
      if (maxQty != null && item.qty > maxQty) {
        return 'Jumlah ${item.namaMenu} (${item.qty}) melebihi stok tersisa ($maxQty porsi).';
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _noteCtrl = TextEditingController(text: widget.cart.orderNote);
    _payWithQris = widget.settings.qrisEnabled;
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitOrder() async {
    if (_submitting || widget.cart.isEmpty) return;

    final messenger = ScaffoldMessenger.of(context);
    final branch = _activeBranch;
    if (!branch.isOpen) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Cabang ${branch.nama} sedang tutup saat ini.'),
        ),
      );
      return;
    }
    if (widget.inventory.isNotEmpty) {
      final menuById = {for (final m in widget.menuCatalog) m.menuId: m};
      final invById = InventoryItem.buildLookupMap(widget.inventory);
      final stockIssue = _stockIssueForCart(menuById, invById);
      if (stockIssue != null) {
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: CustomerColors.danger,
            content: Text(stockIssue),
          ),
        );
        return;
      }
    }
    final totals = OrderCalculator.calculateTotals(
      items: widget.cart.items,
      settings: widget.settings,
    );

    setState(() => _submitting = true);
    try {
      // Anti-spam check for "Bayar di Kasir" (unpaid cash orders):
      // 1) Max 1 active unpaid cash order per customer account.
      // 2) 3-minute cooldown after a recently canceled/voided unpaid order.
      if (!_payWithQris) {
        final eligibility =
            await widget.orderRepo.checkCashAtCashierEligibility(
          widget.user.uid,
        );
        if (!mounted) return;
        if (!eligibility.isAllowed) {
          final String msg;
          if (eligibility.activeUnpaidOrder != null) {
            msg =
                'Anda masih memiliki pesanan Bayar di Kasir yang belum dibayar (${eligibility.activeUnpaidOrder!.orderNumber}). Selesaikan pembayaran di kasir terlebih dahulu atau gunakan QRIS.';
          } else {
            final mins = (eligibility.cooldownSecondsRemaining / 60).ceil();
            msg =
                'Pesanan Bayar di Kasir sebelumnya baru saja dibatalkan. Tunggu sekitar $mins menit lagi atau bayar langsung via QRIS.';
          }
          messenger.showSnackBar(
            SnackBar(
              backgroundColor: CustomerColors.danger,
              duration: const Duration(seconds: 5),
              content: Text(msg),
            ),
          );
          return;
        }
      }

      final orderNumber = await widget.orderRepo.generateNextOrderNumber();
      if (!mounted) return;

      if (_payWithQris) {
        final paid = await _showQrisDialog(orderNumber, totals.totalHarga);
        if (!mounted || paid != true) return;
      }

      final order = OrderModel(
        orderId: '',
        orderNumber: orderNumber,
        customerId: widget.user.uid,
        customerName: widget.user.nama,
        kasirId: '',
        branchId: branch.branchId,
        tipeOrder: OrderType.appAndroid,
        tipeLayanan: widget.cart.serviceType,
        items: widget.cart.items,
        subtotal: totals.subtotal,
        diskon: totals.diskon,
        pajak: totals.pajak,
        biayaLayanan: totals.biayaLayanan,
        totalHarga: totals.totalHarga,
        metodeBayar: _payWithQris ? PaymentMethod.qris : PaymentMethod.tunai,
        uangDiterima: _payWithQris ? totals.totalHarga : 0,
        kembalian: 0,
        statusBayar:
            _payWithQris ? PaymentStatus.lunas : PaymentStatus.belumBayar,
        statusPesanan: OrderStatus.menunggu,
        catatan: _noteCtrl.text.trim(),
        inventoryDeducted: false,
        createdAt: DateTime.now(),
      );

      final savedOrder = await widget.orderRepo.createOrder(
        order,
        menuCatalog: widget.menuCatalog,
        settings: widget.settings,
        deductInventory: false,
      );
      widget.cart.clear();
      if (!mounted) return;
      Navigator.pop(context, savedOrder);
      if (!_payWithQris) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Pesanan $orderNumber dibuat! Silakan lakukan pembayaran di kasir.',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Gagal mengirim pesanan: $e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<bool?> _showQrisDialog(String orderNumber, double totalHarga) {
    final payload = OrderCalculator.buildQrisPayload(
      merchantId: widget.settings.qrisMerchantId,
      orderNumber: orderNumber,
      totalHarga: totalHarga,
    );
    Uint8List? customQrisBytes;
    if (widget.settings.qrisImageBase64.isNotEmpty) {
      try {
        customQrisBytes = base64Decode(widget.settings.qrisImageBase64);
      } catch (_) {}
    }

    Widget buildQrFallback() {
      return SizedBox(
        width: 190,
        height: 190,
        child: QrImageView(
          data: payload,
          version: QrVersions.auto,
          size: 190,
          backgroundColor: Colors.white,
        ),
      );
    }

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Pembayaran QRIS Dinamis'),
        content: SizedBox(
          width: 280,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.settings.namaKafe,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  CurrencyFormatter.formatIdr(totalHarga),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: CustomerColors.caramel,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: CustomerColors.border),
                  ),
                  child: customQrisBytes != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(
                            customQrisBytes,
                            width: 190,
                            height: 210,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => buildQrFallback(),
                          ),
                        )
                      : buildQrFallback(),
                ),
                const SizedBox(height: 10),
                Text(
                  'Ref: $orderNumber',
                  style: const TextStyle(
                    fontSize: 12,
                    color: CustomerColors.mutedText,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Scan QRIS menggunakan e-wallet/m-banking Anda, lalu klik verifikasi.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Verifikasi Pembayaran'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.88,
      maxChildSize: 0.95,
      minChildSize: 0.6,
      builder: (context, scrollController) {
        return ListenableBuilder(
          listenable: widget.cart,
          builder: (context, _) {
            final branch = _activeBranch;
            final menuById = {for (final m in widget.menuCatalog) m.menuId: m};
            final invById = InventoryItem.buildLookupMap(widget.inventory);
            final stockIssue = _stockIssueForCart(menuById, invById);
            final totals = OrderCalculator.calculateTotals(
              items: widget.cart.items,
              settings: widget.settings,
            );

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Keranjang & Checkout',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: CustomerColors.espresso,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: widget.cart.isEmpty
                      ? const Center(child: Text('Keranjang kosong'))
                      : ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.all(16),
                          children: [
                            ...List.generate(widget.cart.items.length, (i) {
                              final item = widget.cart.items[i];
                              final maxQty = _maxQtyForCartItem(
                                item,
                                menuById,
                                invById,
                              );
                              final canIncrement =
                                  maxQty == null || item.qty < maxQty;
                              return Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.namaMenu,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              item.customizationSummary,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: CustomerColors.mutedText,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              CurrencyFormatter.formatIdr(
                                                  item.subtotal),
                                              style: const TextStyle(
                                                color: CustomerColors.caramel,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        onPressed: () =>
                                            widget.cart.decrementAt(i),
                                        icon: const Icon(
                                            Icons.remove_circle_outline),
                                      ),
                                      Text(
                                        '${item.qty}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700),
                                      ),
                                      IconButton(
                                        onPressed: canIncrement
                                            ? () => widget.cart.incrementAt(i)
                                            : null,
                                        icon: const Icon(
                                            Icons.add_circle_outline),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                            if (stockIssue != null) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: CustomerColors.danger
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: CustomerColors.danger
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.warning_amber_rounded,
                                      size: 18,
                                      color: CustomerColors.danger,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        stockIssue,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: CustomerColors.danger,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            const Text(
                              'Tipe Layanan',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            SegmentedButton<ServiceType>(
                              showSelectedIcon: false,
                              segments: const [
                                ButtonSegment(
                                  value: ServiceType.dineIn,
                                  icon: Icon(Icons.table_restaurant_outlined),
                                  label: Text('Dine-In'),
                                ),
                                ButtonSegment(
                                  value: ServiceType.takeaway,
                                  icon: Icon(Icons.takeout_dining_outlined),
                                  label: Text('Takeaway'),
                                ),
                              ],
                              selected: {widget.cart.serviceType},
                              onSelectionChanged: (v) {
                                widget.cart.setServiceType(v.first);
                              },
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _noteCtrl,
                              inputFormatters: InputValidators.maxLength(160),
                              onChanged: widget.cart.setOrderNote,
                              decoration: const InputDecoration(
                                labelText: 'Catatan Pesanan (opsional)',
                                prefixIcon: Icon(Icons.note_alt_outlined),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: CustomerColors.activePill,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: CustomerColors.border),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.storefront_rounded,
                                    size: 18,
                                    color: CustomerColors.caramel,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Outlet Pesanan: ${branch.nama}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: CustomerColors.espresso,
                                      ),
                                    ),
                                  ),
                                  if (!branch.isOpen)
                                    const Text(
                                      'TUTUP',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: CustomerColors.danger,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'Metode Pembayaran',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            RadioGroup<bool>(
                              groupValue: _payWithQris,
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _payWithQris = v);
                                }
                              },
                              child: Column(
                                children: [
                                  if (widget.settings.qrisEnabled)
                                    const RadioListTile<bool>(
                                      value: true,
                                      title: Text('QRIS Langsung di Aplikasi'),
                                      subtitle: Text(
                                        'Terverifikasi otomatis & langsung diproses Barista',
                                      ),
                                    ),
                                  const RadioListTile<bool>(
                                    value: false,
                                    title: Text('Bayar di Kasir'),
                                    subtitle: Text(
                                      'Maks. 1 pesanan aktif belum dibayar • harap segera bayar di kasir dalam 15 menit',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  children: [
                                    _summaryRow(
                                      'Subtotal',
                                      CurrencyFormatter.formatIdr(
                                          totals.subtotal),
                                    ),
                                    if (totals.diskon > 0)
                                      _summaryRow(
                                        'Diskon',
                                        '-${CurrencyFormatter.formatIdr(totals.diskon)}',
                                      ),
                                    if (totals.pajak > 0)
                                      _summaryRow(
                                        'Pajak (${widget.settings.pajakPersen.toStringAsFixed(0)}%)',
                                        CurrencyFormatter.formatIdr(
                                            totals.pajak),
                                      ),
                                    if (totals.biayaLayanan > 0)
                                      _summaryRow(
                                        'Biaya Layanan (${widget.settings.servicePersen.toStringAsFixed(0)}%)',
                                        CurrencyFormatter.formatIdr(
                                            totals.biayaLayanan),
                                      ),
                                    const Divider(),
                                    _summaryRow(
                                      'Total Bayar',
                                      CurrencyFormatter.formatIdr(
                                          totals.totalHarga),
                                      bold: true,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
                if (!widget.cart.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed:
                            _submitting || !branch.isOpen || stockIssue != null
                                ? null
                                : _submitOrder,
                        child: _submitting
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _payWithQris
                                    ? 'Bayar via QRIS • ${CurrencyFormatter.formatIdr(totals.totalHarga)}'
                                    : 'Kirim ke Kasir • ${CurrencyFormatter.formatIdr(totals.totalHarga)}',
                              ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _summaryRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              fontSize: bold ? 15 : 13,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              fontSize: bold ? 16 : 13,
              color: bold ? CustomerColors.caramel : CustomerColors.espresso,
            ),
          ),
        ],
      ),
    );
  }
}

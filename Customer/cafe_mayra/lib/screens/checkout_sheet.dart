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
    required this.promos,
    required this.settings,
    required this.menuCatalog,
  });

  final AppUser user;
  final CartController cart;
  final OrderRepository orderRepo;
  final List<PromoModel> promos;
  final CafeSettings settings;
  final List<MenuItemModel> menuCatalog;

  @override
  State<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<CheckoutSheet> {
  late final TextEditingController _noteCtrl;
  String? _selectedPromoId;
  bool _payWithQris = true;
  bool _submitting = false;

  PromoModel? get _selectedPromo {
    if (_selectedPromoId == null) return null;
    for (final p in widget.promos) {
      if (p.promoId == _selectedPromoId) return p;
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
    if (widget.cart.isEmpty) return;

    final appliedPromo = _selectedPromo;
    final promoDiscount =
        appliedPromo?.calculateDiscount(widget.cart.subtotal) ?? 0;
    final totals = OrderCalculator.calculateTotals(
      items: widget.cart.items,
      settings: widget.settings,
      diskon: promoDiscount,
    );
    final orderNumber = await widget.orderRepo.generateNextOrderNumber();
    if (!mounted) return;

    if (_payWithQris) {
      final paid = await _showQrisDialog(orderNumber, totals.totalHarga);
      if (paid != true) return;
    }

    setState(() => _submitting = true);
    try {
      final order = OrderModel(
        orderId: '',
        orderNumber: orderNumber,
        customerId: widget.user.uid,
        customerName: widget.user.nama,
        kasirId: '',
        shiftId: '',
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
        promoId: promoDiscount > 0 ? appliedPromo?.promoId : null,
        promoName: promoDiscount > 0 ? appliedPromo?.nama : null,
        catatan: _noteCtrl.text.trim(),
        createdAt: DateTime.now(),
      );

      await widget.orderRepo.createOrder(
        order,
        menuCatalog: widget.menuCatalog,
      );
      widget.cart.clear();
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _payWithQris
                ? 'Pembayaran QRIS berhasil! Pesanan $orderNumber diteruskan ke Barista.'
                : 'Pesanan $orderNumber dibuat! Silakan lakukan pembayaran di kasir.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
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
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Pembayaran QRIS Dinamis'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.settings.namaKafe,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              CurrencyFormatter.formatIdr(totalHarga),
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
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
              child: QrImageView(
                data: payload,
                size: 190,
                backgroundColor: Colors.white,
              ),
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
            final activePromo = _selectedPromo;
            final promoDiscount =
                activePromo?.calculateDiscount(widget.cart.subtotal) ?? 0;
            final totals = OrderCalculator.calculateTotals(
              items: widget.cart.items,
              settings: widget.settings,
              diskon: promoDiscount,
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
                            fontWeight: FontWeight.w800,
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
                                        onPressed: () =>
                                            widget.cart.incrementAt(i),
                                        icon: const Icon(
                                            Icons.add_circle_outline),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                            const SizedBox(height: 12),
                            const Text(
                              'Tipe Layanan',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            SegmentedButton<ServiceType>(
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
                              onChanged: widget.cart.setOrderNote,
                              decoration: const InputDecoration(
                                labelText: 'Catatan Pesanan (opsional)',
                                prefixIcon: Icon(Icons.note_alt_outlined),
                              ),
                            ),
                            if (widget.promos.isNotEmpty) ...[
                              const SizedBox(height: 14),
                              const Text(
                                'Promo Tersedia',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 8),
                              DropdownButtonFormField<String?>(
                                initialValue: activePromo?.promoId,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  prefixIcon: Icon(Icons.local_offer_outlined),
                                ),
                                items: [
                                  const DropdownMenuItem<String?>(
                                    value: null,
                                    child: Text('Tidak menggunakan promo'),
                                  ),
                                  ...widget.promos.map((p) {
                                    final eligible =
                                        p.isEligible(widget.cart.subtotal);
                                    return DropdownMenuItem<String?>(
                                      value: p.promoId,
                                      child: Text(
                                        eligible
                                            ? '${p.kode} • ${p.benefitSummary}'
                                            : '${p.kode} (Min. ${CurrencyFormatter.formatIdr(p.minBelanja)})',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    );
                                  }),
                                ],
                                onChanged: (v) =>
                                    setState(() => _selectedPromoId = v),
                              ),
                              if (activePromo != null &&
                                  !activePromo.isEligible(widget.cart.subtotal))
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    'Belanja minimal ${CurrencyFormatter.formatIdr(activePromo.minBelanja)} untuk memakai promo ${activePromo.kode}.',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: CustomerColors.amber,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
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
                                      'Bayar tunai / QRIS / debit langsung di counter kasir',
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
                                        'Promo (${activePromo?.kode ?? 'Promo'})',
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
                        onPressed: _submitting ? null : _submitOrder,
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
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              fontSize: bold ? 15 : 13,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              fontSize: bold ? 16 : 13,
              color: bold ? CustomerColors.caramel : CustomerColors.espresso,
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:convert';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../services/customer_receipt_pdf.dart';
import '../theme/customer_theme.dart';

class OrdersTab extends StatefulWidget {
  const OrdersTab({
    super.key,
    required this.orders,
    required this.settings,
    required this.isLoading,
  });

  final List<OrderModel> orders;
  final CafeSettings settings;
  final bool isLoading;

  @override
  State<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<OrdersTab> {
  static const int _historyBatch = 15;
  int _historyLimit = _historyBatch;
  int _lastHistoryCount = 0;
  final ScrollController _scrollCtrl = SmoothScrollController();

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    if (_historyLimit >= _lastHistoryCount) return;
    if (_scrollCtrl.position.extentAfter < 280) {
      setState(() => _historyLimit += _historyBatch);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading && widget.orders.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final activeOrders = widget.orders
        .where((o) =>
            o.statusBayar != PaymentStatus.voided &&
            o.statusPesanan != OrderStatus.selesai)
        .toList();
    final historyOrders = widget.orders
        .where((o) =>
            o.statusBayar == PaymentStatus.voided ||
            o.statusPesanan == OrderStatus.selesai)
        .toList();
    _lastHistoryCount = historyOrders.length;
    final displayedHistory = historyOrders.take(_historyLimit).toList();
    final hasMoreHistory = displayedHistory.length < historyOrders.length;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: ListView(
          controller: _scrollCtrl,
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Pesanan & Status Real-Time',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: CustomerColors.espresso,
              ),
            ),
            const SizedBox(height: 14),
            if (widget.orders.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'Belum ada pesanan. Yuk pilih menu favoritmu!',
                      style: TextStyle(color: CustomerColors.mutedText),
                    ),
                  ),
                ),
              ),
            if (activeOrders.isNotEmpty) ...[
              const Text(
                'Pesanan Aktif',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: CustomerColors.espresso,
                ),
              ),
              const SizedBox(height: 8),
              ...activeOrders.map((o) => _OrderCard(
                    order: o,
                    onTap: () => _showDigitalReceipt(context, o),
                  )),
              if (settings.receiptShowWifi &&
                  settings.receiptWifiName.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  settings.receiptWifiPassword.trim().isNotEmpty
                      ? 'Wi-Fi: ${settings.receiptWifiName.trim()} • Pass: ${settings.receiptWifiPassword.trim()}'
                      : 'Wi-Fi: ${settings.receiptWifiName.trim()}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: CustomerColors.espresso,
                  ),
                ),
              ],
              if (settings.receiptPromoText.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  settings.receiptPromoText.trim(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: CustomerColors.caramel,
                  ),
                ),
              ],
              if (settings.footerStruk.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  settings.footerStruk.trim(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: CustomerColors.mutedText,
                  ),
                ),
              ],
              const SizedBox(height: 16),
            ],
            if (historyOrders.isNotEmpty) ...[
              const Text(
                'Riwayat Pesanan',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: CustomerColors.espresso,
                ),
              ),
              const SizedBox(height: 8),
              ...displayedHistory.map((o) => _OrderCard(
                    order: o,
                    onTap: () => _showDigitalReceipt(context, o),
                  )),
              if (hasMoreHistory)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Center(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          setState(() => _historyLimit += _historyBatch),
                      icon: const Icon(Icons.expand_more_rounded),
                      label: Text(
                        'Muat riwayat lainnya (${displayedHistory.length}/${historyOrders.length})',
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  CafeSettings get settings => widget.settings;

  void _showDigitalReceipt(BuildContext context, OrderModel order) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CustomerColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Struk Digital',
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
              const Divider(),
              if (settings.printLogo &&
                  settings.receiptLogoBase64.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        base64Decode(settings.receiptLogoBase64.trim()),
                        height: 48,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              Text(
                settings.namaKafe,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (settings.receiptShowSlogan &&
                  settings.slogan.trim().isNotEmpty)
                Text(
                  settings.slogan.trim(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: CustomerColors.mutedText,
                  ),
                ),
              if (settings.receiptShowBranch || settings.receiptShowPhone)
                Text(
                  [
                    if (settings.receiptShowBranch &&
                        settings.alamat.trim().isNotEmpty)
                      settings.alamat.trim(),
                    if (settings.receiptShowPhone &&
                        settings.telepon.trim().isNotEmpty)
                      settings.telepon.trim(),
                  ].join(' • '),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: CustomerColors.mutedText,
                  ),
                ),
              if (settings.headerStruk.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    settings.headerStruk.trim(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: CustomerColors.espresso,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              _infoRow('No. Pesanan', order.orderNumber),
              if (settings.receiptShowBranch &&
                  (order.branchId.trim().isNotEmpty ||
                      settings.resolveBranches().length > 1))
                _infoRow(
                  'Cabang',
                  settings.resolveBranchById(order.branchId).nama,
                ),
              _infoRow('Waktu', DateFormatter.dateTime(order.createdAt)),
              _infoRow(
                'Layanan',
                order.tipeLayanan.label,
              ),
              _infoRow('Status Bayar', order.statusBayar.label),
              _infoRow('Status Pesanan', order.statusPesanan.label),
              const Divider(),
              ...order.items.map(
                (item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              '${item.qty}x ${item.namaMenu}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(CurrencyFormatter.formatIdr(item.subtotal)),
                        ],
                      ),
                      if (settings.receiptShowCustomizations)
                        Text(
                          item.customizationSummary,
                          style: const TextStyle(
                            fontSize: 12,
                            color: CustomerColors.mutedText,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const Divider(),
              _infoRow('Subtotal', CurrencyFormatter.formatIdr(order.subtotal)),
              if (order.diskon > 0)
                _infoRow(
                  order.promoName != null
                      ? 'Promo (${order.promoName})'
                      : 'Promo',
                  '-${CurrencyFormatter.formatIdr(order.diskon)}',
                ),
              if (order.pajak > 0)
                _infoRow('Pajak', CurrencyFormatter.formatIdr(order.pajak)),
              if (order.biayaLayanan > 0)
                _infoRow('Biaya Layanan',
                    CurrencyFormatter.formatIdr(order.biayaLayanan)),
              if (order.pembulatan != 0)
                _infoRow(
                  'Pembulatan Tunai',
                  '${order.pembulatan > 0 ? '+' : '-'}${CurrencyFormatter.formatIdr(order.pembulatan.abs())}',
                ),
              _infoRow(
                'Total Bayar',
                CurrencyFormatter.formatIdr(order.totalHarga),
                bold: true,
              ),
              if (order.metodeBayar == PaymentMethod.tunai &&
                  order.uangDiterima > 0) ...[
                _infoRow('Metode Bayar', order.metodeBayar.label),
                _infoRow(
                  'Uang Tunai',
                  CurrencyFormatter.formatIdr(order.uangDiterima),
                ),
                _infoRow(
                  'Kembalian',
                  CurrencyFormatter.formatIdr(order.kembalian),
                  bold: true,
                ),
              ],
              if (settings.receiptShowWifi &&
                  settings.receiptWifiName.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  settings.receiptWifiPassword.trim().isNotEmpty
                      ? 'Wi-Fi: ${settings.receiptWifiName.trim()} • Pass: ${settings.receiptWifiPassword.trim()}'
                      : 'Wi-Fi: ${settings.receiptWifiName.trim()}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: CustomerColors.espresso,
                  ),
                ),
              ],
              if (settings.receiptPromoText.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  settings.receiptPromoText.trim(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: CustomerColors.caramel,
                  ),
                ),
              ],
              if (settings.footerStruk.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  settings.footerStruk.trim(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: CustomerColors.mutedText,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () =>
                    CustomerReceiptPdf.printOrShareReceipt(order, settings),
                icon: const Icon(Icons.picture_as_pdf_rounded),
                label: const Text('Simpan / Cetak Struk Digital'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: bold ? CustomerColors.espresso : CustomerColors.mutedText,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: bold ? CustomerColors.caramel : CustomerColors.espresso,
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order, required this.onTap});

  final OrderModel order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isWaitingPay = order.statusBayar == PaymentStatus.belumBayar;
    final isVoid = order.statusBayar == PaymentStatus.voided;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      order.orderNumber,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: CustomerColors.espresso,
                      ),
                    ),
                  ),
                  _StatusBadge(order: order),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${DateFormatter.dateTime(order.createdAt)} • ${order.tipeLayanan.label}',
                style: const TextStyle(
                  fontSize: 12,
                  color: CustomerColors.mutedText,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                order.items
                    .map((e) => '${e.qty}x ${e.namaMenu}')
                    .join(', '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
              if (isWaitingPay) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: CustomerColors.amber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.point_of_sale,
                          color: CustomerColors.amber, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Tunjukkan kode ${order.orderNumber} ke kasir untuk menyelesaikan pembayaran.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: CustomerColors.espresso,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (!isVoid) ...[
                const SizedBox(height: 12),
                _OrderStepper(status: order.statusPesanan),
                if (order.totalItemsCount > 0) ...[
                  const SizedBox(height: 10),
                  _OrderPrepProgress(order: order),
                ],
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      CurrencyFormatter.formatIdr(order.totalHarga),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: CustomerColors.caramel,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Lihat Struk →',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: CustomerColors.espresso,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.order});

  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    Color color;
    String text;
    if (order.statusBayar == PaymentStatus.voided) {
      color = CustomerColors.danger;
      text = 'Dibatalkan (Void)';
    } else if (order.statusBayar == PaymentStatus.belumBayar) {
      color = CustomerColors.amber;
      text = 'Bayar di Kasir';
    } else if (order.statusPesanan == OrderStatus.selesai) {
      color = CustomerColors.sage;
      text = 'Siap Diambil';
    } else if (order.statusPesanan == OrderStatus.diproses) {
      color = CustomerColors.caramel;
      text = 'Sedang Diproses';
    } else {
      color = CustomerColors.espresso;
      text = 'Menunggu Barista';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _OrderStepper extends StatelessWidget {
  const _OrderStepper({required this.status});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final step = status == OrderStatus.menunggu
        ? 0
        : status == OrderStatus.diproses
            ? 1
            : 2;
    return LayoutBuilder(
      builder: (context, constraints) {
        final colWidth = constraints.maxWidth / 3;
        final lineWidth = (colWidth - 28).clamp(0.0, colWidth);
        return Stack(
          children: [
            if (lineWidth > 0) ...[
              Positioned(
                left: colWidth / 2 + 14,
                top: 8,
                width: lineWidth,
                height: 2,
                child: ColoredBox(
                  color: step >= 1
                      ? CustomerColors.caramel
                      : Colors.grey.shade300,
                ),
              ),
              Positioned(
                left: colWidth * 1.5 + 14,
                top: 8,
                width: lineWidth,
                height: 2,
                child: ColoredBox(
                  color: step >= 2
                      ? CustomerColors.caramel
                      : Colors.grey.shade300,
                ),
              ),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _stepDot('Menunggu', step >= 0)),
                Expanded(child: _stepDot('Diproses', step >= 1)),
                Expanded(
                  child: _stepDot(
                    'Siap Diambil',
                    step >= 2,
                    highlight: step == 2,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _stepDot(String label, bool active, {bool highlight = false}) {
    final color = highlight
        ? CustomerColors.sage
        : active
            ? CustomerColors.caramel
            : Colors.grey.shade400;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          active ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
          size: 18,
          color: color,
        ),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _OrderPrepProgress extends StatelessWidget {
  const _OrderPrepProgress({required this.order});

  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final pct = order.completionPercentage;
    final isComplete = order.isAllItemsPrepared;
    final accent = isComplete ? CustomerColors.sage : CustomerColors.caramel;

    final doneItems = order.items
        .where((i) =>
            order.statusPesanan == OrderStatus.selesai || i.clampedDoneQty > 0)
        .map((i) {
          final qty = order.statusPesanan == OrderStatus.selesai
              ? i.qty
              : i.clampedDoneQty;
          return '${qty}x ${i.namaMenu}';
        })
        .toList();

    final pendingItems = order.statusPesanan == OrderStatus.selesai
        ? const <String>[]
        : order.items
            .where((i) => i.remainingQty > 0)
            .map((i) => '${i.remainingQty}x ${i.namaMenu}')
            .toList();

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: CustomerColors.softLatte.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CustomerColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isComplete
                    ? Icons.check_circle_rounded
                    : Icons.coffee_maker_outlined,
                size: 15,
                color: accent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isComplete
                      ? 'Semua item siap ($pct%)'
                      : 'Progres Pembuatan (${order.completedUnitsCount}/${order.totalItemsCount} siap)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
              Text(
                '$pct%',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: order.completionProgress,
              minHeight: 6,
              backgroundColor: CustomerColors.border,
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
          ),
          if (doneItems.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Sudah dibuat: ${doneItems.join(', ')}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: CustomerColors.sage,
              ),
            ),
          ],
          if (pendingItems.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              'Belum dibuat: ${pendingItems.join(', ')}',
              style: const TextStyle(
                fontSize: 11.5,
                color: CustomerColors.mutedText,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

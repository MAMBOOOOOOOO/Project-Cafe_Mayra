import 'dart:convert';
import 'dart:math' as math;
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
  String? _selectedOrderKey;
  String _filter = 'semua'; // 'semua' | 'aktif' | 'selesai'
  final ScrollController _scrollCtrl = SmoothScrollController();

  String _orderKey(OrderModel o) =>
      o.orderId.trim().isNotEmpty ? o.orderId.trim() : o.orderNumber.trim();

  Widget _buildFilterTabs({
    required int activeCount,
    required int historyCount,
  }) {
    final options = [
      ('semua', 'Semua (${activeCount + historyCount})'),
      ('aktif', 'Aktif ($activeCount)'),
      ('selesai', 'Selesai ($historyCount)'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            ChoiceChip(
              key: ValueKey('orders_filter_${options[i].$1}'),
              label: Text(options[i].$2),
              selected: _filter == options[i].$1,
              onSelected: (_) => setState(() => _filter = options[i].$1),
              selectedColor: CustomerColors.espresso,
              backgroundColor: CustomerColors.surface,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _filter == options[i].$1
                    ? Colors.white
                    : CustomerColors.espresso,
              ),
              side: BorderSide(
                color: _filter == options[i].$1
                    ? CustomerColors.espresso
                    : CustomerColors.border,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              showCheckmark: false,
            ),
          ],
        ],
      ),
    );
  }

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
    final showActiveSection = _filter != 'selesai';
    final showHistorySection = _filter != 'aktif';
    final visibleActiveOrders =
        showActiveSection ? activeOrders : const <OrderModel>[];
    final visibleHistoryOrders =
        showHistorySection ? displayedHistory : const <OrderModel>[];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 960;
        if (isDesktop) {
          final allOrdered = [...visibleActiveOrders, ...visibleHistoryOrders];
          OrderModel? selectedOrder;
          if (allOrdered.isNotEmpty) {
            if (_selectedOrderKey != null) {
              for (final o in allOrdered) {
                if (_orderKey(o) == _selectedOrderKey) {
                  selectedOrder = o;
                  break;
                }
              }
            }
            selectedOrder ??= allOrdered.first;
          }

          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1360),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pesanan & Status Real-Time',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: CustomerColors.espresso,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Pilih pesanan di sebelah kiri untuk melihat struk digital dan mencetak bukti pembayaran.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: CustomerColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (widget.orders.isNotEmpty)
                          _buildFilterTabs(
                            activeCount: activeOrders.length,
                            historyCount: historyOrders.length,
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Expanded(
                      child: allOrdered.isEmpty
                          ? Center(
                              child: Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(32),
                                  child: Text(
                                    widget.orders.isEmpty
                                        ? 'Belum ada pesanan. Yuk pilih menu favoritmu!'
                                        : _filter == 'aktif'
                                            ? 'Tidak ada pesanan aktif saat ini.'
                                            : 'Belum ada pesanan selesai.',
                                    style: const TextStyle(
                                      color: CustomerColors.mutedText,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 6,
                                  child: ListView(
                                    controller: _scrollCtrl,
                                    padding: const EdgeInsets.only(
                                      right: 12,
                                      bottom: 16,
                                    ),
                                    children: [
                                      if (visibleActiveOrders.isNotEmpty) ...[
                                        const Text(
                                          'Pesanan Aktif',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: CustomerColors.espresso,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        ...visibleActiveOrders.map(
                                          (o) => _OrderCard(
                                            order: o,
                                            isDesktopSplit: true,
                                            selected: selectedOrder != null &&
                                                _orderKey(o) ==
                                                    _orderKey(selectedOrder),
                                            onTap: () => setState(
                                              () => _selectedOrderKey =
                                                  _orderKey(o),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                      ],
                                      if (visibleHistoryOrders.isNotEmpty) ...[
                                        const Text(
                                          'Riwayat Pesanan',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: CustomerColors.espresso,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        ...visibleHistoryOrders.map(
                                          (o) => _OrderCard(
                                            order: o,
                                            isDesktopSplit: true,
                                            selected: selectedOrder != null &&
                                                _orderKey(o) ==
                                                    _orderKey(selectedOrder),
                                            onTap: () => setState(
                                              () => _selectedOrderKey =
                                                  _orderKey(o),
                                            ),
                                          ),
                                        ),
                                        if (hasMoreHistory)
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(top: 6),
                                            child: Center(
                                              child: OutlinedButton.icon(
                                                onPressed: () => setState(
                                                  () => _historyLimit +=
                                                      _historyBatch,
                                                ),
                                                icon: const Icon(
                                                  Icons.expand_more_rounded,
                                                ),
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
                                const SizedBox(width: 12),
                                Expanded(
                                  flex: 5,
                                  child: Container(
                                    key: const ValueKey(
                                      'orders_desktop_receipt_panel',
                                    ),
                                    decoration: BoxDecoration(
                                      color: CustomerColors.surface,
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: CustomerColors.border,
                                      ),
                                    ),
                                    child: selectedOrder == null
                                        ? const SizedBox.shrink()
                                        : SingleChildScrollView(
                                            padding: const EdgeInsets.all(22),
                                            child: _buildDigitalReceiptContent(
                                              context,
                                              selectedOrder,
                                              showCloseButton: false,
                                            ),
                                          ),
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
        }

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: ListView(
              controller: _scrollCtrl,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 52),
              children: [
                const Text(
                  'Pesanan & Status Real-Time',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: CustomerColors.espresso,
                  ),
                ),
                if (widget.orders.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _buildFilterTabs(
                    activeCount: activeOrders.length,
                    historyCount: historyOrders.length,
                  ),
                ],
                const SizedBox(height: 14),
                if (visibleActiveOrders.isEmpty && visibleHistoryOrders.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          widget.orders.isEmpty
                              ? 'Belum ada pesanan. Yuk pilih menu favoritmu!'
                              : _filter == 'aktif'
                                  ? 'Tidak ada pesanan aktif saat ini.'
                                  : 'Belum ada pesanan selesai.',
                          style:
                              const TextStyle(color: CustomerColors.mutedText),
                        ),
                      ),
                    ),
                  ),
                if (visibleActiveOrders.isNotEmpty) ...[
                  const Text(
                    'Pesanan Aktif',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: CustomerColors.espresso,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...visibleActiveOrders.map((o) => _OrderCard(
                        order: o,
                        onTap: () => _showDigitalReceipt(context, o),
                      )),
                  const SizedBox(height: 16),
                ],
                if (visibleHistoryOrders.isNotEmpty) ...[
                  const Text(
                    'Riwayat Pesanan',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: CustomerColors.espresso,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...visibleHistoryOrders.map((o) => _OrderCard(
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
      },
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
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: _buildDigitalReceiptContent(
            ctx,
            order,
            showCloseButton: true,
          ),
        ),
      ),
    );
  }

  Widget _buildDigitalReceiptContent(
    BuildContext context,
    OrderModel order, {
    required bool showCloseButton,
  }) {
    return Column(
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
                  fontWeight: FontWeight.w700,
                  color: CustomerColors.espresso,
                ),
              ),
            ),
            if (showCloseButton)
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
          ],
        ),
        const Divider(),
        if (settings.printLogo && settings.receiptLogoBase64.trim().isNotEmpty)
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
            fontWeight: FontWeight.w700,
          ),
        ),
        if (settings.receiptShowSlogan && settings.slogan.trim().isNotEmpty)
          Text(
            settings.slogan.trim(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11.5,
              color: CustomerColors.mutedText,
            ),
          ),
        if (settings.receiptShowBranch || settings.receiptShowPhone)
          Builder(
            builder: (_) {
              final branch = settings.resolveBranchById(order.branchId);
              final branchAddr = branch.alamat.trim().isNotEmpty
                  ? branch.alamat.trim()
                  : settings.alamat.trim();
              final branchPhone = branch.telepon.trim().isNotEmpty
                  ? branch.telepon.trim()
                  : settings.telepon.trim();
              final parts = [
                if (settings.receiptShowBranch && branchAddr.isNotEmpty)
                  branchAddr,
                if (settings.receiptShowPhone && branchPhone.isNotEmpty)
                  branchPhone,
              ];
              if (parts.isEmpty) return const SizedBox.shrink();
              return Text(
                parts.join(' • '),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: CustomerColors.mutedText,
                ),
              );
            },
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
                        style: const TextStyle(fontWeight: FontWeight.w700),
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
            order.promoName != null ? 'Promo (${order.promoName})' : 'Promo',
            '-${CurrencyFormatter.formatIdr(order.diskon)}',
          ),
        if (order.pajak > 0)
          _infoRow(
            _taxLabelFor(order),
            CurrencyFormatter.formatIdr(order.pajak),
          ),
        if (order.biayaLayanan > 0)
          _infoRow(
            'Biaya Layanan',
            CurrencyFormatter.formatIdr(order.biayaLayanan),
          ),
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
        _infoRow('Metode Bayar', order.metodeBayar.label),
        if (order.metodeBayar == PaymentMethod.tunai &&
            order.uangDiterima > 0) ...[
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
    );
  }

  String _taxLabelFor(OrderModel order) {
    final base = math.max(1.0, order.subtotal - order.diskon);
    final inferredPct = ((order.pajak / base) * 100).round();
    if (inferredPct > 0 && inferredPct <= 50) {
      return 'Pajak ($inferredPct%)';
    }
    if (settings.pajakPersen > 0) {
      return 'Pajak (${CurrencyFormatter.formatNumber(settings.pajakPersen)}%)';
    }
    return 'Pajak';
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
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              color: bold ? CustomerColors.caramel : CustomerColors.espresso,
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.order,
    required this.onTap,
    this.selected = false,
    this.isDesktopSplit = false,
  });

  final OrderModel order;
  final VoidCallback onTap;
  final bool selected;
  final bool isDesktopSplit;

  @override
  Widget build(BuildContext context) {
    final isWaitingPay = order.statusBayar == PaymentStatus.belumBayar;
    final isVoid = order.statusBayar == PaymentStatus.voided;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? CustomerColors.caramel : CustomerColors.border,
          width: selected ? 1.8 : 1,
        ),
      ),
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
                        fontWeight: FontWeight.w700,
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
                if (order.totalItemsCount > 1) ...[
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
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: CustomerColors.caramel,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (isDesktopSplit)
                    selected
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: CustomerColors.activePill,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: CustomerColors.caramel
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.visibility_outlined,
                                  size: 13,
                                  color: CustomerColors.caramel,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Ditampilkan',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: CustomerColors.caramel,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : const Text(
                            'Lihat detail',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: CustomerColors.mutedText,
                            ),
                          )
                  else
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
                  fontWeight: FontWeight.w700,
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

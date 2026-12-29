import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/customer_receipt_pdf.dart';
import '../theme/customer_theme.dart';

/// Halaman bukti transaksi berhasil bergaya modern e-wallet (GoPay-style)
/// yang tampil otomatis ketika pembayaran QRIS selesai atau ketika pesanan
/// Bayar di Kasir dikonfirmasi lunas secara real-time.
class PaymentSuccessPage extends StatefulWidget {
  const PaymentSuccessPage({
    super.key,
    required this.order,
    required this.settings,
    this.onViewOrders,
  });

  final OrderModel order;
  final CafeSettings settings;
  final VoidCallback? onViewOrders;

  static final Set<String> _shownKeys = <String>{};

  static String _keyFor(OrderModel order) {
    final num = order.orderNumber.trim();
    if (num.isNotEmpty) return 'num:$num';
    final id = order.orderId.trim();
    if (id.isNotEmpty) return 'id:$id';
    return 'ts:${order.createdAt.millisecondsSinceEpoch}';
  }

  static void markOrderShown(OrderModel order) {
    _shownKeys.add(_keyFor(order));
  }

  static bool wasOrderShown(OrderModel order) {
    return _shownKeys.contains(_keyFor(order));
  }

  static void resetShownCache() => _shownKeys.clear();

  static Future<void> show(
    BuildContext context, {
    required OrderModel order,
    required CafeSettings settings,
    VoidCallback? onViewOrders,
  }) async {
    markOrderShown(order);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PaymentSuccessPage(
          order: order,
          settings: settings,
          onViewOrders: onViewOrders,
        ),
      ),
    );
  }

  @override
  State<PaymentSuccessPage> createState() => _PaymentSuccessPageState();
}

class _PaymentSuccessPageState extends State<PaymentSuccessPage> {
  static const Color _goGreen = Color(0xFF00AA13);
  static const Color _goGreenDark = Color(0xFF00880F);
  static const Color _goGreenTint = Color(0xFFE8F7EA);

  bool _exportingPdf = false;

  Future<void> _downloadReceipt() async {
    if (_exportingPdf) return;
    setState(() => _exportingPdf = true);
    try {
      await CustomerReceiptPdf.printOrShareReceipt(
        widget.order,
        widget.settings,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyiapkan struk PDF: $e')),
      );
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  void _copyOrderNumber() {
    Clipboard.setData(ClipboardData(text: widget.order.orderNumber));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('No. transaksi ${widget.order.orderNumber} disalin'),
      ),
    );
  }

  void _finish({bool openOrders = false}) {
    Navigator.of(context).pop();
    if (openOrders) {
      widget.onViewOrders?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final settings = widget.settings;
    final branch = settings.resolveBranchById(order.branchId);
    final outletLabel = branch.nama.trim().isNotEmpty
        ? branch.nama.trim()
        : settings.namaKafe;
    final nickname = order.customerName.trim().isNotEmpty
        ? order.customerName.trim()
        : 'Pelanggan';

    return Scaffold(
      backgroundColor: CustomerColors.cream,
      body: SafeArea(
        child: Column(
          children: [
            // Top bar with subtle close button
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 4),
              child: Row(
                children: [
                  const CafeMayraLogo.customer(size: 30),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      settings.namaKafe,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: CustomerColors.espresso,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('payment_success_close_btn'),
                    tooltip: 'Tutup',
                    onPressed: () => _finish(openOrders: true),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: CustomerColors.border),
                    ),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: CustomerColors.espresso,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // GoPay-style Success Celebration Header
                        _buildCelebrationHeader(
                          order: order,
                          outletLabel: outletLabel,
                        ),
                        const SizedBox(height: 16),

                        // Ticket-style Digital Receipt Card
                        _buildReceiptCard(
                          order: order,
                          outletLabel: outletLabel,
                          nickname: nickname,
                        ),
                        const SizedBox(height: 14),

                        // Barista status info callout
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: _goGreenTint,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _goGreen.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: _goGreen.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.local_cafe_rounded,
                                  size: 18,
                                  color: _goGreenDark,
                                ),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text(
                                  'Pesananmu sudah diteruskan ke Barista. Pantau progres racikan secara real-time di tab History.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.35,
                                    fontWeight: FontWeight.w500,
                                    color: CustomerColors.espresso,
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
              ),
            ),

            // Sticky Bottom CTA Bar (GoPay-style dual action)
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: CustomerColors.border),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: OutlinedButton.icon(
                          key: const Key('payment_success_pdf_btn'),
                          onPressed: _exportingPdf ? null : _downloadReceipt,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            foregroundColor: CustomerColors.espresso,
                            side: const BorderSide(color: CustomerColors.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: _exportingPdf
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.download_rounded, size: 18),
                          label: const Text(
                            'Struk PDF',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 6,
                        child: FilledButton.icon(
                          key: const Key('payment_success_done_btn'),
                          onPressed: () => _finish(openOrders: true),
                          style: FilledButton.styleFrom(
                            backgroundColor: _goGreen,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.receipt_long_rounded, size: 18),
                          label: const Text(
                            'Lihat Status Pesanan',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCelebrationHeader({
    required OrderModel order,
    required String outletLabel,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF00AA13),
            Color(0xFF008F10),
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: _goGreen.withValues(alpha: 0.24),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          // Animated Spring-Pop Checkmark Badge
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.4, end: 1.0),
            duration: const Duration(milliseconds: 420),
            curve: Curves.elasticOut,
            builder: (context, scale, child) => Transform.scale(
              scale: scale,
              child: child,
            ),
            child: Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.20),
              ),
              padding: const EdgeInsets.all(10),
              child: Container(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 38,
                  color: _goGreen,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Transaksi Berhasil!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${DateFormatter.dateTime(order.createdAt)} • $outletLabel',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.88),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            CurrencyFormatter.formatIdr(order.totalHarga),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.5,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.verified_rounded,
                  size: 14,
                  color: Colors.white,
                ),
                const SizedBox(width: 6),
                Text(
                  'LUNAS • ${order.metodeBayar.label.toUpperCase()}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReceiptCard({
    required OrderModel order,
    required String outletLabel,
    required String nickname,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CustomerColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Detail Transaksi',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: CustomerColors.espresso,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'No. Transaksi',
                      style: TextStyle(
                        fontSize: 13,
                        color: CustomerColors.mutedText,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: InkWell(
                        onTap: _copyOrderNumber,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  order.orderNumber,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: CustomerColors.espresso,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.copy_rounded,
                                size: 14,
                                color: CustomerColors.caramel,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _detailRow('Nickname', nickname),
                _detailRow('Metode Pembayaran', order.metodeBayar.label),
                _detailRow('Layanan', order.tipeLayanan.label),
                _detailRow('Outlet', outletLabel),
                _detailRow(
                  'Status Pembayaran',
                  'Berhasil (Lunas)',
                  valueColor: _goGreenDark,
                  boldValue: true,
                ),
              ],
            ),
          ),

          // Perforated Ticket Divider
          const _TicketPerforationDivider(
            backgroundColor: CustomerColors.cream,
            dashColor: CustomerColors.border,
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Rincian Pesanan (${order.totalItemsCount} item)',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: CustomerColors.espresso,
                  ),
                ),
                const SizedBox(height: 10),
                ...order.items.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: CustomerColors.softLatte,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${item.qty}x',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: CustomerColors.espresso,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.namaMenu,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: CustomerColors.espresso,
                                ),
                              ),
                              if (item.customizationSummary.trim().isNotEmpty)
                                Text(
                                  item.customizationSummary,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: CustomerColors.mutedText,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          CurrencyFormatter.formatIdr(item.subtotal),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: CustomerColors.espresso,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 20),
                _detailRow(
                  'Subtotal',
                  CurrencyFormatter.formatIdr(order.subtotal),
                ),
                if (order.diskon > 0)
                  _detailRow(
                    'Diskon',
                    '-${CurrencyFormatter.formatIdr(order.diskon)}',
                    valueColor: _goGreenDark,
                  ),
                if (order.pajak > 0)
                  _detailRow(
                    'Pajak',
                    CurrencyFormatter.formatIdr(order.pajak),
                  ),
                if (order.biayaLayanan > 0)
                  _detailRow(
                    'Biaya Layanan',
                    CurrencyFormatter.formatIdr(order.biayaLayanan),
                  ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total Dibayar',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: CustomerColors.espresso,
                      ),
                    ),
                    Text(
                      CurrencyFormatter.formatIdr(order.totalHarga),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _goGreenDark,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(
    String label,
    String value, {
    Color? valueColor,
    bool boldValue = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: CustomerColors.mutedText,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: boldValue ? FontWeight.w700 : FontWeight.w600,
                color: valueColor ?? CustomerColors.espresso,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TicketPerforationDivider extends StatelessWidget {
  const _TicketPerforationDivider({
    required this.backgroundColor,
    required this.dashColor,
  });

  final Color backgroundColor;
  final Color dashColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 20,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: CustomPaint(
              size: const Size(double.infinity, 1),
              painter: _HorizontalDashPainter(color: dashColor),
            ),
          ),
          Positioned(
            left: -10,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: backgroundColor,
                shape: BoxShape.circle,
                border: Border.all(color: dashColor),
              ),
            ),
          ),
          Positioned(
            right: -10,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: backgroundColor,
                shape: BoxShape.circle,
                border: Border.all(color: dashColor),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HorizontalDashPainter extends CustomPainter {
  const _HorizontalDashPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2;
    double x = 0;
    while (x < size.width) {
      final nextX = (x + 5).clamp(0.0, size.width);
      canvas.drawLine(Offset(x, 0), Offset(nextX, 0), paint);
      x += 9;
    }
  }

  @override
  bool shouldRepaint(covariant _HorizontalDashPainter oldDelegate) =>
      oldDelegate.color != color;
}

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/window_launcher.dart';
import '../theme/pos_theme.dart';
import '../widgets/pos_showcase_carousel.dart';

class CustomerDisplayWindowPage extends StatefulWidget {
  const CustomerDisplayWindowPage({
    super.key,
    this.initialBranchId = '',
  });

  final String initialBranchId;

  @override
  State<CustomerDisplayWindowPage> createState() =>
      _CustomerDisplayWindowPageState();
}

class _CustomerDisplayWindowPageState extends State<CustomerDisplayWindowPage> {
  final _settingsRepo = SettingsRepository();
  final _menuRepo = MenuRepository();
  final _displayRepo = CustomerDisplayRepository();
  final List<StreamSubscription<dynamic>> _subs = [];

  late final String _branchId = widget.initialBranchId.trim().isNotEmpty
      ? widget.initialBranchId.trim()
      : (Uri.base.queryParameters['branch'] ?? '').trim();
  CafeSettings _settings = const CafeSettings();
  List<MenuItemModel> _menus = const [];
  CustomerDisplayState _state = const CustomerDisplayState();

  @override
  void initState() {
    super.initState();
    _subs.add(
      _settingsRepo.watchSettings().listen((s) {
        if (mounted) setState(() => _settings = s);
      }),
    );
    _subs.add(
      _menuRepo.watchMenus().listen((m) {
        if (mounted) setState(() => _menus = m);
      }),
    );
    _subs.add(
      _displayRepo.watchDisplayState(branchId: _branchId).listen((st) {
        if (mounted) setState(() => _state = st);
      }),
    );
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final branchMenus = _branchId.isEmpty
        ? _menus
        : _menus.where((m) => m.isAvailableInBranch(_branchId)).toList();
    return Scaffold(
      backgroundColor: PosColors.canvas,
      body: SafeArea(
        child: CustomerDisplayContent(
          settings: _settings,
          menus: branchMenus,
          state: _state,
          onConfirmQris: () => _displayRepo.updateDisplayState(
            CustomerDisplayState(
              items: _state.items,
              subtotal: _state.subtotal,
              diskon: _state.diskon,
              pajak: _state.pajak,
              biayaLayanan: _state.biayaLayanan,
              pembulatan: 0,
              totalHarga: _state.totalHarga,
              promoName: _state.promoName,
              orderNumber: _state.orderNumber,
              customerName: _state.customerName,
              paymentMode: 'qris_confirmed',
              qrisPayload: _state.qrisPayload,
              updatedAt: DateTime.now(),
            ),
            branchId: _branchId,
          ),
          onPaidTimeout: () => _displayRepo
              .updateDisplayState(
                const CustomerDisplayState(),
                branchId: _branchId,
              )
              .catchError((_) {}),
        ),
      ),
    );
  }
}

class CustomerDisplayContent extends StatefulWidget {
  const CustomerDisplayContent({
    super.key,
    required this.settings,
    required this.menus,
    required this.state,
    this.onConfirmQris,
    this.onPaidTimeout,
    this.paidAutoReturnDuration = const Duration(seconds: 5),
    this.isPreview = false,
  });

  final CafeSettings settings;
  final List<MenuItemModel> menus;
  final CustomerDisplayState state;
  final Future<void> Function()? onConfirmQris;
  final VoidCallback? onPaidTimeout;
  final Duration paidAutoReturnDuration;
  final bool isPreview;

  @override
  State<CustomerDisplayContent> createState() => _CustomerDisplayContentState();
}

class _CustomerDisplayContentState extends State<CustomerDisplayContent> {
  Timer? _paidTimer;
  bool _dismissedPaidLocally = false;
  int _paidRemainingSeconds = 0;

  @override
  void initState() {
    super.initState();
    _syncPaidTimer(isNewPaidState: widget.state.paymentMode == 'paid');
  }

  @override
  void didUpdateWidget(covariant CustomerDisplayContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nowPaid = widget.state.paymentMode == 'paid';
    final wasPaid = oldWidget.state.paymentMode == 'paid';
    final paidIdentityChanged = nowPaid &&
        (!wasPaid ||
            oldWidget.state.orderNumber != widget.state.orderNumber ||
            oldWidget.state.updatedAt != widget.state.updatedAt);
    if (!nowPaid || paidIdentityChanged) {
      _syncPaidTimer(isNewPaidState: paidIdentityChanged);
    }
  }

  @override
  void dispose() {
    _paidTimer?.cancel();
    super.dispose();
  }

  void _syncPaidTimer({required bool isNewPaidState}) {
    _paidTimer?.cancel();
    _paidTimer = null;

    if (widget.state.paymentMode != 'paid' ||
        widget.paidAutoReturnDuration <= Duration.zero) {
      _dismissedPaidLocally = false;
      _paidRemainingSeconds = 0;
      return;
    }

    if (isNewPaidState) {
      _dismissedPaidLocally = false;
    }
    if (_dismissedPaidLocally) return;

    final totalSecs = widget.paidAutoReturnDuration.inSeconds;
    _paidRemainingSeconds = totalSecs > 0 ? totalSecs : 1;

    _paidTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_paidRemainingSeconds > 1) {
          _paidRemainingSeconds--;
        } else {
          _paidRemainingSeconds = 0;
          _dismissedPaidLocally = true;
          timer.cancel();
          _paidTimer = null;
          widget.onPaidTimeout?.call();
        }
      });
    });
  }

  bool get _hasActiveOrderOrPayment {
    final state = widget.state;
    if (state.paymentMode == 'paid' && _dismissedPaidLocally) {
      return false;
    }
    return state.items.isNotEmpty ||
        state.paymentMode == 'qris' ||
        state.paymentMode == 'qris_confirmed' ||
        state.paymentMode == 'paid';
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final state = widget.state;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 740;
        final isSplit = _hasActiveOrderOrPayment;
        final showShowcase = settings.displayShowShowcase;

        final headerBar = Row(
          children: [
            if (!widget.isPreview && Navigator.canPop(context)) ...[
              IconButton.filledTonal(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const SizedBox(width: 8),
            ],
            const CircleAvatar(
              backgroundColor: PosColors.espresso,
              child: Icon(Icons.local_cafe, color: Colors.white),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    settings.namaKafe,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    settings.displayTitle.trim().isNotEmpty
                        ? settings.displayTitle
                        : 'Produk Unggulan & Promo Hari Ini',
                    style: const TextStyle(
                      fontSize: 12,
                      color: PosColors.mutedText,
                    ),
                  ),
                ],
              ),
            ),
            if (!isSplit && settings.displayPromoteApp) ...[
              Container(
                margin: const EdgeInsets.only(right: 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: PosColors.softCream,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: PosColors.caramel.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.phone_android_rounded,
                      size: 16,
                      color: PosColors.caramel,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Promo Eksklusif di Aplikasi ${settings.namaKafe}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: PosColors.espresso,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            OutlinedButton.icon(
              onPressed:
                  widget.isPreview ? null : WindowLauncher.toggleFullscreen,
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(
                Icons.fullscreen_rounded,
                size: 18,
              ),
              label: const Text('Layar Penuh'),
            ),
          ],
        );

        final showcase = Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              headerBar,
              const SizedBox(height: 12),
              Expanded(
                child: PosShowcaseCarousel(
                  menus: widget.menus,
                  settings: settings,
                ),
              ),
            ],
          ),
        );

        final receiptPanel = Container(
          margin: !showShowcase
              ? const EdgeInsets.all(16)
              : wide
                  ? const EdgeInsets.fromLTRB(0, 16, 16, 16)
                  : const EdgeInsets.fromLTRB(16, 0, 16, 16),
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: PosColors.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: PosColors.border),
          ),
          child: _CustomerOrderSide(
            state: state,
            settings: settings,
            onConfirmQris: widget.onConfirmQris,
            paidCountdownSeconds:
                state.paymentMode == 'paid' && !_dismissedPaidLocally
                    ? _paidRemainingSeconds
                    : null,
          ),
        );

        Widget content;
        if (!showShowcase) {
          content = Column(
            key: const ValueKey('receipt_only'),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: headerBar,
              ),
              Expanded(child: receiptPanel),
            ],
          );
        } else if (!isSplit) {
          // Idle state: Full-screen showcase banner
          content = SizedBox.expand(
            key: const ValueKey('fullscreen_banner'),
            child: showcase,
          );
        } else if (wide) {
          // Active order / QRIS payment: Split 2 panes (left banner, right order & QRIS)
          content = Row(
            key: const ValueKey('split_wide'),
            children: [
              Expanded(flex: 52, child: showcase),
              Expanded(flex: 48, child: receiptPanel),
            ],
          );
        } else {
          content = Column(
            key: const ValueKey('split_tall'),
            children: [
              SizedBox(height: 290, child: showcase),
              Expanded(child: receiptPanel),
            ],
          );
        }

        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          child: content,
        );
      },
    );
  }
}

class _CustomerOrderSide extends StatefulWidget {
  const _CustomerOrderSide({
    required this.state,
    required this.settings,
    required this.onConfirmQris,
    this.paidCountdownSeconds,
  });

  final CustomerDisplayState state;
  final CafeSettings settings;
  final Future<void> Function()? onConfirmQris;
  final int? paidCountdownSeconds;

  @override
  State<_CustomerOrderSide> createState() => _CustomerOrderSideState();
}

class _CustomerOrderSideState extends State<_CustomerOrderSide> {
  bool _confirming = false;

  Future<void> _confirmQris() async {
    if (_confirming || widget.onConfirmQris == null) return;
    setState(() => _confirming = true);
    try {
      await widget.onConfirmQris!();
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final settings = widget.settings;
    final isQris = state.paymentMode == 'qris' && state.qrisPayload.isNotEmpty;
    final isQrisConfirming = state.paymentMode == 'qris_confirmed';
    final isPaid = state.paymentMode == 'paid';
    final hasItems = state.items.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Pesanan Anda',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: PosColors.espresso,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: isPaid
                    ? PosColors.sage.withValues(alpha: 0.14)
                    : isQris
                        ? PosColors.caramel.withValues(alpha: 0.16)
                        : PosColors.softCream,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                isPaid
                    ? 'LUNAS'
                    : isQris
                        ? 'BAYAR QRIS'
                        : hasItems
                            ? 'AKTIF'
                            : 'SIAP MELAYANI',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isPaid
                      ? PosColors.sage
                      : isQris
                          ? PosColors.caramel
                          : PosColors.espresso,
                ),
              ),
            ),
          ],
        ),
        if (state.orderNumber.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'Order ${state.orderNumber} • ${state.customerName}',
              style: const TextStyle(
                fontSize: 13,
                color: PosColors.mutedText,
              ),
            ),
          ),
        const Divider(height: 22),
        if (isQris)
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  const Text(
                    'Scan QRIS di Bawah Ini',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: PosColors.espresso,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    CurrencyFormatter.formatIdr(state.totalHarga),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: PosColors.caramel,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Builder(
                    builder: (context) {
                      Uint8List? customQrisBytes;
                      if (settings.qrisImageBase64.trim().isNotEmpty) {
                        try {
                          customQrisBytes =
                              base64Decode(settings.qrisImageBase64.trim());
                        } catch (_) {}
                      }
                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: customQrisBytes != null
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.memory(
                                  customQrisBytes,
                                  width: 210,
                                  height: 210,
                                  fit: BoxFit.contain,
                                ),
                              )
                            : QrImageView(
                                data: state.qrisPayload,
                                size: 210,
                                backgroundColor: Colors.white,
                              ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Merchant: ${settings.qrisMerchantId}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: PosColors.mutedText,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (settings.displayShowQrisConfirmButton)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _confirming ? null : _confirmQris,
                        style: FilledButton.styleFrom(
                          backgroundColor: PosColors.sage,
                          minimumSize: const Size.fromHeight(48),
                        ),
                        icon: _confirming
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline_rounded),
                        label: Text(
                          _confirming
                              ? 'Mengonfirmasi...'
                              : 'Konfirmasi Pembayaran QRIS',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    )
                  else
                    const Text(
                      'Scan QRIS lalu beri tahu kasir setelah pembayaran selesai.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: PosColors.mutedText,
                      ),
                    ),
                ],
              ),
            ),
          )
        else if (isQrisConfirming)
          const Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 14),
                  Text(
                    'Memverifikasi pembayaran QRIS...',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          )
        else if (isPaid)
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircleAvatar(
                    radius: 36,
                    backgroundColor: PosColors.sage,
                    child: Icon(Icons.check_rounded,
                        color: Colors.white, size: 42),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Pembayaran Lunas!',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: PosColors.sage,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Pesanan ${state.orderNumber} sedang disiapkan Barista kami.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: PosColors.mutedText),
                  ),
                  if (widget.paidCountdownSeconds != null &&
                      widget.paidCountdownSeconds! > 0) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: PosColors.softCream,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Text(
                        'Banner layar penuh otomatis dalam ${widget.paidCountdownSeconds} detik...',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: PosColors.mutedText,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          )
        else if (!hasItems)
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.qr_code_scanner_rounded,
                      size: 56, color: PosColors.caramel),
                  const SizedBox(height: 12),
                  Text(
                    'Selamat Datang di ${settings.namaKafe}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    settings.displayWelcomeMessage.trim().isNotEmpty
                        ? settings.displayWelcomeMessage
                        : 'Rincian pesanan & QRIS pembayaran akan muncul otomatis di layar ini saat kasir menginput pesanan.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: PosColors.mutedText),
                  ),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              itemCount: state.items.length,
              separatorBuilder: (_, _) => const Divider(height: 14),
              itemBuilder: (_, idx) {
                final item = state.items[idx];
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item.qty}x ${item.namaMenu}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            item.customizationSummary,
                            style: const TextStyle(
                              fontSize: 12,
                              color: PosColors.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      CurrencyFormatter.formatIdr(item.subtotal),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        if (hasItems || isQris) ...[
          const Divider(height: 22),
          _row('Subtotal', CurrencyFormatter.formatIdr(state.subtotal)),
          if (state.diskon > 0)
            _row(
              state.promoName != null ? 'Promo (${state.promoName})' : 'Promo',
              '-${CurrencyFormatter.formatIdr(state.diskon)}',
            ),
          if (state.pajak > 0)
            _row('Pajak', CurrencyFormatter.formatIdr(state.pajak)),
          if (state.biayaLayanan > 0)
            _row('Layanan', CurrencyFormatter.formatIdr(state.biayaLayanan)),
          if (state.pembulatan != 0)
            _row(
              'Pembulatan',
              '${state.pembulatan > 0 ? '+' : '-'}${CurrencyFormatter.formatIdr(state.pembulatan.abs())}',
            ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total Bayar',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: PosColors.espresso,
                ),
              ),
              Text(
                CurrencyFormatter.formatIdr(state.totalHarga),
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w900,
                  color: PosColors.caramel,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: PosColors.mutedText)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

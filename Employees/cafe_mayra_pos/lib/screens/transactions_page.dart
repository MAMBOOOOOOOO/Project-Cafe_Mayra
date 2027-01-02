import 'dart:async';
import 'dart:math' as math;
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../services/thermal_printer_service.dart';
import '../theme/pos_theme.dart';
import '../widgets/hover_data_row.dart';
import '../widgets/pos_action_button.dart';
import '../widgets/relation_blocked_dialog.dart';
import '../widgets/staggered_entrance.dart';

class TransactionsPage extends StatefulWidget {
  const TransactionsPage({
    super.key,
    required this.currentUser,
    required this.orders,
    this.menus = const [],
    this.activeBranchId = '',
    required this.settings,
    required this.orderRepo,
  });

  final AppUser currentUser;
  final List<OrderModel> orders;
  final List<MenuItemModel> menus;
  final String activeBranchId;
  final CafeSettings settings;
  final OrderRepository orderRepo;

  @override
  State<TransactionsPage> createState() => _TransactionsPageState();
}

sealed class _TxListEntry {
  const _TxListEntry();
}

class _TxDayHeader extends _TxListEntry {
  const _TxDayHeader({
    required this.title,
    required this.txCount,
    required this.totalPaid,
  });

  final String title;
  final int txCount;
  final double totalPaid;
}

class _TxOrderRow extends _TxListEntry {
  const _TxOrderRow({
    required this.order,
    required this.isLastInGroup,
  });

  final OrderModel order;
  final bool isLastInGroup;
}

enum _TxPeriodPreset {
  all,
  today,
  last7Days,
  thisMonth,
  custom,
}

class _TransactionsPageState extends State<TransactionsPage> {
  static const int _pageStep = 25;

  String _search = '';
  String _statusFilter = 'Semua';
  _TxPeriodPreset _period = _TxPeriodPreset.all;
  DateTime? _startDate;
  DateTime? _endDate;
  int _displayLimit = _pageStep;
  Timer? _searchDebounce;
  Timer? _lazyLoadTimer;
  bool _isLazyLoading = false;
  final ScrollController _scrollCtrl = SmoothScrollController();
  List<_TxListEntry> _entries = const [];
  int _matchedCount = 0;
  int _visibleOrdersCount = 0;

  static const _weekdays = [
    'SENIN',
    'SELASA',
    'RABU',
    'KAMIS',
    'JUMAT',
    'SABTU',
    'MINGGU',
  ];

  static const _months = [
    'JANUARI',
    'FEBRUARI',
    'MARET',
    'APRIL',
    'MEI',
    'JUNI',
    'JULI',
    'AGUSTUS',
    'SEPTEMBER',
    'OKTOBER',
    'NOVEMBER',
    'DESEMBER',
  ];

  @override
  void initState() {
    super.initState();
    _rebuildEntries();
  }

  @override
  void didUpdateWidget(covariant TransactionsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.orders, widget.orders) ||
        oldWidget.orders.length != widget.orders.length ||
        oldWidget.activeBranchId != widget.activeBranchId) {
      _rebuildEntries();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _lazyLoadTimer?.cancel();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scheduleLazyLoad() {
    if (_isLazyLoading) return;
    setState(() => _isLazyLoading = true);
    _lazyLoadTimer?.cancel();
    _lazyLoadTimer = Timer(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      _loadNextBatch();
    });
  }

  void _loadNextBatch() {
    _lazyLoadTimer?.cancel();
    setState(() {
      _isLazyLoading = false;
      _displayLimit = _visibleOrdersCount + _pageStep;
      _rebuildEntries();
    });
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _formatGroupDayHeader(DateTime dt) {
    final dayName = _weekdays[(dt.weekday - 1).clamp(0, 6)];
    final monthName = _months[(dt.month - 1).clamp(0, 11)];
    return '$dayName, ${dt.day} $monthName ${dt.year}';
  }

  void _applyPeriodPreset(_TxPeriodPreset preset) {
    final now = DateTime.now();
    DateTime? start;
    DateTime? end;

    switch (preset) {
      case _TxPeriodPreset.all:
        start = null;
        end = null;
      case _TxPeriodPreset.today:
        start = DateTime(now.year, now.month, now.day);
        end = DateTime(now.year, now.month, now.day, 23, 59, 59);
      case _TxPeriodPreset.last7Days:
        final weekAgo = now.subtract(const Duration(days: 6));
        start = DateTime(weekAgo.year, weekAgo.month, weekAgo.day);
        end = DateTime(now.year, now.month, now.day, 23, 59, 59);
      case _TxPeriodPreset.thisMonth:
        start = DateTime(now.year, now.month, 1);
        end = DateTime(now.year, now.month, now.day, 23, 59, 59);
      case _TxPeriodPreset.custom:
        start = _startDate;
        end = _endDate;
    }

    _lazyLoadTimer?.cancel();
    setState(() {
      _period = preset;
      _startDate = start;
      _endDate = end;
      _isLazyLoading = false;
      _displayLimit = _pageStep;
      _rebuildEntries();
    });
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final initialStart = _startDate ??
        DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6));
    final initialEnd = _endDate ?? DateTime(now.year, now.month, now.day);
    final defaultFirst = DateTime(2024);
    final minFirst = initialStart.isBefore(defaultFirst)
        ? DateTime(initialStart.year, initialStart.month, initialStart.day)
        : defaultFirst;
    final defaultLast = now.add(const Duration(days: 365));
    final maxLast = initialEnd.isAfter(defaultLast)
        ? DateTime(initialEnd.year, initialEnd.month, initialEnd.day)
        : defaultLast;

    final picked = await showDateRangePicker(
      context: context,
      firstDate: minFirst,
      lastDate: maxLast,
      initialDateRange: DateTimeRange(
        start: DateTime(initialStart.year, initialStart.month, initialStart.day),
        end: DateTime(initialEnd.year, initialEnd.month, initialEnd.day),
      ),
    );
    if (!mounted || picked == null) return;
    _lazyLoadTimer?.cancel();
    setState(() {
      _period = _TxPeriodPreset.custom;
      _startDate = DateTime(
        picked.start.year,
        picked.start.month,
        picked.start.day,
      );
      _endDate = DateTime(
        picked.end.year,
        picked.end.month,
        picked.end.day,
        23,
        59,
        59,
      );
      _isLazyLoading = false;
      _displayLimit = _pageStep;
      _rebuildEntries();
    });
  }

  Widget _periodChip(String label, _TxPeriodPreset preset) {
    final selected = _period == preset;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => _applyPeriodPreset(preset),
    );
  }

  void _rebuildEntries() {
    final q = _search.trim().toLowerCase();
    final branchId = widget.activeBranchId.trim();
    final defaultBranchId = widget.settings.primaryBranchId;
    final filtered = widget.orders.where((o) {
      if (branchId.isNotEmpty &&
          !o.belongsToBranch(branchId, defaultBranchId: defaultBranchId)) {
        return false;
      }
      if (_period != _TxPeriodPreset.all &&
          _startDate != null &&
          _endDate != null) {
        if (o.createdAt.isBefore(_startDate!) ||
            o.createdAt.isAfter(_endDate!)) {
          return false;
        }
      }
      final matchStatus = _statusFilter == 'Semua' ||
          (_statusFilter == 'Lunas' && o.statusBayar == PaymentStatus.lunas) ||
          (_statusFilter == 'Menunggu' &&
              o.statusBayar == PaymentStatus.belumBayar);
      if (!matchStatus) return false;
      if (q.isEmpty) return true;
      return o.orderNumber.toLowerCase().contains(q) ||
          o.customerName.toLowerCase().contains(q);
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    _matchedCount = filtered.length;
    if (filtered.isEmpty) {
      _visibleOrdersCount = 0;
      _entries = const [];
      return;
    }

    int visibleCount = math.min(_displayLimit, filtered.length);
    // Keep the boundary day unbroken as a single section instead of splitting
    // one date across "Tampilkan lebih banyak" batches.
    while (visibleCount < filtered.length &&
        _isSameDay(
          filtered[visibleCount - 1].createdAt,
          filtered[visibleCount].createdAt,
        )) {
      visibleCount++;
    }
    _visibleOrdersCount = visibleCount;
    final visibleOrders = filtered.take(visibleCount).toList();

    final grouped = <DateTime, List<OrderModel>>{};
    for (final o in visibleOrders) {
      final dayKey =
          DateTime(o.createdAt.year, o.createdAt.month, o.createdAt.day);
      grouped.putIfAbsent(dayKey, () => []).add(o);
    }

    final sortedDays = grouped.keys.toList()..sort((a, b) => b.compareTo(a));
    final built = <_TxListEntry>[];
    for (final day in sortedDays) {
      final list = grouped[day]!;
      final totalPaid = list
          .where((o) => o.statusBayar == PaymentStatus.lunas)
          .fold<double>(0, (sum, o) => sum + o.totalHarga);
      built.add(
        _TxDayHeader(
          title: _formatGroupDayHeader(day),
          txCount: list.length,
          totalPaid: totalPaid,
        ),
      );
      for (int i = 0; i < list.length; i++) {
        built.add(
          _TxOrderRow(
            order: list[i],
            isLastInGroup: i == list.length - 1,
          ),
        );
      }
    }
    _entries = built;
  }

  void _onSearchChanged(String v) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 120), () {
      if (!mounted) return;
      _lazyLoadTimer?.cancel();
      setState(() {
        _search = v;
        _isLazyLoading = false;
        _displayLimit = _pageStep;
        _rebuildEntries();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final remaining = math.max(0, _matchedCount - _visibleOrdersCount);
    final hasMore = remaining > 0;

    final isCustomRange =
        _period == _TxPeriodPreset.custom &&
        _startDate != null &&
        _endDate != null;
    final activeDateSubtitle = _period != _TxPeriodPreset.all &&
            _startDate != null &&
            _endDate != null
        ? '${DateFormatter.dateOnly(_startDate!)} – ${DateFormatter.dateOnly(_endDate!)}'
        : null;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StaggeredFadeSlideIn(
            order: 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Riwayat Transaksi',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            color: PosColors.espresso,
                          ),
                        ),
                        if (activeDateSubtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            activeDateSubtitle,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: PosColors.mutedText,
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      hasMore
                          ? 'Menampilkan $_visibleOrdersCount dari $_matchedCount transaksi'
                          : '$_matchedCount transaksi',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: PosColors.mutedText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 320),
                            child: TextField(
                              inputFormatters:
                                  InputValidators.searchQuery(maxLength: 80),
                              onChanged: _onSearchChanged,
                              decoration: const InputDecoration(
                                hintText: 'Cari No. Order atau Nama...',
                                prefixIcon: Icon(Icons.search),
                                isDense: true,
                              ),
                            ),
                          ),
                          ...['Semua', 'Lunas', 'Menunggu'].map((s) {
                            return ChoiceChip(
                              label: Text(s),
                              selected: _statusFilter == s,
                              showCheckmark: false,
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) {
                                _lazyLoadTimer?.cancel();
                                setState(() {
                                  _statusFilter = s;
                                  _isLazyLoading = false;
                                  _displayLimit = _pageStep;
                                  _rebuildEntries();
                                });
                              },
                            );
                          }),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1, color: PosColors.border),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.calendar_today_outlined,
                                size: 15,
                                color: PosColors.mutedText,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Periode',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                          _periodChip('Semua waktu', _TxPeriodPreset.all),
                          _periodChip('Hari Ini', _TxPeriodPreset.today),
                          _periodChip('7 Hari', _TxPeriodPreset.last7Days),
                          _periodChip('Bulan Ini', _TxPeriodPreset.thisMonth),
                          ActionChip(
                            key: const Key('tx_pick_date_range_btn'),
                            avatar: Icon(
                              Icons.date_range_rounded,
                              size: 15,
                              color: isCustomRange
                                  ? Colors.white
                                  : PosColors.espresso,
                            ),
                            label: Text(
                              isCustomRange
                                  ? '${_startDate!.day}/${_startDate!.month} – ${_endDate!.day}/${_endDate!.month}'
                                  : 'Pilih tanggal',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: isCustomRange
                                    ? Colors.white
                                    : PosColors.espresso,
                              ),
                            ),
                            backgroundColor: isCustomRange
                                ? PosColors.espresso
                                : PosColors.softCream,
                            side: BorderSide(
                              color: isCustomRange
                                  ? PosColors.espresso
                                  : PosColors.border,
                            ),
                            shape: const StadiumBorder(),
                            visualDensity: VisualDensity.compact,
                            onPressed: _pickDateRange,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: _entries.isEmpty
                ? const Center(child: Text('Tidak ada transaksi ditemukan.'))
                : StaggeredFadeSlideIn(
                    order: 1,
                    child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: PosColors.border),
                    ),
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (hasMore &&
                            !_isLazyLoading &&
                            notification.metrics.axis == Axis.vertical &&
                            notification.metrics.maxScrollExtent > 0 &&
                            notification.metrics.extentAfter <= 120) {
                          _scheduleLazyLoad();
                        }
                        return false;
                      },
                      child: Scrollbar(
                        controller: _scrollCtrl,
                        thumbVisibility: true,
                        interactive: true,
                        child: ScrollConfiguration(
                          behavior: ScrollConfiguration.of(context)
                              .copyWith(scrollbars: false),
                          child: ListView.builder(
                            controller: _scrollCtrl,
                            scrollCacheExtent:
                                const ScrollCacheExtent.pixels(200),
                            padding: EdgeInsets.zero,
                            itemCount: _entries.length + (hasMore ? 1 : 0),
                            itemBuilder: (_, idx) {
                              if (hasMore && idx == _entries.length) {
                                return Material(
                                  color: Colors.white,
                                  child: InkWell(
                                    onTap: _loadNextBatch,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 18,
                                        horizontal: 20,
                                      ),
                                      decoration: const BoxDecoration(
                                        border: Border(
                                          top: BorderSide(
                                            color: PosColors.border,
                                          ),
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (_isLazyLoading) ...[
                                            const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: PosColors.caramel,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                          ],
                                          Text(
                                            _isLazyLoading
                                                ? 'Memuat transaksi berikutnya ($remaining lagi)...'
                                                : 'Tampilkan lebih banyak ($remaining lagi)',
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: PosColors.caramel,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }
                              final entry = _entries[idx];
                              Widget rowWidget;
                              if (entry is _TxDayHeader) {
                                rowWidget = Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 13,
                                  ),
                                  decoration: const BoxDecoration(
                                    color: PosColors.softCream,
                                    border: Border(
                                      bottom: BorderSide(color: PosColors.border),
                                    ),
                                  ),
                                  child: Text(
                                    '${entry.title} • ${entry.txCount} TRANSAKSI • ${CurrencyFormatter.formatIdr(entry.totalPaid).toUpperCase()}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.45,
                                      color: PosColors.mutedText,
                                    ),
                                  ),
                                );
                              } else {
                                final row = entry as _TxOrderRow;
                                rowWidget = _TransactionLedgerRow(
                                  key: ValueKey(
                                    row.order.orderId.isNotEmpty
                                        ? row.order.orderId
                                        : '${row.order.orderNumber}_$idx',
                                  ),
                                  order: row.order,
                                  showBottomBorder: idx < _entries.length - 1,
                                  onTap: () =>
                                      _openTransactionDetail(row.order),
                                );
                              }
                              return rowWidget;
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _openTransactionDetail(OrderModel order) async {
    final deleted = await showDialog<bool>(
      context: context,
      builder: (_) => _TransactionDetailDialog(
        order: order,
        settings: widget.settings,
        canDelete: widget.currentUser.role.canManageCatalogAndStock &&
            order.orderId.isNotEmpty,
        onPrintNota: () => ThermalPrinterService.printCustomerReceipt(
          order,
          widget.settings,
        ),
        onExportPdf: () => ThermalPrinterService.shareCustomerReceiptPdf(
          order,
          widget.settings,
        ),
        onDelete: () => widget.orderRepo.deleteOrder(order.orderId),
      ),
    );
    if (deleted == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Transaksi #${order.orderNumber} berhasil dihapus.'),
        ),
      );
    }
  }
}

({Color bg, Color text}) _paymentBadgeColors(PaymentStatus status) {
  if (status == PaymentStatus.voided) {
    return (
      bg: PosColors.danger.withValues(alpha: 0.14),
      text: PosColors.danger,
    );
  }
  if (status == PaymentStatus.lunas) {
    return (
      bg: PosColors.sage.withValues(alpha: 0.14),
      text: PosColors.sage,
    );
  }
  return (
    bg: PosColors.amber.withValues(alpha: 0.16),
    text: const Color(0xFFB36A16),
  );
}

class _TransactionLedgerRow extends StatelessWidget {
  const _TransactionLedgerRow({
    super.key,
    required this.order,
    required this.showBottomBorder,
    required this.onTap,
  });

  final OrderModel order;
  final bool showBottomBorder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isVoid = order.statusBayar == PaymentStatus.voided;
    final badgeColors = _paymentBadgeColors(order.statusBayar);
    final isApp = order.tipeOrder == OrderType.appAndroid;
    final itemsSummary =
        order.items.map((e) => '${e.qty}× ${e.namaMenu}').join(', ');

    return HoverDataRow(
      border: showBottomBorder
          ? const Border(bottom: BorderSide(color: PosColors.border))
          : null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 88),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: PosColors.caramel.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.description_outlined,
                      size: 22,
                      color: PosColors.caramel,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              order.customerName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                color: PosColors.espresso,
                              ),
                            ),
                            _LedgerPill(
                              label: order.statusBayar.label,
                              bgColor: badgeColors.bg,
                              textColor: badgeColors.text,
                            ),
                            _LedgerPill(
                              label: order.tipeOrder.label,
                              bgColor: isApp
                                  ? PosColors.sage.withValues(alpha: 0.12)
                                  : PosColors.softCream,
                              textColor:
                                  isApp ? PosColors.sage : PosColors.mutedText,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${DateFormatter.timeOnly(order.createdAt)} • #${order.orderNumber} • $itemsSummary',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        CurrencyFormatter.formatIdr(order.totalHarga),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          decoration:
                              isVoid ? TextDecoration.lineThrough : null,
                          color: isVoid
                              ? PosColors.mutedText
                              : PosColors.espresso,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        order.metodeBayar.label,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: PosColors.mutedText,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TransactionDetailDialog extends StatefulWidget {
  const _TransactionDetailDialog({
    required this.order,
    required this.settings,
    required this.canDelete,
    required this.onPrintNota,
    required this.onExportPdf,
    required this.onDelete,
  });

  final OrderModel order;
  final CafeSettings settings;
  final bool canDelete;
  final Future<void> Function() onPrintNota;
  final Future<void> Function() onExportPdf;
  final Future<void> Function() onDelete;

  @override
  State<_TransactionDetailDialog> createState() =>
      _TransactionDetailDialogState();
}

class _TransactionDetailDialogState extends State<_TransactionDetailDialog> {
  bool _busy = false;

  Future<void> _confirmAndDelete() async {
    final relationCheck = RelationGuards.checkOrderDelete(
      order: widget.order,
    );
    if (relationCheck.hasRelations) {
      await showRelationBlockedDialog(
        context,
        title: 'Transaksi Tidak Dapat Dihapus',
        message: relationCheck.message,
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Transaksi'),
        content: Text(
          'Hapus transaksi #${widget.order.orderNumber}? Tindakan ini tidak dapat dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: PosColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.onDelete();
      if (mounted) Navigator.pop(context, true);
    } on StateError catch (err) {
      if (!mounted) return;
      await showRelationBlockedDialog(
        context,
        title: 'Transaksi Tidak Dapat Dihapus',
        message: err.message,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runAction(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _metaRow(String label, Widget valueWidget) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: PosColors.mutedText,
              ),
            ),
          ),
          const SizedBox(width: 12),
          valueWidget,
        ],
      ),
    );
  }

  Widget _summaryRow(
    String label,
    String value, {
    bool bold = false,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: bold ? 14 : 12.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: bold ? PosColors.espresso : PosColors.mutedText,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 14.5 : 12.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              color: valueColor ?? PosColors.espresso,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final badge = _paymentBadgeColors(order.statusBayar);
    final isApp = order.tipeOrder == OrderType.appAndroid;

    return Dialog(
      backgroundColor: PosColors.canvas,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Detail Transaksi',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: PosColors.espresso,
                      ),
                    ),
                  ),
                  PosIconActionButton.close(
                    onPressed: _busy ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: PosColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '#${order.orderNumber}',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.espresso,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    DateFormatter.dateTime(order.createdAt),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: PosColors.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _LedgerPill(
                              label: order.statusBayar.label,
                              bgColor: badge.bg,
                              textColor: badge.text,
                            ),
                          ],
                        ),
                        const Divider(height: 22),
                        _metaRow(
                          'Pelanggan',
                          Text(
                            order.customerName,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: PosColors.espresso,
                            ),
                          ),
                        ),
                        _metaRow(
                          'Kasir',
                          Text(
                            order.kasirId.isNotEmpty ? order.kasirId : '-',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: PosColors.espresso,
                            ),
                          ),
                        ),
                        _metaRow(
                          'Pesanan via',
                          _LedgerPill(
                            label: order.tipeOrder.label,
                            bgColor: isApp
                                ? PosColors.sage.withValues(alpha: 0.12)
                                : PosColors.softCream,
                            textColor:
                                isApp ? PosColors.sage : PosColors.caramel,
                          ),
                        ),
                        _metaRow(
                          'Layanan',
                          Text(
                            order.tipeLayanan.label,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: PosColors.espresso,
                            ),
                          ),
                        ),
                        _metaRow(
                          'Cara bayar',
                          Text(
                            order.metodeBayar.label,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: PosColors.espresso,
                            ),
                          ),
                        ),
                        if (order.promoName != null &&
                            order.promoName!.isNotEmpty)
                          _metaRow(
                            'Promo',
                            Text(
                              order.promoName!,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: PosColors.sage,
                              ),
                            ),
                          ),
                        if (order.catatan.trim().isNotEmpty)
                          _metaRow(
                            'Catatan',
                            Flexible(
                              child: Text(
                                order.catatan.trim(),
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: PosColors.espresso,
                                ),
                              ),
                            ),
                          ),
                        const Divider(height: 22),
                        ...order.items.map((item) {
                          final custom = item.customizationSummary;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.namaMenu,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: PosColors.espresso,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${item.qty} × ${CurrencyFormatter.formatIdr(item.hargaSatuan)}${custom.isNotEmpty ? ' • $custom' : ''}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: PosColors.mutedText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  CurrencyFormatter.formatIdr(item.subtotal),
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.espresso,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        const Divider(height: 18),
                        _summaryRow(
                          'Sub total (${order.totalItemsCount} item)',
                          CurrencyFormatter.formatIdr(order.subtotal),
                        ),
                        if (order.diskon > 0)
                          _summaryRow(
                            'Diskon',
                            '-${CurrencyFormatter.formatIdr(order.diskon)}',
                            valueColor: PosColors.danger,
                          ),
                        if (order.pajak > 0)
                          _summaryRow(
                            'Pajak',
                            CurrencyFormatter.formatIdr(order.pajak),
                          ),
                        if (order.biayaLayanan > 0)
                          _summaryRow(
                            'Biaya layanan',
                            CurrencyFormatter.formatIdr(order.biayaLayanan),
                          ),
                        if (order.pembulatan != 0)
                          _summaryRow(
                            'Pembulatan',
                            CurrencyFormatter.formatIdr(order.pembulatan),
                          ),
                        const SizedBox(height: 4),
                        _summaryRow(
                          'Total',
                          CurrencyFormatter.formatIdr(order.totalHarga),
                          bold: true,
                        ),
                        if (order.metodeBayar == PaymentMethod.tunai &&
                            order.uangDiterima > 0) ...[
                          _summaryRow(
                            'Uang diterima',
                            CurrencyFormatter.formatIdr(order.uangDiterima),
                          ),
                          _summaryRow(
                            'Kembalian',
                            CurrencyFormatter.formatIdr(order.kembalian),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed:
                          _busy ? null : () => _runAction(widget.onPrintNota),
                      style: FilledButton.styleFrom(
                        backgroundColor: PosColors.caramel,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.print_outlined, size: 18),
                      label: const Text('Nota'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed:
                          _busy ? null : () => _runAction(widget.onExportPdf),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: PosColors.espresso,
                        side: const BorderSide(color: PosColors.border),
                        minimumSize: const Size(0, 44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(
                        Icons.picture_as_pdf_outlined,
                        size: 18,
                      ),
                      label: const Text('PDF'),
                    ),
                  ),
                ],
              ),
              if (widget.canDelete) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _confirmAndDelete,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: PosColors.danger,
                    side: const BorderSide(color: PosColors.border),
                    minimumSize: const Size(0, 42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Hapus'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LedgerPill extends StatelessWidget {
  const _LedgerPill({
    required this.label,
    required this.bgColor,
    required this.textColor,
  });

  final String label;
  final Color bgColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
    );
  }
}

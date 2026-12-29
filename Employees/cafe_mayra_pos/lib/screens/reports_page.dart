import 'dart:async';
import 'dart:math' as math;
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../services/report_exporter.dart';
import '../theme/pos_theme.dart';
import '../widgets/hover_data_row.dart';
import '../widgets/searchable_keyword_dropdown.dart';

enum _ReportPeriodPreset {
  all,
  thisYear,
  thisMonth,
  last7Days,
  today,
  custom,
}

enum _ReportChannelFilter {
  all,
  posWeb,
  appAndroid,
}

class ReportsPage extends StatefulWidget {
  const ReportsPage({
    super.key,
    required this.orders,
    required this.settings,
    this.menus = const [],
    this.inventory = const [],
    this.users = const [],
    this.activeBranchId = '',
  });

  final List<OrderModel> orders;
  final CafeSettings settings;
  final List<MenuItemModel> menus;
  final List<InventoryItem> inventory;
  final List<AppUser> users;
  final String activeBranchId;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _MenuProfitSummary {
  _MenuProfitSummary({
    required this.menuId,
    required this.namaMenu,
  });

  final String menuId;
  final String namaMenu;
  int qtySold = 0;
  double revenue = 0;
  double hppTotal = 0;

  double get grossProfit => revenue - hppTotal;
  double get marginPercent =>
      revenue > 0 ? ((grossProfit / revenue) * 100) : 0;
}

class _TableCol {
  const _TableCol({
    required this.label,
    this.flex = 1,
    this.minWidth = 100,
    this.alignRight = false,
  });

  final String label;
  final int flex;
  final double minWidth;
  final bool alignRight;
}

class _ChartBucket {
  const _ChartBucket({
    required this.label,
    required this.total,
  });

  final String label;
  final double total;
}

class _BranchReportSummary {
  const _BranchReportSummary({
    required this.branch,
    required this.orderCount,
    required this.itemsSold,
    required this.omzet,
    required this.hppTotal,
    required this.labaKotor,
  });

  final CafeBranch branch;
  final int orderCount;
  final int itemsSold;
  final double omzet;
  final double hppTotal;
  final double labaKotor;
}

class _ReportComputedSnapshot {
  const _ReportComputedSnapshot({
    required this.filteredOrders,
    required this.paidOrders,
    required this.totalOmzet,
    required this.penjualanBersih,
    required this.totalDiskon,
    required this.totalItemsSold,
    required this.posOrders,
    required this.appOrders,
    required this.posTotal,
    required this.appTotal,
    required this.totalTunai,
    required this.totalNonTunai,
    required this.totalHpp,
    required this.labaKotor,
    required this.marginPersen,
    required this.showZeroHppHint,
    required this.topProducts,
    required this.leastProducts,
    required this.profitRows,
    required this.discountedOrders,
    required this.chartBuckets,
    required this.branchSummaries,
  });

  final List<OrderModel> filteredOrders;
  final List<OrderModel> paidOrders;
  final double totalOmzet;
  final double penjualanBersih;
  final double totalDiskon;
  final int totalItemsSold;
  final List<OrderModel> posOrders;
  final List<OrderModel> appOrders;
  final double posTotal;
  final double appTotal;
  final double totalTunai;
  final double totalNonTunai;
  final double totalHpp;
  final double labaKotor;
  final double marginPersen;
  final bool showZeroHppHint;
  final List<_MenuProfitSummary> topProducts;
  final List<_MenuProfitSummary> leastProducts;
  final List<_MenuProfitSummary> profitRows;
  final List<OrderModel> discountedOrders;
  final List<_ChartBucket> chartBuckets;
  final List<_BranchReportSummary> branchSummaries;
}

class _ReportsPageState extends State<ReportsPage> {
  static const int _tablePageStep = 25;

  _ReportPeriodPreset _period = _ReportPeriodPreset.thisMonth;
  _ReportChannelFilter _channel = _ReportChannelFilter.all;
  /// `''` = Global (Semua Cabang), or specific `CafeBranch.branchId`.
  String _selectedBranchScope = '';
  int _detailTab = 0; // 0 = Detail penjualan, 1 = Rekap per produk & HPP, 2 = Diskon
  int _tableDisplayLimit = _tablePageStep;
  Timer? _tableLazyTimer;
  bool _tableLazyLoading = false;
  late DateTime _startDate;
  late DateTime _endDate;
  bool _exporting = false;
  late _ReportComputedSnapshot _snapshot;
  final ScrollController _chartScrollCtrl = SmoothScrollController();
  final ScrollController _tableHorizCtrl = SmoothScrollController();
  final ScrollController _tableVertCtrl = SmoothScrollController();
  final ScrollController _pageFallbackCtrl = SmoothScrollController();
  double? _chartTargetOffset;
  int? _hoveredChartIndex;

  List<CafeBranch> get _configuredBranches => widget.settings.resolveBranches();

  String get _activeScopeLabel {
    final clean = _selectedBranchScope.trim();
    if (clean.isEmpty) return 'Global (Semua Cabang)';
    return widget.settings.resolveBranchById(clean).nama;
  }

  void _selectBranchScope(String branchId) {
    final clean = branchId.trim();
    if (_selectedBranchScope == clean) return;
    _tableLazyTimer?.cancel();
    setState(() {
      _selectedBranchScope = clean;
      _hoveredChartIndex = null;
      _tableLazyLoading = false;
      _tableDisplayLimit = _tablePageStep;
      _snapshot = _computeSnapshot();
    });
  }

  @override
  void initState() {
    super.initState();
    final initialBranch = widget.activeBranchId.trim();
    final branches = _configuredBranches;
    _selectedBranchScope =
        initialBranch.isNotEmpty && branches.any((b) => b.branchId == initialBranch)
            ? initialBranch
            : '';
    _applyPreset(_ReportPeriodPreset.thisMonth, notify: false);
    _snapshot = _computeSnapshot();
  }

  @override
  void didUpdateWidget(covariant ReportsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final branchPropChanged = oldWidget.activeBranchId != widget.activeBranchId;
    final branches = _configuredBranches;
    if (branchPropChanged) {
      final incoming = widget.activeBranchId.trim();
      _selectedBranchScope =
          incoming.isNotEmpty && branches.any((b) => b.branchId == incoming)
              ? incoming
              : '';
    } else if (_selectedBranchScope.isNotEmpty &&
        !branches.any((b) => b.branchId == _selectedBranchScope)) {
      _selectedBranchScope = '';
    }
    if (!identical(oldWidget.orders, widget.orders) ||
        oldWidget.orders.length != widget.orders.length ||
        !identical(oldWidget.menus, widget.menus) ||
        oldWidget.menus.length != widget.menus.length ||
        !identical(oldWidget.inventory, widget.inventory) ||
        oldWidget.inventory.length != widget.inventory.length ||
        oldWidget.settings.branches.length != widget.settings.branches.length ||
        branchPropChanged) {
      if (_period != _ReportPeriodPreset.custom) {
        _applyPreset(_period, notify: false);
      }
      _snapshot = _computeSnapshot();
    }
  }

  @override
  void dispose() {
    _tableLazyTimer?.cancel();
    _chartScrollCtrl.dispose();
    _tableHorizCtrl.dispose();
    _tableVertCtrl.dispose();
    _pageFallbackCtrl.dispose();
    super.dispose();
  }

  void _scheduleTableLazyLoad() {
    if (_tableLazyLoading) return;
    setState(() => _tableLazyLoading = true);
    _tableLazyTimer?.cancel();
    _tableLazyTimer = Timer(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      _loadNextTableBatch();
    });
  }

  void _loadNextTableBatch() {
    _tableLazyTimer?.cancel();
    setState(() {
      _tableLazyLoading = false;
      _tableDisplayLimit += _tablePageStep;
    });
  }

  void _applyPreset(_ReportPeriodPreset preset, {bool notify = true}) {
    final now = DateTime.now();
    late DateTime start;
    late DateTime end;

    switch (preset) {
      case _ReportPeriodPreset.all:
        if (widget.orders.isNotEmpty) {
          final earliest = widget.orders
              .map((o) => o.createdAt)
              .reduce((a, b) => a.isBefore(b) ? a : b);
          start = DateTime(earliest.year, earliest.month, earliest.day);
        } else {
          start = DateTime(now.year - 1, now.month, 1);
        }
        end = DateTime(now.year, now.month, now.day, 23, 59, 59);
      case _ReportPeriodPreset.thisYear:
        start = DateTime(now.year, 1, 1);
        end = DateTime(now.year, 12, 31, 23, 59, 59);
      case _ReportPeriodPreset.thisMonth:
        start = DateTime(now.year, now.month, 1);
        end = DateTime(now.year, now.month, now.day, 23, 59, 59);
      case _ReportPeriodPreset.last7Days:
        final weekAgo = now.subtract(const Duration(days: 6));
        start = DateTime(weekAgo.year, weekAgo.month, weekAgo.day);
        end = DateTime(now.year, now.month, now.day, 23, 59, 59);
      case _ReportPeriodPreset.today:
        start = DateTime(now.year, now.month, now.day);
        end = DateTime(now.year, now.month, now.day, 23, 59, 59);
      case _ReportPeriodPreset.custom:
        start = _startDate;
        end = _endDate;
    }

    if (notify) {
      _tableLazyTimer?.cancel();
      setState(() {
        _period = preset;
        _hoveredChartIndex = null;
        _tableLazyLoading = false;
        _tableDisplayLimit = _tablePageStep;
        _startDate = start;
        _endDate = end;
        _snapshot = _computeSnapshot();
      });
    } else {
      _period = preset;
      _startDate = start;
      _endDate = end;
    }
  }

  Future<void> _pickRange() async {
    final defaultFirst = DateTime(2024);
    final minFirstDate = _startDate.isBefore(defaultFirst)
        ? DateTime(_startDate.year, _startDate.month, _startDate.day)
        : defaultFirst;
    final defaultLast = DateTime.now().add(const Duration(days: 365));
    final maxLastDate = _endDate.isAfter(defaultLast)
        ? DateTime(_endDate.year, _endDate.month, _endDate.day)
        : defaultLast;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: minFirstDate,
      lastDate: maxLastDate,
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
    );
    if (!mounted || picked == null) return;
    _tableLazyTimer?.cancel();
    setState(() {
      _period = _ReportPeriodPreset.custom;
      _tableLazyLoading = false;
      _tableDisplayLimit = _tablePageStep;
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
      _snapshot = _computeSnapshot();
    });
  }

  List<_ChartBucket> _buildChartBuckets(List<OrderModel> paidOrders) {
    final spanDays = _endDate.difference(_startDate).inDays + 1;
    final useMonthly = _period == _ReportPeriodPreset.all ||
        _period == _ReportPeriodPreset.thisYear ||
        spanDays > 45;

    final Map<String, double> sums = {};
    final Map<String, DateTime> keysOrder = {};

    if (useMonthly) {
      const monthNames = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'Mei',
        'Jun',
        'Jul',
        'Agu',
        'Sep',
        'Okt',
        'Nov',
        'Des',
      ];
      for (final o in paidOrders) {
        final key =
            '${o.createdAt.year}-${o.createdAt.month.toString().padLeft(2, '0')}';
        sums[key] = (sums[key] ?? 0) + o.totalHarga;
        keysOrder.putIfAbsent(
          key,
          () => DateTime(o.createdAt.year, o.createdAt.month, 1),
        );
      }
      final sortedKeys = keysOrder.keys.toList()
        ..sort((a, b) => keysOrder[a]!.compareTo(keysOrder[b]!));
      return sortedKeys.map((k) {
        final dt = keysOrder[k]!;
        final lbl = '${monthNames[dt.month - 1]} ${dt.year % 100}';
        return _ChartBucket(label: lbl, total: sums[k] ?? 0);
      }).toList();
    }

    for (final o in paidOrders) {
      final key =
          '${o.createdAt.year}-${o.createdAt.month.toString().padLeft(2, '0')}-${o.createdAt.day.toString().padLeft(2, '0')}';
      sums[key] = (sums[key] ?? 0) + o.totalHarga;
      keysOrder.putIfAbsent(
        key,
        () => DateTime(o.createdAt.year, o.createdAt.month, o.createdAt.day),
      );
    }
    final sortedKeys = keysOrder.keys.toList()
      ..sort((a, b) => keysOrder[a]!.compareTo(keysOrder[b]!));
    return sortedKeys.map((k) {
      final dt = keysOrder[k]!;
      return _ChartBucket(
        label: '${dt.day}/${dt.month}',
        total: sums[k] ?? 0,
      );
    }).toList();
  }

  String _compactAmount(double val) {
    if (val <= 0) return '0';
    if (val >= 1000000) {
      final jt = val / 1000000;
      final formatted = jt >= 10 || (jt - jt.roundToDouble()).abs() < 0.05
          ? jt.toStringAsFixed(0)
          : jt.toStringAsFixed(1);
      return '$formatted jt';
    }
    if (val >= 1000) {
      return '${(val / 1000).round()} rb';
    }
    return val.round().toString();
  }

  double _niceChartMax(double rawMax) {
    if (rawMax <= 0) return 100000;
    final exp = math.pow(10, (math.log(rawMax) / math.ln10).floor()).toDouble();
    final frac = rawMax / exp;
    const steps = [1.2, 1.5, 1.8, 2.4, 3.0, 4.5, 6.0, 7.5, 9.0, 12.0];
    for (final s in steps) {
      if (frac <= s) return s * exp;
    }
    return 12.0 * exp;
  }

  _ReportComputedSnapshot _computeSnapshot() {
    final branchId = _selectedBranchScope.trim();
    final defaultBranchId = widget.settings.primaryBranchId;
    final configuredBranches = _configuredBranches;
    final periodOrders = widget.orders.where((o) {
      if (branchId.isNotEmpty &&
          !o.belongsToBranch(branchId, defaultBranchId: defaultBranchId)) {
        return false;
      }
      return !o.createdAt.isBefore(_startDate) &&
          !o.createdAt.isAfter(_endDate);
    }).toList();

    final filteredOrders = periodOrders.where((o) {
      return switch (_channel) {
        _ReportChannelFilter.all => true,
        _ReportChannelFilter.posWeb => o.tipeOrder == OrderType.posWeb,
        _ReportChannelFilter.appAndroid => o.tipeOrder == OrderType.appAndroid,
      };
    }).toList();

    final paidOrders = filteredOrders
        .where((o) => o.statusBayar == PaymentStatus.lunas)
        .toList();

    final totalOmzet =
        paidOrders.fold<double>(0, (sum, o) => sum + o.totalHarga);
    final penjualanBersih = paidOrders.fold<double>(
      0,
      (sum, o) => sum + (o.subtotal - o.diskon).clamp(0, double.infinity),
    );
    final totalDiskon = paidOrders.fold<double>(0, (sum, o) => sum + o.diskon);
    final totalItemsSold =
        paidOrders.fold<int>(0, (sum, o) => sum + o.totalItemsCount);

    final posOrders =
        paidOrders.where((o) => o.tipeOrder == OrderType.posWeb).toList();
    final appOrders =
        paidOrders.where((o) => o.tipeOrder == OrderType.appAndroid).toList();
    final posTotal = posOrders.fold<double>(0, (sum, o) => sum + o.totalHarga);
    final appTotal = appOrders.fold<double>(0, (sum, o) => sum + o.totalHarga);

    final totalTunai = paidOrders
        .where((o) => o.metodeBayar == PaymentMethod.tunai)
        .fold<double>(0, (sum, o) => sum + o.totalHarga);
    final totalNonTunai = totalOmzet - totalTunai;

    final branchMenus = branchId.isEmpty
        ? widget.menus
        : widget.menus.where((m) => m.isAvailableInBranch(branchId)).toList();
    final branchInventory = branchId.isEmpty
        ? widget.inventory
        : widget.inventory
            .where((i) => i.belongsToBranch(branchId, defaultBranchId: defaultBranchId))
            .toList();
    final invById = InventoryItem.buildLookupMap(branchInventory);
    final invByBranch = <String, ({List<InventoryItem> list, Map<String, InventoryItem> map})>{};
    if (branchId.isEmpty) {
      for (final b in configuredBranches) {
        final list = widget.inventory
            .where((i) => i.belongsToBranch(b.branchId, defaultBranchId: defaultBranchId))
            .toList();
        invByBranch[b.branchId] = (
          list: list,
          map: InventoryItem.buildLookupMap(list),
        );
      }
    }
    final menuById = <String, MenuItemModel>{};
    final menuByName = <String, MenuItemModel>{};
    for (final m in branchMenus) {
      if (m.menuId.isNotEmpty) menuById[m.menuId] = m;
      final nameKey = m.nama.trim().toLowerCase();
      if (nameKey.isNotEmpty) menuByName.putIfAbsent(nameKey, () => m);
    }
    final profitMap = <String, _MenuProfitSummary>{};
    final branchOrderCount = <String, int>{};
    final branchItemsSold = <String, int>{};
    final branchOmzet = <String, double>{};
    final branchNetSales = <String, double>{};
    final branchHpp = <String, double>{};
    double totalHpp = 0;
    for (final order in paidOrders) {
      final resolvedOrderBranchId = order.branchId.trim().isNotEmpty
          ? order.branchId.trim()
          : defaultBranchId;
      final orderInvBucket = invByBranch[resolvedOrderBranchId];
      final orderInvList =
          (orderInvBucket != null && orderInvBucket.list.isNotEmpty)
              ? orderInvBucket.list
              : branchInventory;
      final orderInvMap =
          (orderInvBucket != null && orderInvBucket.list.isNotEmpty)
              ? orderInvBucket.map
              : invById;

      final orderGross =
          order.items.fold<double>(0, (sum, item) => sum + item.subtotal);
      final orderDisc = order.diskon.clamp(0.0, orderGross);
      double orderHpp = 0;
      for (final item in order.items) {
        final matchedMenu = menuById[item.menuId] ??
            menuByName[item.namaMenu.trim().toLowerCase()];
        final unitHpp = matchedMenu?.calculateHpp(
              orderInvList,
              inventoryById: orderInvMap,
              variantName: item.cupSize,
            ) ??
            0;
        final lineHpp = unitHpp * item.qty;
        totalHpp += lineHpp;
        orderHpp += lineHpp;
        final itemShare = orderGross > 0 ? (item.subtotal / orderGross) : 0.0;
        final netItemRevenue =
            (item.subtotal - orderDisc * itemShare).clamp(0.0, double.infinity);
        final key = item.menuId.isNotEmpty ? item.menuId : item.namaMenu;
        final row = profitMap.putIfAbsent(
          key,
          () => _MenuProfitSummary(menuId: key, namaMenu: item.namaMenu),
        );
        row.qtySold += item.qty;
        row.revenue += netItemRevenue;
        row.hppTotal += lineHpp;
      }
      if (branchId.isEmpty) {
        branchOrderCount[resolvedOrderBranchId] =
            (branchOrderCount[resolvedOrderBranchId] ?? 0) + 1;
        branchItemsSold[resolvedOrderBranchId] =
            (branchItemsSold[resolvedOrderBranchId] ?? 0) +
                order.totalItemsCount;
        branchOmzet[resolvedOrderBranchId] =
            (branchOmzet[resolvedOrderBranchId] ?? 0) + order.totalHarga;
        branchNetSales[resolvedOrderBranchId] =
            (branchNetSales[resolvedOrderBranchId] ?? 0) +
                (order.subtotal - order.diskon).clamp(0.0, double.infinity);
        branchHpp[resolvedOrderBranchId] =
            (branchHpp[resolvedOrderBranchId] ?? 0) + orderHpp;
      }
    }
    final labaKotor = penjualanBersih - totalHpp;
    final marginPersen =
        penjualanBersih > 0 ? ((labaKotor / penjualanBersih) * 100) : 0.0;
    final showZeroHppHint = paidOrders.isNotEmpty && totalHpp == 0;

    final branchSummaries = branchId.isEmpty
        ? configuredBranches.map((b) {
            final net = branchNetSales[b.branchId] ?? 0;
            final hpp = branchHpp[b.branchId] ?? 0;
            return _BranchReportSummary(
              branch: b,
              orderCount: branchOrderCount[b.branchId] ?? 0,
              itemsSold: branchItemsSold[b.branchId] ?? 0,
              omzet: branchOmzet[b.branchId] ?? 0,
              hppTotal: hpp,
              labaKotor: net - hpp,
            );
          }).toList()
        : const <_BranchReportSummary>[];

    final topProducts = profitMap.values.toList()
      ..sort((a, b) => b.qtySold.compareTo(a.qtySold));
    final leastMap = <String, _MenuProfitSummary>{
      for (final entry in profitMap.entries) entry.key: entry.value,
    };
    if (paidOrders.isNotEmpty) {
      for (final menu in branchMenus) {
        final key = menu.menuId.isNotEmpty ? menu.menuId : menu.nama;
        leastMap.putIfAbsent(
          key,
          () => _MenuProfitSummary(menuId: key, namaMenu: menu.nama),
        );
      }
    }
    final leastProducts = leastMap.values.toList()
      ..sort((a, b) {
        final byQty = a.qtySold.compareTo(b.qtySold);
        if (byQty != 0) return byQty;
        final byRev = a.revenue.compareTo(b.revenue);
        if (byRev != 0) return byRev;
        return a.namaMenu.compareTo(b.namaMenu);
      });
    final profitRows = profitMap.values.toList()
      ..sort((a, b) => b.grossProfit.compareTo(a.grossProfit));
    final discountedOrders =
        paidOrders.where((o) => o.diskon > 0).toList();
    final chartBuckets = _buildChartBuckets(paidOrders);

    return _ReportComputedSnapshot(
      filteredOrders: filteredOrders,
      paidOrders: paidOrders,
      totalOmzet: totalOmzet,
      penjualanBersih: penjualanBersih,
      totalDiskon: totalDiskon,
      totalItemsSold: totalItemsSold,
      posOrders: posOrders,
      appOrders: appOrders,
      posTotal: posTotal,
      appTotal: appTotal,
      totalTunai: totalTunai,
      totalNonTunai: totalNonTunai,
      totalHpp: totalHpp,
      labaKotor: labaKotor,
      marginPersen: marginPersen,
      showZeroHppHint: showZeroHppHint,
      topProducts: topProducts,
      leastProducts: leastProducts,
      profitRows: profitRows,
      discountedOrders: discountedOrders,
      chartBuckets: chartBuckets,
      branchSummaries: branchSummaries,
    );
  }

  @override
  Widget build(BuildContext context) {
    final snap = _snapshot;
    final configuredBranches = _configuredBranches;
    final isGlobalView = _selectedBranchScope.trim().isEmpty;
    final filteredOrders = snap.filteredOrders;
    final paidOrders = snap.paidOrders;
    final totalOmzet = snap.totalOmzet;
    final totalDiskon = snap.totalDiskon;
    final totalItemsSold = snap.totalItemsSold;
    final posOrders = snap.posOrders;
    final appOrders = snap.appOrders;
    final posTotal = snap.posTotal;
    final appTotal = snap.appTotal;
    final totalTunai = snap.totalTunai;
    final totalNonTunai = snap.totalNonTunai;
    final totalHpp = snap.totalHpp;
    final labaKotor = snap.labaKotor;
    final marginPersen = snap.marginPersen;
    final showZeroHppHint = snap.showZeroHppHint;
    final topProducts = snap.topProducts;
    final leastProducts = snap.leastProducts;
    final profitRows = snap.profitRows;
    final discountedOrders = snap.discountedOrders;
    final chartBuckets = snap.chartBuckets;
    final branchSummaries = snap.branchSummaries;

    return LayoutBuilder(
      builder: (context, viewport) {
        final tableHeight = viewport.maxWidth < 560 ? 800.0 : 760.0;

        final topContent = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Clean Editorial Page Header
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Laporan & HPP',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: PosColors.espresso,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${DateFormatter.dateOnly(_startDate)} – ${DateFormatter.dateOnly(_endDate)} • $_activeScopeLabel',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: PosColors.mutedText,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _exporting
                          ? null
                          : () async {
                              setState(() => _exporting = true);
                              try {
                                await ReportExporter.exportExcelReport(
                                  settings: widget.settings,
                                  orders: filteredOrders,
                                  startDate: _startDate,
                                  endDate: _endDate,
                                  branchLabel: _activeScopeLabel,
                                  guestUserIds: _guestUserIds,
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content:
                                          Text('File Excel (.xlsx) diekspor.'),
                                    ),
                                  );
                                }
                              } finally {
                                if (mounted) setState(() => _exporting = false);
                              }
                            },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: PosColors.sage,
                        backgroundColor: Colors.white,
                        side: BorderSide(
                          color: PosColors.sage.withValues(alpha: 0.4),
                        ),
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      icon: const Icon(Icons.table_chart_outlined, size: 16),
                      label: const Text('Export Excel'),
                    ),
                    FilledButton.icon(
                      onPressed: _exporting
                          ? null
                          : () async {
                              setState(() => _exporting = true);
                              try {
                                await ReportExporter.exportPdfReport(
                                  settings: widget.settings,
                                  orders: filteredOrders,
                                  startDate: _startDate,
                                  endDate: _endDate,
                                  branchLabel: _activeScopeLabel,
                                  guestUserIds: _guestUserIds,
                                );
                              } finally {
                                if (mounted) setState(() => _exporting = false);
                              }
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: PosColors.espresso,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                      label: const Text('Export PDF'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Unified Quiet Control Bar (Branch Scope + Period + Channel)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: PosColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.store_mall_directory_outlined,
                            size: 16,
                            color: PosColors.mutedText,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Cabang',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: PosColors.mutedText,
                            ),
                          ),
                        ],
                      ),
                      _branchScopeChip(
                        label: 'Global (Semua Cabang)',
                        branchId: '',
                        icon: Icons.public_rounded,
                      ),
                      for (int i = 0; i < configuredBranches.length; i++)
                        _branchScopeChip(
                          label: i == 0 &&
                                  !configuredBranches[i]
                                      .nama
                                      .toLowerCase()
                                      .contains('utama')
                              ? '${configuredBranches[i].nama} (Utama)'
                              : configuredBranches[i].nama,
                          branchId: configuredBranches[i].branchId,
                          icon: Icons.storefront_outlined,
                        ),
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
                      _periodChip('Semua data', _ReportPeriodPreset.all),
                      _periodChip('Tahun Ini', _ReportPeriodPreset.thisYear),
                      _periodChip('Bulan Ini', _ReportPeriodPreset.thisMonth),
                      _periodChip('7 hari', _ReportPeriodPreset.last7Days),
                      _periodChip('Hari Ini', _ReportPeriodPreset.today),
                      ActionChip(
                        avatar: const Icon(
                          Icons.date_range_rounded,
                          size: 15,
                          color: PosColors.espresso,
                        ),
                        label: const Text(
                          'Pilih tanggal',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: PosColors.espresso,
                          ),
                        ),
                        backgroundColor: PosColors.softCream,
                        side: const BorderSide(color: PosColors.border),
                        shape: const StadiumBorder(),
                        visualDensity: VisualDensity.compact,
                        onPressed: _pickRange,
                      ),
                      SizedBox(
                        width: 185,
                        child: SearchableKeywordDropdown<_ReportChannelFilter>(
                          value: _channel,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: PosColors.softCream,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide:
                                  const BorderSide(color: PosColors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide:
                                  const BorderSide(color: PosColors.border),
                            ),
                          ),
                          options: const [
                            SearchableKeywordOption(
                              value: _ReportChannelFilter.all,
                              label: 'Semua channel',
                            ),
                            SearchableKeywordOption(
                              value: _ReportChannelFilter.posWeb,
                              label: 'Kasir POS',
                            ),
                            SearchableKeywordOption(
                              value: _ReportChannelFilter.appAndroid,
                              label: 'Aplikasi Android',
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              _tableLazyTimer?.cancel();
                              setState(() {
                                _channel = v;
                                _tableLazyLoading = false;
                                _tableDisplayLimit = _tablePageStep;
                                _snapshot = _computeSnapshot();
                              });
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 4 Balanced KPI Metric Cards (Clean Surfaces + Tabular Figures)
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 900;
                final cards = [
                  _metricKpiCard(
                    title: 'Omzet Bersih',
                    icon: Icons.payments_outlined,
                    accentColor: PosColors.caramel,
                    value: CurrencyFormatter.formatIdr(totalOmzet),
                    subtitle:
                        'Tunai ${CurrencyFormatter.formatIdr(totalTunai)} • Non-Tunai ${CurrencyFormatter.formatIdr(totalNonTunai)}',
                    highlight: true,
                  ),
                  _metricKpiCard(
                    title: 'Estimasi Laba Kotor',
                    icon: Icons.trending_up_rounded,
                    accentColor:
                        labaKotor >= 0 ? PosColors.sage : PosColors.danger,
                    value: CurrencyFormatter.formatIdr(labaKotor),
                    valueColor:
                        labaKotor >= 0 ? PosColors.sage : PosColors.danger,
                    subtitle:
                        'Margin ${marginPersen.toStringAsFixed(1)}% • Diskon ${CurrencyFormatter.formatIdr(totalDiskon)}',
                  ),
                  _metricKpiCard(
                    title: 'Transaksi & Item',
                    icon: Icons.receipt_long_outlined,
                    accentColor: PosColors.espresso,
                    value: '${paidOrders.length} trx',
                    subtitle:
                        '$totalItemsSold item terjual • ${profitRows.length} varian menu',
                  ),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: PosColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.pie_chart_outline_rounded,
                              size: 15,
                              color: PosColors.mutedText,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Modal & Channel',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: PosColors.mutedText,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _kvMini(
                          'Estimasi HPP (Modal)',
                          CurrencyFormatter.formatIdr(totalHpp),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 4),
                          child: Divider(height: 1, color: PosColors.border),
                        ),
                        _channelCompactRow(
                          label: 'Kasir POS',
                          amount: posTotal,
                          count: posOrders.length,
                          dotColor: PosColors.caramel,
                        ),
                        _channelCompactRow(
                          label: 'Aplikasi Android',
                          amount: appTotal,
                          count: appOrders.length,
                          dotColor: PosColors.sage,
                        ),
                      ],
                    ),
                  ),
                ];

                if (isWide) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < cards.length; i++) ...[
                          if (i > 0) const SizedBox(width: 12),
                          Expanded(flex: i == 3 ? 4 : 3, child: cards[i]),
                        ],
                      ],
                    ),
                  );
                }
                final cols = constraints.maxWidth >= 520 ? 2 : 1;
                const gap = 12.0;
                final cardW = (constraints.maxWidth - gap * (cols - 1)) / cols;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: cards
                      .map((c) => SizedBox(width: cardW, child: c))
                      .toList(),
                );
              },
            ),

            if (isGlobalView && branchSummaries.length > 1) ...[
              const SizedBox(height: 14),
              _buildBranchBreakdownCard(
                summaries: branchSummaries,
                totalOmzet: totalOmzet,
              ),
            ],

            if (showZeroHppHint) ...[
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: PosColors.amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: PosColors.amber.withValues(alpha: 0.45),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 17,
                      color: PosColors.amber,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Estimasi HPP masih Rp 0 karena Harga Beli / Satuan pada bahan baku di menu Stok belum diisi (atau resep menu belum terhubung).',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: PosColors.espresso,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),

            // Full-Width Sales Trend Chart + Full-Width 2-Column Product Rankings
            _buildChartCard(chartBuckets),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 780;
                final topProductsCard = _buildTopProductsCard(topProducts);
                final leastProductsCard = _buildLeastProductsCard(
                  leastProducts,
                  scaleMaxQty: topProducts.isEmpty
                      ? 1
                      : math.max(1, topProducts.first.qtySold),
                );
                if (wide) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: topProductsCard),
                        const SizedBox(width: 14),
                        Expanded(child: leastProductsCard),
                      ],
                    ),
                  );
                }
                return Column(
                  children: [
                    topProductsCard,
                    const SizedBox(height: 12),
                    leastProductsCard,
                  ],
                );
              },
            ),
          ],
        );

        final tableCard = Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PosColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _tableTabChip('Detail penjualan', 0),
                        _tableTabChip('Rekap per produk & HPP', 1),
                        _tableTabChip('Diskon (${discountedOrders.length})', 2),
                      ],
                    ),
                    Text(
                      _detailTab == 0
                          ? '${filteredOrders.length} baris'
                          : _detailTab == 1
                              ? '${profitRows.length} produk'
                              : '${discountedOrders.length} baris',
                      style: const TextStyle(
                        fontSize: 12,
                        color: PosColors.mutedText,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: PosColors.border),
              Expanded(
                child: _detailTab == 0
                    ? _buildDetailSalesTable(filteredOrders)
                    : _detailTab == 1
                        ? _buildProductHppTable(profitRows)
                        : _buildDetailSalesTable(discountedOrders),
              ),
            ],
          ),
        );

        final activeRowCount = _detailTab == 0
            ? filteredOrders.length
            : _detailTab == 1
                ? profitRows.length
                : discountedOrders.length;
        final effectiveTableHeight =
            activeRowCount == 0 ? 220.0 : tableHeight;

        return ListView(
          controller: _pageFallbackCtrl,
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          children: [
            topContent,
            const SizedBox(height: 16),
            SizedBox(height: effectiveTableHeight, child: tableCard),
          ],
        );
      },
    );
  }

  Widget _branchScopeChip({
    required String label,
    required String branchId,
    required IconData icon,
  }) {
    final selected = _selectedBranchScope.trim() == branchId.trim();
    return ChoiceChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 15,
            color: selected ? Colors.white : PosColors.caramel,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? Colors.white : PosColors.espresso,
            ),
          ),
        ],
      ),
      selected: selected,
      showCheckmark: false,
      selectedColor: PosColors.espresso,
      backgroundColor: Colors.white,
      shape: const StadiumBorder(),
      side: BorderSide(
        color: selected ? PosColors.espresso : PosColors.border,
      ),
      visualDensity: VisualDensity.compact,
      onSelected: (_) => _selectBranchScope(branchId),
    );
  }

  Widget _buildBranchBreakdownCard({
    required List<_BranchReportSummary> summaries,
    required double totalOmzet,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.bar_chart_rounded,
                size: 16,
                color: PosColors.caramel,
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'RINGKASAN PER CABANG (KLIK UNTUK FILTER)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: PosColors.mutedText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, c) {
              final cols = c.maxWidth >= 780
                  ? math.min(summaries.length, 3)
                  : c.maxWidth >= 460
                      ? 2
                      : 1;
              const gap = 10.0;
              final itemW = (c.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: summaries.map((s) {
                  final share = totalOmzet > 0
                      ? (s.omzet / totalOmzet).clamp(0.0, 1.0)
                      : 0.0;
                  final sharePct = (share * 100).toStringAsFixed(0);
                  return SizedBox(
                    width: itemW,
                    child: Material(
                      color: PosColors.softCream,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _selectBranchScope(s.branch.branchId),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: PosColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      s.branch.nama,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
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
                                      color: PosColors.caramel
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '$sharePct%',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.caramel,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                CurrencyFormatter.formatIdr(s.omzet),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: PosColors.espresso,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${s.orderCount} transaksi • ${s.itemsSold} item • Laba ${CurrencyFormatter.formatIdr(s.labaKotor)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: PosColors.mutedText,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  value: share,
                                  minHeight: 5,
                                  backgroundColor: PosColors.border,
                                  valueColor: const AlwaysStoppedAnimation(
                                    PosColors.caramel,
                                  ),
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
    );
  }

  Widget _periodChip(String label, _ReportPeriodPreset preset) {
    final selected = _period == preset;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          color: selected ? Colors.white : PosColors.espresso,
        ),
      ),
      selected: selected,
      selectedColor: PosColors.espresso,
      backgroundColor: Colors.white,
      shape: const StadiumBorder(),
      side: BorderSide(
        color: selected ? PosColors.espresso : PosColors.border,
      ),
      visualDensity: VisualDensity.compact,
      onSelected: (_) => _applyPreset(preset),
    );
  }

  Widget _metricKpiCard({
    required String title,
    required IconData icon,
    required Color accentColor,
    required String value,
    required String subtitle,
    Color? valueColor,
    bool highlight = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: highlight ? const Color(0xFFFFFBF7) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highlight
              ? PosColors.caramel.withValues(alpha: 0.45)
              : PosColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 15, color: accentColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: PosColors.mutedText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: valueColor ?? PosColors.espresso,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              color: PosColors.mutedText,
              fontWeight: FontWeight.w500,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kvMini(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                color: PosColors.mutedText,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: valueColor ?? PosColors.espresso,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _channelCompactRow({
    required String label,
    required double amount,
    required int count,
    required Color dotColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                color: PosColors.mutedText,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Text(
            '${CurrencyFormatter.formatIdr(amount)} ($count)',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 11.5,
              color: PosColors.espresso,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptySectionState({
    required IconData icon,
    required String message,
  }) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: PosColors.softCream,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: PosColors.mutedText),
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: PosColors.mutedText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChartCard(List<_ChartBucket> buckets) {
    final rawMax = buckets.isEmpty
        ? 0.0
        : buckets.map((b) => b.total).reduce((a, b) => math.max(a, b));
    final niceMax = _niceChartMax(rawMax);
    final avgTotal = buckets.isEmpty
        ? 0.0
        : buckets.fold<double>(0, (s, b) => s + b.total) / buckets.length;
    int peakIndex = -1;
    if (buckets.isNotEmpty) {
      peakIndex = 0;
      for (int i = 1; i < buckets.length; i++) {
        if (buckets[i].total > buckets[peakIndex].total) {
          peakIndex = i;
        }
      }
    }
    final activeHover = _hoveredChartIndex != null &&
            _hoveredChartIndex! >= 0 &&
            _hoveredChartIndex! < buckets.length
        ? _hoveredChartIndex
        : null;

    const chartBodyHeight = 204.0;
    const topLabelSpace = 24.0;
    const plotHeight = 138.0;
    const slotWidth = 58.0;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tren Penjualan',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: PosColors.espresso,
                      ),
                    ),
                    if (buckets.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Rata-rata ${_compactAmount(avgTotal)} • Tertinggi ${_compactAmount(buckets[peakIndex].total)} (${buckets[peakIndex].label})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: PosColors.mutedText,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (buckets.isNotEmpty) ...[
                const SizedBox(width: 10),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _chartLegendItem(
                      color: PosColors.espresso,
                      label: 'Tertinggi',
                    ),
                    if (buckets.length >= 2) ...[
                      const SizedBox(width: 10),
                      _chartLegendItem(
                        color: PosColors.caramel,
                        label: 'Rata-rata',
                        dashed: true,
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: chartBodyHeight,
            child: buckets.isEmpty
                ? _buildEmptySectionState(
                    icon: Icons.bar_chart_rounded,
                    message: 'Belum ada transaksi lunas pada periode ini',
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Fixed Left Y-Axis Scale
                      SizedBox(
                        width: 48,
                        height: chartBodyHeight,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            for (int t = 0; t <= 3; t++)
                              Positioned(
                                right: 8,
                                top: topLabelSpace +
                                    (plotHeight * t / 3) -
                                    7,
                                child: Text(
                                  t == 3
                                      ? '0'
                                      : _compactAmount(
                                          niceMax * (3 - t) / 3,
                                        ),
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: PosColors.mutedText,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      // Scrollable Bar Plot with Gridlines & Average Reference Line
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final totalBarsWidth =
                                buckets.length * slotWidth + 20.0;
                            final isScrollable =
                                totalBarsWidth > constraints.maxWidth;
                            final avgRatio = niceMax > 0
                                ? (avgTotal / niceMax).clamp(0.0, 1.0)
                                : 0.0;

                            return Stack(
                              children: [
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: CustomPaint(
                                      painter: _SalesBarGridPainter(
                                        topOffset: topLabelSpace,
                                        plotHeight: plotHeight,
                                        gridColor: PosColors.border,
                                        baselineColor: const Color(0xFFD9CBB8),
                                        avgRatio: buckets.length >= 2 &&
                                                avgTotal > 0
                                            ? avgRatio
                                            : null,
                                        avgColor: PosColors.caramel
                                            .withValues(alpha: 0.55),
                                      ),
                                    ),
                                  ),
                                ),
                                Listener(
                                  onPointerSignal: (signal) {
                                    if (signal is PointerScrollEvent &&
                                        signal.scrollDelta.dy != 0 &&
                                        _chartScrollCtrl.hasClients &&
                                        _chartScrollCtrl
                                                .position.maxScrollExtent >
                                            0) {
                                      GestureBinding
                                          .instance.pointerSignalResolver
                                          .register(signal, (event) {
                                        if (event is! PointerScrollEvent ||
                                            !_chartScrollCtrl.hasClients) {
                                          return;
                                        }
                                        final delta =
                                            event.scrollDelta.dy != 0
                                                ? event.scrollDelta.dy
                                                : event.scrollDelta.dx;
                                        final base = _chartTargetOffset ??
                                            _chartScrollCtrl.offset;
                                        final target = (base + delta).clamp(
                                          0.0,
                                          _chartScrollCtrl
                                              .position.maxScrollExtent,
                                        );
                                        _chartTargetOffset = target;
                                        _chartScrollCtrl.animateTo(
                                          target,
                                          duration:
                                              const Duration(milliseconds: 120),
                                          curve: Curves.easeOutCubic,
                                        );
                                      });
                                    }
                                  },
                                  child: ScrollConfiguration(
                                    behavior: ScrollConfiguration.of(context)
                                        .copyWith(
                                      scrollbars: false,
                                      dragDevices: {
                                        PointerDeviceKind.touch,
                                        PointerDeviceKind.mouse,
                                        PointerDeviceKind.trackpad,
                                        PointerDeviceKind.stylus,
                                      },
                                    ),
                                    child: ScrollbarTheme(
                                      data: ScrollbarThemeData(
                                        thickness:
                                            const WidgetStatePropertyAll(4),
                                        radius: const Radius.circular(999),
                                        thumbColor: WidgetStatePropertyAll(
                                          PosColors.caramel
                                              .withValues(alpha: 0.30),
                                        ),
                                        trackColor:
                                            const WidgetStatePropertyAll(
                                          Colors.transparent,
                                        ),
                                        trackBorderColor:
                                            const WidgetStatePropertyAll(
                                          Colors.transparent,
                                        ),
                                      ),
                                      child: Scrollbar(
                                        controller: _chartScrollCtrl,
                                        thumbVisibility: isScrollable,
                                        interactive: true,
                                        child: SingleChildScrollView(
                                          controller: _chartScrollCtrl,
                                          scrollDirection: Axis.horizontal,
                                          padding: const EdgeInsets.only(
                                            left: 4,
                                            right: 16,
                                            bottom: 12,
                                          ),
                                          child: ConstrainedBox(
                                            constraints: BoxConstraints(
                                              minWidth: math.max(
                                                0,
                                                constraints.maxWidth - 20,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisAlignment: isScrollable
                                                  ? MainAxisAlignment.start
                                                  : MainAxisAlignment
                                                      .spaceEvenly,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.end,
                                              children: List.generate(
                                                buckets.length,
                                                (index) {
                                                  final b = buckets[index];
                                                  final isPeak =
                                                      index == peakIndex &&
                                                          b.total > 0;
                                                  final isHovered =
                                                      activeHover == index;
                                                  final ratio = niceMax > 0
                                                      ? (b.total / niceMax)
                                                          .clamp(0.0, 1.0)
                                                      : 0.0;
                                                  final barHeight = b.total <= 0
                                                      ? 0.0
                                                      : math.max(
                                                          8.0,
                                                          plotHeight * ratio,
                                                        );

                                                  final Gradient barGradient =
                                                      isHovered
                                                          ? const LinearGradient(
                                                              begin: Alignment
                                                                  .topCenter,
                                                              end: Alignment
                                                                  .bottomCenter,
                                                              colors: [
                                                                Color(
                                                                    0xFF3E2417),
                                                                Color(
                                                                    0xFF6B3E26),
                                                              ],
                                                            )
                                                          : isPeak
                                                              ? const LinearGradient(
                                                                  begin: Alignment
                                                                      .topCenter,
                                                                  end: Alignment
                                                                      .bottomCenter,
                                                                  colors: [
                                                                    PosColors
                                                                        .espresso,
                                                                    PosColors
                                                                        .caramel,
                                                                  ],
                                                                )
                                                              : const LinearGradient(
                                                                  begin: Alignment
                                                                      .topCenter,
                                                                  end: Alignment
                                                                      .bottomCenter,
                                                                  colors: [
                                                                    PosColors
                                                                        .caramel,
                                                                    Color(
                                                                        0xFFD89763),
                                                                  ],
                                                                );

                                                  return MouseRegion(
                                                    cursor: SystemMouseCursors
                                                        .click,
                                                    onEnter: (_) {
                                                      if (_hoveredChartIndex !=
                                                          index) {
                                                        setState(() =>
                                                            _hoveredChartIndex =
                                                                index);
                                                      }
                                                    },
                                                    onExit: (_) {
                                                      if (_hoveredChartIndex ==
                                                          index) {
                                                        setState(() =>
                                                            _hoveredChartIndex =
                                                                null);
                                                      }
                                                    },
                                                    child: GestureDetector(
                                                      onTap: () {
                                                        setState(() {
                                                          _hoveredChartIndex =
                                                              _hoveredChartIndex ==
                                                                      index
                                                                  ? null
                                                                  : index;
                                                        });
                                                      },
                                                      child: Tooltip(
                                                        message:
                                                            '${b.label} • ${CurrencyFormatter.formatIdr(b.total)}',
                                                        waitDuration:
                                                            const Duration(
                                                          milliseconds: 220,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color:
                                                              PosColors.espresso,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(8),
                                                        ),
                                                        textStyle:
                                                            const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                        child: SizedBox(
                                                          width: slotWidth,
                                                          height:
                                                              chartBodyHeight -
                                                                  12,
                                                          child: Column(
                                                            mainAxisAlignment:
                                                                MainAxisAlignment
                                                                    .end,
                                                            children: [
                                                              SizedBox(
                                                                width:
                                                                    slotWidth,
                                                                height:
                                                                    topLabelSpace +
                                                                        plotHeight,
                                                                child: Stack(
                                                                  alignment:
                                                                      Alignment
                                                                          .bottomCenter,
                                                                  clipBehavior:
                                                                      Clip.none,
                                                                  children: [
                                                                    // Subtle full-height bar track
                                                                    Container(
                                                                      width: 26,
                                                                      height:
                                                                          plotHeight,
                                                                      decoration:
                                                                          BoxDecoration(
                                                                        color: isHovered
                                                                            ? PosColors.caramel.withValues(alpha: 0.08)
                                                                            : PosColors.softCream.withValues(alpha: 0.72),
                                                                        borderRadius:
                                                                            const BorderRadius.vertical(
                                                                          top: Radius.circular(8),
                                                                        ),
                                                                      ),
                                                                    ),
                                                                    // Actual Data Bar
                                                                    AnimatedContainer(
                                                                      duration:
                                                                          const Duration(
                                                                        milliseconds:
                                                                            180,
                                                                      ),
                                                                      curve: Curves
                                                                          .easeOutCubic,
                                                                      width: isHovered
                                                                          ? 28
                                                                          : 26,
                                                                      height:
                                                                          barHeight,
                                                                      decoration:
                                                                          BoxDecoration(
                                                                        gradient:
                                                                            barGradient,
                                                                        borderRadius:
                                                                            const BorderRadius.vertical(
                                                                          top: Radius.circular(8),
                                                                        ),
                                                                        boxShadow: isHovered ||
                                                                                isPeak
                                                                            ? [
                                                                                BoxShadow(
                                                                                  color: (isHovered ? PosColors.espresso : PosColors.caramel).withValues(alpha: 0.22),
                                                                                  blurRadius: 8,
                                                                                  offset: const Offset(0, 3),
                                                                                ),
                                                                              ]
                                                                            : null,
                                                                      ),
                                                                    ),
                                                                    // Value label floating directly above bar
                                                                    Positioned(
                                                                      bottom:
                                                                          barHeight +
                                                                              4,
                                                                      child:
                                                                          AnimatedContainer(
                                                                        duration:
                                                                            const Duration(milliseconds: 160),
                                                                        padding: isHovered ||
                                                                                isPeak
                                                                            ? const EdgeInsets.symmetric(
                                                                                horizontal: 5,
                                                                                vertical: 1.5,
                                                                              )
                                                                            : EdgeInsets.zero,
                                                                        decoration:
                                                                            BoxDecoration(
                                                                          color: isHovered
                                                                              ? PosColors.espresso
                                                                              : isPeak
                                                                                  ? PosColors.softCream
                                                                                  : Colors.transparent,
                                                                          borderRadius:
                                                                              BorderRadius.circular(5),
                                                                          border: isPeak && !isHovered
                                                                              ? Border.all(
                                                                                  color: PosColors.caramel.withValues(alpha: 0.35),
                                                                                )
                                                                              : null,
                                                                        ),
                                                                        child:
                                                                            Text(
                                                                          _compactAmount(
                                                                              b.total),
                                                                          maxLines:
                                                                              1,
                                                                          overflow:
                                                                              TextOverflow.ellipsis,
                                                                          style:
                                                                              TextStyle(
                                                                            fontSize:
                                                                                9.5,
                                                                            fontWeight:
                                                                                FontWeight.w700,
                                                                            color: isHovered
                                                                                ? Colors.white
                                                                                : isPeak
                                                                                    ? PosColors.espresso
                                                                                    : PosColors.espresso.withValues(alpha: 0.72),
                                                                            fontFeatures: const [
                                                                              FontFeature.tabularFigures(),
                                                                            ],
                                                                          ),
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ],
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                  height: 6),
                                                              Container(
                                                                height: 22,
                                                                alignment:
                                                                    Alignment
                                                                        .center,
                                                                padding:
                                                                    const EdgeInsets
                                                                        .symmetric(
                                                                  horizontal: 5,
                                                                ),
                                                                decoration:
                                                                    BoxDecoration(
                                                                  color: isHovered
                                                                      ? PosColors
                                                                          .caramel
                                                                          .withValues(
                                                                              alpha:
                                                                                  0.14)
                                                                      : isPeak
                                                                          ? PosColors
                                                                              .softCream
                                                                          : Colors
                                                                              .transparent,
                                                                  borderRadius:
                                                                      BorderRadius
                                                                          .circular(
                                                                              6),
                                                                ),
                                                                child: Text(
                                                                  b.label,
                                                                  maxLines: 1,
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis,
                                                                  style:
                                                                      TextStyle(
                                                                    fontSize:
                                                                        10.5,
                                                                    fontWeight: isHovered ||
                                                                            isPeak
                                                                        ? FontWeight
                                                                            .w700
                                                                        : FontWeight
                                                                            .w500,
                                                                    color: isHovered ||
                                                                            isPeak
                                                                        ? PosColors
                                                                            .espresso
                                                                        : PosColors
                                                                            .mutedText,
                                                                    fontFeatures: const [
                                                                      FontFeature
                                                                          .tabularFigures(),
                                                                    ],
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (isScrollable)
                                  Positioned(
                                    right: 0,
                                    top: 0,
                                    bottom: 12,
                                    width: 24,
                                    child: IgnorePointer(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.centerLeft,
                                            end: Alignment.centerRight,
                                            colors: [
                                              Colors.white
                                                  .withValues(alpha: 0.0),
                                              Colors.white,
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _chartLegendItem({
    required Color color,
    required String label,
    bool dashed = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dashed)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 5, height: 2, color: color),
              const SizedBox(width: 2),
              Container(width: 5, height: 2, color: color),
            ],
          )
        else
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: PosColors.mutedText,
          ),
        ),
      ],
    );
  }

  Widget _buildTopProductsCard(List<_MenuProfitSummary> topProducts) {
    final topList = topProducts.take(5).toList();
    final maxQty = topList.isEmpty ? 1 : math.max(1, topList.first.qtySold);
    return _buildProductRankingCard(
      title: 'PRODUK TERLARIS',
      items: topList,
      scaleMaxQty: maxQty,
      barColor: PosColors.sage.withValues(alpha: 0.55),
      emptyText: 'Belum ada produk terjual.',
    );
  }

  Widget _buildLeastProductsCard(
    List<_MenuProfitSummary> leastProducts, {
    required int scaleMaxQty,
  }) {
    return _buildProductRankingCard(
      title: 'PRODUK PALING TIDAK TERLARIS',
      items: leastProducts.take(5).toList(),
      scaleMaxQty: scaleMaxQty,
      barColor: PosColors.amber.withValues(alpha: 0.65),
      rankBgColor: PosColors.amber.withValues(alpha: 0.14),
      rankTextColor: PosColors.amber,
      emptyText: 'Belum ada produk terjual.',
    );
  }

  Widget _buildProductRankingCard({
    required String title,
    required List<_MenuProfitSummary> items,
    required int scaleMaxQty,
    required Color barColor,
    required String emptyText,
    Color rankBgColor = PosColors.softCream,
    Color rankTextColor = PosColors.espresso,
  }) {
    final safeMaxQty = math.max(1, scaleMaxQty);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
              color: PosColors.espresso,
            ),
          ),
          const SizedBox(height: 14),
          if (items.isEmpty)
            SizedBox(
              height: 148,
              child: _buildEmptySectionState(
                icon: Icons.local_cafe_outlined,
                message: emptyText,
              ),
            )
          else
            ...items.asMap().entries.map((entry) {
              final idx = entry.key;
              final rank = idx + 1;
              final isLast = idx == items.length - 1;
              final item = entry.value;
              final ratio = item.qtySold <= 0
                  ? 0.0
                  : (item.qtySold / safeMaxQty).clamp(0.08, 1.0);
              return Padding(
                padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: rankBgColor,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$rank',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: rankTextColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.namaMenu,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: PosColors.espresso,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                '${item.qtySold}x • ${CurrencyFormatter.formatIdr(item.revenue)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.mutedText,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: ratio,
                              minHeight: 6,
                              backgroundColor: PosColors.softCream,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                barColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _tableTabChip(String label, int idx) {
    final selected = _detailTab == idx;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          color: selected ? Colors.white : PosColors.espresso,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      selectedColor: PosColors.espresso,
      backgroundColor: Colors.white,
      shape: const StadiumBorder(),
      side: BorderSide(
        color: selected ? PosColors.espresso : PosColors.border,
      ),
      visualDensity: VisualDensity.compact,
      onSelected: (_) {
        _tableLazyTimer?.cancel();
        setState(() {
          _detailTab = idx;
          _tableLazyLoading = false;
          _tableDisplayLimit = _tablePageStep;
        });
      },
    );
  }

  Widget _buildScrollableTable({
    required List<_TableCol> columns,
    required int rowCount,
    required List<Widget> Function(int index) rowBuilder,
    required String emptyText,
  }) {
    if (rowCount == 0) {
      return _buildEmptySectionState(
        icon: Icons.receipt_long_outlined,
        message: emptyText,
      );
    }

    final visibleCount = math.min(_tableDisplayLimit, rowCount);
    final remaining = (rowCount - visibleCount).clamp(0, rowCount);
    final hasMore = remaining > 0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 960;
        final hPad = isCompact ? 12.0 : 16.0;
        final colGap = isCompact ? 6.0 : 8.0;
        const indexColWidth = 34.0;
        final fallbackMinWidth = indexColWidth +
            columns.fold<double>(0, (sum, c) => sum + c.minWidth) +
            (hPad * 2);
        // Fit the full table inside available width on tablet/PC (>= 640px)
        // so all columns are visible without horizontal scrolling.
        final effectiveWidth = constraints.maxWidth >= 640
            ? constraints.maxWidth
            : math.max(constraints.maxWidth, fallbackMinWidth);
        final needsHorizScroll = effectiveWidth > constraints.maxWidth + 0.5;

        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            scrollbars: false,
            dragDevices: {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
              PointerDeviceKind.stylus,
            },
          ),
          child: Scrollbar(
            controller: _tableHorizCtrl,
            thumbVisibility: needsHorizScroll,
            interactive: true,
            child: SingleChildScrollView(
              controller: _tableHorizCtrl,
              scrollDirection: Axis.horizontal,
              physics: needsHorizScroll
                  ? null
                  : const NeverScrollableScrollPhysics(),
              child: SizedBox(
                width: effectiveWidth,
                height: constraints.maxHeight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Sticky Quiet Table Column Header
                    Container(
                      color: PosColors.softCream,
                      padding: EdgeInsets.symmetric(
                        horizontal: hPad,
                        vertical: 11,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: indexColWidth,
                            child: Text(
                              '#',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: PosColors.mutedText,
                              ),
                            ),
                          ),
                          ...List.generate(columns.length, (cIdx) {
                            final col = columns[cIdx];
                            final isLast = cIdx == columns.length - 1;
                            return Expanded(
                              flex: col.flex,
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: isLast ? 0 : colGap,
                                ),
                                child: Text(
                                  col.label,
                                  textAlign: col.alignRight
                                      ? TextAlign.right
                                      : TextAlign.left,
                                  softWrap: true,
                                  maxLines: 2,
                                  style: TextStyle(
                                    fontSize: isCompact ? 10.5 : 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.3,
                                    color: PosColors.mutedText,
                                  ),
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    // Independently Scrollable Table Body (Lazy Row Builder + Auto Lazy Load)
                    Expanded(
                      child: NotificationListener<ScrollNotification>(
                        onNotification: (notification) {
                          if (hasMore &&
                              !_tableLazyLoading &&
                              notification.metrics.axis == Axis.vertical &&
                              notification.metrics.maxScrollExtent > 0 &&
                              notification.metrics.extentAfter <= 120) {
                            _scheduleTableLazyLoad();
                          }
                          return false;
                        },
                        child: Scrollbar(
                          controller: _tableVertCtrl,
                          thumbVisibility: true,
                          interactive: true,
                          child: ListView.separated(
                            controller: _tableVertCtrl,
                            scrollCacheExtent:
                                const ScrollCacheExtent.pixels(200),
                            padding: EdgeInsets.zero,
                            itemCount: visibleCount + (hasMore ? 1 : 0),
                            separatorBuilder: (_, _) => const Divider(height: 1),
                            itemBuilder: (_, idx) {
                              if (idx >= visibleCount) {
                                return InkWell(
                                  onTap: _loadNextTableBatch,
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 18,
                                      horizontal: 20,
                                    ),
                                    alignment: Alignment.center,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (_tableLazyLoading) ...[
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
                                          _tableLazyLoading
                                              ? 'Memuat data berikutnya ($remaining lagi)...'
                                              : 'Tampilkan lebih banyak ($remaining lagi)',
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: PosColors.caramel,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }
                              final cells = rowBuilder(idx);
                              return HoverDataRow(
                                key: ValueKey('report_row_$idx'),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 62,
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: hPad,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SizedBox(
                                          width: indexColWidth,
                                          child: Text(
                                            '${idx + 1}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              color: PosColors.mutedText,
                                            ),
                                          ),
                                        ),
                                        ...List.generate(columns.length, (cIdx) {
                                          final col = columns[cIdx];
                                          final isLast =
                                              cIdx == columns.length - 1;
                                          return Expanded(
                                            flex: col.flex,
                                            child: Padding(
                                              padding: EdgeInsets.only(
                                                right: isLast ? 0 : colGap,
                                              ),
                                              child: Align(
                                                alignment: col.alignRight
                                                    ? Alignment.topRight
                                                    : Alignment.topLeft,
                                                child: cells[cIdx],
                                              ),
                                            ),
                                          );
                                        }),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Set<String> get _guestUserIds =>
      widget.users.where((u) => u.isGuest).map((u) => u.uid).toSet();

  Widget _buildDetailSalesTable(List<OrderModel> orders) {
    const columns = [
      _TableCol(label: 'NO. ORDER', flex: 19, minWidth: 95),
      _TableCol(label: 'WAKTU', flex: 14, minWidth: 72),
      _TableCol(label: 'PELANGGAN', flex: 16, minWidth: 80),
      _TableCol(label: 'ITEM', flex: 26, minWidth: 120),
      _TableCol(label: 'DISKON', flex: 10, minWidth: 55, alignRight: true),
      _TableCol(label: 'TOTAL', flex: 12, minWidth: 68, alignRight: true),
      _TableCol(label: 'CARA BAYAR', flex: 12, minWidth: 68),
      _TableCol(label: 'VIA', flex: 10, minWidth: 58),
      _TableCol(label: 'STATUS', flex: 9, minWidth: 50),
    ];

    return _buildScrollableTable(
      columns: columns,
      rowCount: orders.length,
      emptyText: 'Tidak ada transaksi pada filter ini.',
      rowBuilder: (idx) {
        final o = orders[idx];
        final isPaid = o.statusBayar == PaymentStatus.lunas;
        final statusColor = isPaid ? PosColors.sage : PosColors.amber;
        return [
          Text(
            o.orderNumber,
            softWrap: true,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            DateFormatter.dateTime(o.createdAt),
            softWrap: true,
            style: const TextStyle(
              fontSize: 12.5,
              color: PosColors.mutedText,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            o.reportCustomerLabel(guestUserIds: _guestUserIds),
            softWrap: true,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
          ),
          Text(
            o.items.map((e) => '${e.qty}x ${e.namaMenu}').join(', '),
            softWrap: true,
            style: const TextStyle(fontSize: 12.5),
          ),
          Text(
            o.diskon > 0 ? CurrencyFormatter.formatIdr(o.diskon) : '-',
            softWrap: true,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12.5,
              color: o.diskon > 0 ? PosColors.danger : PosColors.mutedText,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            CurrencyFormatter.formatIdr(o.totalHarga),
            softWrap: true,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            o.metodeBayar.label,
            softWrap: true,
            style: const TextStyle(fontSize: 12.5),
          ),
          Text(
            o.tipeOrder.label,
            softWrap: true,
            style: const TextStyle(fontSize: 12.5, color: PosColors.mutedText),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              o.statusBayar.label,
              softWrap: true,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
          ),
        ];
      },
    );
  }

  Widget _buildProductHppTable(List<_MenuProfitSummary> profitRows) {
    const columns = [
      _TableCol(label: 'NAMA MENU', flex: 28, minWidth: 140),
      _TableCol(label: 'TERJUAL', flex: 10, minWidth: 62, alignRight: true),
      _TableCol(
        label: 'PENDAPATAN ITEM',
        flex: 16,
        minWidth: 92,
        alignRight: true,
      ),
      _TableCol(
        label: 'ESTIMASI HPP',
        flex: 15,
        minWidth: 88,
        alignRight: true,
      ),
      _TableCol(label: 'LABA KOTOR', flex: 15, minWidth: 88, alignRight: true),
      _TableCol(label: 'MARGIN', flex: 10, minWidth: 62, alignRight: true),
    ];

    return _buildScrollableTable(
      columns: columns,
      rowCount: profitRows.length,
      emptyText: 'Belum ada data penjualan produk.',
      rowBuilder: (idx) {
        final r = profitRows[idx];
        return [
          Text(
            r.namaMenu,
            softWrap: true,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
          Text(
            '${r.qtySold}x',
            softWrap: true,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 12.5,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            CurrencyFormatter.formatIdr(r.revenue),
            softWrap: true,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 12.5,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            CurrencyFormatter.formatIdr(r.hppTotal),
            softWrap: true,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 12.5,
              color: PosColors.mutedText,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            CurrencyFormatter.formatIdr(r.grossProfit),
            softWrap: true,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              color: r.grossProfit >= 0 ? PosColors.sage : PosColors.danger,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            '${r.marginPercent.toStringAsFixed(1)}%',
            softWrap: true,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ];
      },
    );
  }
}

class _SalesBarGridPainter extends CustomPainter {
  const _SalesBarGridPainter({
    required this.topOffset,
    required this.plotHeight,
    required this.gridColor,
    required this.baselineColor,
    required this.avgColor,
    this.avgRatio,
  });

  final double topOffset;
  final double plotHeight;
  final Color gridColor;
  final Color baselineColor;
  final Color avgColor;
  final double? avgRatio;

  void _drawDashedLine(
    Canvas canvas,
    double y,
    double width,
    Paint paint, {
    double dash = 4,
    double gap = 4,
  }) {
    double x = 0;
    while (x < width) {
      final endX = math.min(x + dash, width);
      canvas.drawLine(Offset(x, y), Offset(endX, y), paint);
      x += dash + gap;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    // 3 dashed horizontal guide lines (100%, 66.7%, 33.3%)
    for (int t = 0; t < 3; t++) {
      final y = topOffset + (plotHeight * t / 3);
      _drawDashedLine(canvas, y, size.width, gridPaint, dash: 3, gap: 4);
    }

    // Crisp baseline at 0%
    final baselineY = topOffset + plotHeight;
    final baselinePaint = Paint()
      ..color = baselineColor
      ..strokeWidth = 1.2;
    canvas.drawLine(
      Offset(0, baselineY),
      Offset(size.width, baselineY),
      baselinePaint,
    );

    // Optional dashed average reference line
    if (avgRatio != null) {
      final avgY = topOffset + plotHeight * (1 - avgRatio!.clamp(0.0, 1.0));
      final avgPaint = Paint()
        ..color = avgColor
        ..strokeWidth = 1.25;
      _drawDashedLine(canvas, avgY, size.width, avgPaint, dash: 5, gap: 4);
    }
  }

  @override
  bool shouldRepaint(covariant _SalesBarGridPainter oldDelegate) {
    return oldDelegate.topOffset != topOffset ||
        oldDelegate.plotHeight != plotHeight ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.baselineColor != baselineColor ||
        oldDelegate.avgRatio != avgRatio ||
        oldDelegate.avgColor != avgColor;
  }
}

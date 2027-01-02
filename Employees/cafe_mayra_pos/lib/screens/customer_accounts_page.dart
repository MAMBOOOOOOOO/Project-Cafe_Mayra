import 'dart:convert';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../services/report_downloader_stub.dart'
    if (dart.library.js_interop) '../services/report_downloader_web.dart';
import '../services/report_exporter.dart';
import '../theme/pos_theme.dart';
import '../widgets/pos_action_button.dart';
import '../widgets/staggered_entrance.dart';

enum _CustomerFilter {
  semua('Semua'),
  top10('Top 10 Belanja'),
  repeatOrder('Repeat order'),
  sekaliBeli('Sekali beli'),
  baruDiAplikasi('Baru di aplikasi');

  const _CustomerFilter(this.label);
  final String label;
}

enum _CustomerSort {
  belanjaTerbesar('Belanja terbesar'),
  palingSering('Paling sering'),
  terakhirBeli('Terakhir beli'),
  abjad('A-Z');

  const _CustomerSort(this.label);
  final String label;
}

class _CustomerSummaryRow {
  const _CustomerSummaryRow({
    required this.key,
    required this.name,
    required this.whatsapp,
    required this.email,
    required this.segment,
    required this.isAppUser,
    required this.uid,
    required this.photoUrl,
    required this.orderCount,
    required this.itemCount,
    required this.totalSpend,
    required this.lastOrderDate,
    required this.topItemName,
    required this.orders,
  });

  final String key;
  final String name;
  final String whatsapp;
  final String email;
  final String segment;
  final bool isAppUser;
  final String? uid;
  final String photoUrl;
  final int orderCount;
  final int itemCount;
  final double totalSpend;
  final DateTime? lastOrderDate;
  final String topItemName;
  final List<OrderModel> orders;

  bool get isRepeat => orderCount >= 2;
  bool get isNewInApp => isAppUser && orderCount == 0;
}

class _CustomerMetricsSnapshot {
  const _CustomerMetricsSnapshot({
    required this.rows,
    required this.top10Rows,
    required this.rankByKey,
    required this.totalCustomers,
    required this.repeatCustomers,
    required this.repeatPercent,
    required this.avgSpend,
    required this.totalSpend,
  });

  final List<_CustomerSummaryRow> rows;
  final List<_CustomerSummaryRow> top10Rows;
  final Map<String, int> rankByKey;
  final int totalCustomers;
  final int repeatCustomers;
  final int repeatPercent;
  final double avgSpend;
  final double totalSpend;
}

class CustomerAccountsPage extends StatefulWidget {
  const CustomerAccountsPage({
    super.key,
    required this.orders,
    this.users = const [],
    this.currentUser,
    this.authService,
    this.settings = const CafeSettings(),
    this.onExportPdf,
  });

  final List<OrderModel> orders;
  final List<AppUser> users;
  final AppUser? currentUser;
  final AuthService? authService;
  final CafeSettings settings;
  final Future<void> Function(
    List<CustomerReportEntry> allRows,
    List<CustomerReportEntry> topSpenders,
  )? onExportPdf;

  @override
  State<CustomerAccountsPage> createState() => _CustomerAccountsPageState();
}

class _CustomerAccountsPageState extends State<CustomerAccountsPage> {
  static final DateFormat _shortDateFmt = DateFormat('dd MMM yyyy');
  static const List<Color> _avatarBgColors = [
    Color(0xFFF3E8FF),
    Color(0xFFEDE9FE),
    Color(0xFFFEF3C7),
    Color(0xFFFFEDD5),
    Color(0xFFE0F2FE),
    Color(0xFFDCFCE7),
    Color(0xFFFCE7F3),
  ];
  static const List<Color> _avatarFgColors = [
    Color(0xFF6B21A8),
    Color(0xFF5B21B6),
    Color(0xFF92400E),
    Color(0xFF9A3412),
    Color(0xFF075985),
    Color(0xFF166534),
    Color(0xFF9D174D),
  ];

  static const int _pageSize = 25;
  final _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = SmoothScrollController();
  _CustomerFilter _filter = _CustomerFilter.semua;
  _CustomerSort _sort = _CustomerSort.belanjaTerbesar;
  int _visibleLimit = _pageSize;
  int _cachedVisibleCount = 0;
  bool _exportingPdf = false;
  late _CustomerMetricsSnapshot _snapshot;

  @override
  void initState() {
    super.initState();
    _snapshot = _computeSnapshot();
    _searchCtrl.addListener(() => setState(() => _visibleLimit = _pageSize));
    _scrollCtrl.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    if (_scrollCtrl.position.extentAfter < 280) {
      if (_visibleLimit < _cachedVisibleCount) {
        setState(() {
          _visibleLimit =
              (_visibleLimit + _pageSize).clamp(0, _cachedVisibleCount);
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant CustomerAccountsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orders != widget.orders || oldWidget.users != widget.users) {
      _snapshot = _computeSnapshot();
    }
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  _CustomerMetricsSnapshot _computeSnapshot() {
    final usersByUid = <String, AppUser>{};
    final guestUids = <String>{};
    for (final u in widget.users) {
      if (u.role == UserRole.customer) {
        if (u.isGuest) {
          guestUids.add(u.uid);
        } else {
          usersByUid[u.uid] = u;
        }
      }
    }

    final validOrders = widget.orders
        .where((o) => o.statusBayar == PaymentStatus.lunas)
        .toList();

    final groupedOrders = <String, List<OrderModel>>{};
    final displayNameByKey = <String, String>{};
    final appUserByKey = <String, AppUser>{};

    for (final u in usersByUid.values) {
      final key = 'uid:${u.uid}';
      groupedOrders[key] = <OrderModel>[];
      displayNameByKey[key] = u.nama;
      appUserByKey[key] = u;
    }

    for (final o in validOrders) {
      String key;
      AppUser? matchedUser;
      final isTaggedGuest =
          o.customerName.trim().toLowerCase().endsWith('(guest)');
      final isGuestOrder =
          o.customerId.isEmpty ||
          guestUids.contains(o.customerId) ||
          isTaggedGuest;

      if (!isGuestOrder && usersByUid.containsKey(o.customerId)) {
        matchedUser = usersByUid[o.customerId];
        key = 'uid:${o.customerId}';
      } else if (!isGuestOrder) {
        final rawName = o.customerName.trim().isEmpty
            ? o.customerId
            : o.customerName.trim();
        key = 'uid:${o.customerId}';
        displayNameByKey.putIfAbsent(key, () => rawName);
      } else {
        // Gabungkan seluruh transaksi Akun Guest menjadi 1 pendataan tunggal.
        key = 'guest';
        displayNameByKey.putIfAbsent(key, () => 'Akun Guest');
      }
      groupedOrders.putIfAbsent(key, () => <OrderModel>[]).add(o);
      if (matchedUser != null) {
        appUserByKey[key] = matchedUser;
        displayNameByKey[key] = matchedUser.nama;
      }
    }

    final rows = <_CustomerSummaryRow>[];
    for (final entry in groupedOrders.entries) {
      final orders = entry.value;
      final user = appUserByKey[entry.key];
      final name = user?.nama ?? displayNameByKey[entry.key] ?? 'Pelanggan';
      if (user == null && orders.isEmpty) continue;

      int itemCount = 0;
      double spend = 0;
      DateTime? lastDate;
      final itemQtyMap = <String, int>{};

      for (final o in orders) {
        spend += o.totalHarga;
        if (lastDate == null || o.createdAt.isAfter(lastDate)) {
          lastDate = o.createdAt;
        }
        for (final item in o.items) {
          itemCount += item.qty;
          itemQtyMap[item.namaMenu] = (itemQtyMap[item.namaMenu] ?? 0) + item.qty;
        }
      }

      String topItem = orders.isEmpty ? 'Baru terdaftar di aplikasi' : '-';
      int maxQty = -1;
      for (final kv in itemQtyMap.entries) {
        if (kv.value > maxQty) {
          maxQty = kv.value;
          topItem = kv.key;
        }
      }

      final accountLabel = (user != null && !user.isGuest)
          ? 'Member Aplikasi'
          : 'Walk-in / Guest';

      rows.add(
        _CustomerSummaryRow(
          key: entry.key,
          name: name,
          whatsapp: user?.whatsapp ?? '',
          email: user?.email ?? '',
          segment: accountLabel,
          isAppUser: user != null && !user.isGuest,
          uid: user?.uid,
          photoUrl: user?.effectivePhotoUrl ?? '',
          orderCount: orders.length,
          itemCount: itemCount,
          totalSpend: spend,
          lastOrderDate: lastDate,
          topItemName: topItem,
          orders: orders..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
        ),
      );
    }

    final totalCustomers = rows.length;
    final repeatCustomers = rows.where((r) => r.isRepeat).length;
    final repeatPercent = totalCustomers == 0
        ? 0
        : ((repeatCustomers / totalCustomers) * 100).round();
    final totalSpend = rows.fold<double>(0, (s, r) => s + r.totalSpend);
    final avgSpend = totalCustomers == 0 ? 0.0 : totalSpend / totalCustomers;

    // Top 10 registered accounts by highest total spending (excluding Akun Guest pool)
    final rankedCandidates = rows
        .where((r) => r.key != 'guest' && r.totalSpend > 0)
        .toList()
      ..sort((a, b) {
        final cmp = b.totalSpend.compareTo(a.totalSpend);
        if (cmp != 0) return cmp;
        final ordCmp = b.orderCount.compareTo(a.orderCount);
        if (ordCmp != 0) return ordCmp;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    final top10Rows = rankedCandidates.take(10).toList(growable: false);
    final rankByKey = <String, int>{
      for (int i = 0; i < top10Rows.length; i++) top10Rows[i].key: i + 1,
    };

    return _CustomerMetricsSnapshot(
      rows: rows,
      top10Rows: top10Rows,
      rankByKey: rankByKey,
      totalCustomers: totalCustomers,
      repeatCustomers: repeatCustomers,
      repeatPercent: repeatPercent,
      avgSpend: avgSpend,
      totalSpend: totalSpend,
    );
  }

  List<_CustomerSummaryRow> _visibleRows() {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (_filter == _CustomerFilter.top10) {
      return _snapshot.top10Rows.where((r) {
        if (q.isEmpty) return true;
        return r.name.toLowerCase().contains(q) ||
            r.whatsapp.toLowerCase().contains(q) ||
            r.email.toLowerCase().contains(q);
      }).toList();
    }

    final list = _snapshot.rows.where((r) {
      if (q.isNotEmpty) {
        final matchName = r.name.toLowerCase().contains(q);
        final matchWa = r.whatsapp.toLowerCase().contains(q);
        final matchEmail = r.email.toLowerCase().contains(q);
        final matchUid = (r.uid ?? '').toLowerCase().contains(q);
        if (!matchName && !matchWa && !matchEmail && !matchUid) return false;
      }
      switch (_filter) {
        case _CustomerFilter.semua:
          return true;
        case _CustomerFilter.top10:
          return _snapshot.rankByKey.containsKey(r.key);
        case _CustomerFilter.repeatOrder:
          return r.isRepeat;
        case _CustomerFilter.sekaliBeli:
          return r.orderCount == 1;
        case _CustomerFilter.baruDiAplikasi:
          return r.isNewInApp;
      }
    }).toList();

    list.sort((a, b) {
      switch (_sort) {
        case _CustomerSort.belanjaTerbesar:
          final cmp = b.totalSpend.compareTo(a.totalSpend);
          return cmp != 0 ? cmp : b.orderCount.compareTo(a.orderCount);
        case _CustomerSort.palingSering:
          final cmp = b.orderCount.compareTo(a.orderCount);
          return cmp != 0 ? cmp : b.totalSpend.compareTo(a.totalSpend);
        case _CustomerSort.terakhirBeli:
          final ad = a.lastOrderDate ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bd = b.lastOrderDate ?? DateTime.fromMillisecondsSinceEpoch(0);
          return bd.compareTo(ad);
        case _CustomerSort.abjad:
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      }
    });
    return list;
  }

  String _initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'PL';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  void _exportCsv(List<_CustomerSummaryRow> rows) {
    final buffer = StringBuffer();
    buffer.writeln(
        'Nama,Tipe,WhatsApp,Email,Jumlah Beli,Total Item,Total Belanja,Menu Favorit,Terakhir Beli');
    for (final r in rows) {
      final escapedName = '"${r.name.replaceAll('"', '""')}"';
      final escapedTop = '"${r.topItemName.replaceAll('"', '""')}"';
      final lastDate =
          r.lastOrderDate != null ? _shortDateFmt.format(r.lastOrderDate!) : '-';
      buffer.writeln(
        '$escapedName,${r.segment},${r.whatsapp.isEmpty ? '-' : r.whatsapp},${r.email.isEmpty ? '-' : r.email},${r.orderCount},${r.itemCount},${r.totalSpend.round()},$escapedTop,$lastDate',
      );
    }
    final filename =
        'pelanggan_cafe_mayra_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.csv';
    downloadBytesAsFile(
      utf8.encode(buffer.toString()),
      filename,
      'text/csv;charset=utf-8',
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: PosColors.sage,
        content: Text('Data ${rows.length} pelanggan diekspor ($filename).'),
      ),
    );
  }

  CustomerReportEntry _toReportEntry(_CustomerSummaryRow r) {
    return CustomerReportEntry(
      key: r.key,
      name: r.name,
      segment: r.segment,
      whatsapp: r.whatsapp,
      email: r.email,
      orderCount: r.orderCount,
      itemCount: r.itemCount,
      totalSpend: r.totalSpend,
      topItemName: r.topItemName,
      lastOrderDateText:
          r.lastOrderDate != null ? _shortDateFmt.format(r.lastOrderDate!) : '-',
    );
  }

  Future<void> _exportPdf(List<_CustomerSummaryRow> rows) async {
    if (_exportingPdf) return;
    setState(() => _exportingPdf = true);
    try {
      final allEntries = rows.map(_toReportEntry).toList(growable: false);
      final topEntries =
          _snapshot.top10Rows.map(_toReportEntry).toList(growable: false);
      if (widget.onExportPdf != null) {
        await widget.onExportPdf!(allEntries, topEntries);
      } else {
        await ReportExporter.exportCustomerReportPdf(
          settings: widget.settings,
          allRows: allEntries,
          topSpenders: topEntries,
          totalCustomers: _snapshot.totalCustomers,
          repeatCustomers: _snapshot.repeatCustomers,
          repeatPercent: _snapshot.repeatPercent,
          avgSpend: _snapshot.avgSpend,
          totalSpend: _snapshot.totalSpend,
          filterLabel: _filter.label,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.danger,
          content: Text('Gagal mengekspor PDF pelanggan: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  Widget _buildRankBadge(int rank) {
    final Color bg;
    final Color fg;
    final Color border;
    switch (rank) {
      case 1:
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFF92400E);
        border = const Color(0xFFF59E0B);
      case 2:
        bg = const Color(0xFFF1F5F9);
        fg = const Color(0xFF334155);
        border = const Color(0xFF94A3B8);
      case 3:
        bg = const Color(0xFFFFEDD5);
        fg = const Color(0xFF9A3412);
        border = const Color(0xFFEA580C);
      default:
        bg = PosColors.softCream;
        fg = PosColors.espresso;
        border = PosColors.border;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border.withValues(alpha: 0.55)),
      ),
      child: Text(
        '#$rank',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: fg,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  Future<void> _openAddCustomerDialog() async {
    final nameCtrl = TextEditingController();
    final waCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    String? err;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => _OwnedControllersHost(
        controllers: [nameCtrl, waCtrl, emailCtrl],
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Tambah Pelanggan Baru'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      autocorrect: false,
                      enableSuggestions: false,
                      inputFormatters:
                          InputValidators.personName(maxLength: 50),
                      decoration: const InputDecoration(
                        labelText: 'Nama Pelanggan / Instansi',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: waCtrl,
                      autocorrect: false,
                      enableSuggestions: false,
                      keyboardType: TextInputType.phone,
                      inputFormatters: InputValidators.phone(),
                      decoration: const InputDecoration(
                        labelText: 'No. WhatsApp (opsional)',
                        hintText: '0812-xxxx-xxxx',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: emailCtrl,
                      autocorrect: false,
                      enableSuggestions: false,
                      keyboardType: TextInputType.emailAddress,
                      inputFormatters: InputValidators.maxLength(50),
                      decoration: const InputDecoration(
                        labelText: 'Email (opsional)',
                      ),
                    ),
                    if (err != null) ...[
                      const SizedBox(height: 10),
                      Text(err!,
                          style: const TextStyle(color: PosColors.danger)),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final nameErr = InputValidators.validateText(
                        nameCtrl.text,
                        label: 'Nama pelanggan',
                        minLength: 2,
                        maxLength: 80,
                      );
                      if (nameErr != null) {
                        setDialogState(() => err = nameErr);
                        return;
                      }
                      final waErr = InputValidators.validatePhone(
                        waCtrl.text,
                        required: false,
                        label: 'No. WhatsApp',
                      );
                      if (waErr != null) {
                        setDialogState(() => err = waErr);
                        return;
                      }
                      final emailErr = InputValidators.validateEmail(
                        emailCtrl.text,
                        required: false,
                        label: 'Email',
                      );
                      if (emailErr != null) {
                        setDialogState(() => err = emailErr);
                        return;
                      }
                      final contactErr =
                          AuthService.validateCustomerContactUniqueness(
                        existingUsers: widget.users,
                        whatsapp: waCtrl.text,
                        email: emailCtrl.text,
                      );
                      if (contactErr != null) {
                        setDialogState(() => err = contactErr);
                        return;
                      }
                      if (widget.authService == null) {
                        Navigator.pop(ctx);
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        err = null;
                      });
                      try {
                        await widget.authService!.createManualCustomerProfile(
                          nama: nameCtrl.text,
                          whatsapp: waCtrl.text,
                          email: emailCtrl.text,
                          customerSegment: 'Individu',
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      } on FormatException catch (e) {
                        if (!ctx.mounted) return;
                        setDialogState(() {
                          saving = false;
                          err = e.message;
                        });
                      } catch (e) {
                        if (!ctx.mounted) return;
                        setDialogState(() {
                          saving = false;
                          err = 'Gagal menambah pelanggan: $e';
                        });
                      }
                    },
              child: Text(saving ? 'Menyimpan...' : 'Simpan Pelanggan'),
            ),
          ],
        ),
      ),
      ),
    );
  }

  bool get _canEditCustomer =>
      widget.currentUser == null ||
      widget.currentUser!.role != UserRole.barista;

  Future<void> _openCustomerDetail(_CustomerSummaryRow row) async {
    final waCtrl = TextEditingController(text: row.whatsapp);
    final emailCtrl = TextEditingController(text: row.email);
    final nameCtrl = TextEditingController(text: row.name);
    String? editErr;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => _OwnedControllersHost(
        controllers: [waCtrl, emailCtrl, nameCtrl],
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              UserProfileAvatar(
                name: row.name,
                photoUrl: row.photoUrl,
                radius: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  row.name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              PosIconActionButton.close(
                onPressed: () => Navigator.pop(ctx),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: PosColors.softCream,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _miniStat('Transaksi', '${row.orderCount}×'),
                        ),
                        Expanded(
                          child: _miniStat('Total Item', '${row.itemCount}'),
                        ),
                        Expanded(
                          child: _miniStat(
                            'Total Belanja',
                            CurrencyFormatter.formatIdr(row.totalSpend),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Builder(
                    builder: (_) {
                      final displayUid = (row.uid != null &&
                              row.uid!.trim().isNotEmpty)
                          ? row.uid!.trim()
                          : (row.key.startsWith('uid:')
                              ? row.key.substring(4)
                              : 'Guest');
                      final canCopyUid = displayUid != 'Guest';
                      return Container(
                        key: const ValueKey('customer_detail_uid_box'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: PosColors.canvas,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.fingerprint_rounded,
                              size: 16,
                              color: PosColors.caramel,
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'UID:',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: PosColors.mutedText,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: SelectableText(
                                displayUid,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.espresso,
                                ),
                              ),
                            ),
                            if (canCopyUid)
                              IconButton(
                                key: const ValueKey('customer_copy_uid_btn'),
                                tooltip: 'Salin UID',
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.all(4),
                                constraints: const BoxConstraints(
                                  minWidth: 28,
                                  minHeight: 28,
                                ),
                                onPressed: () {
                                  Clipboard.setData(
                                    ClipboardData(text: displayUid),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      backgroundColor: PosColors.espresso,
                                      content: Text('UID customer disalin.'),
                                      duration: Duration(seconds: 2),
                                    ),
                                  );
                                },
                                icon: const Icon(
                                  Icons.copy_rounded,
                                  size: 15,
                                  color: PosColors.mutedText,
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                  if (row.uid != null &&
                      widget.authService != null &&
                      _canEditCustomer) ...[
                    const SizedBox(height: 14),
                    TextField(
                      key: const ValueKey('customer_edit_name_field'),
                      controller: nameCtrl,
                      autocorrect: false,
                      enableSuggestions: false,
                      inputFormatters:
                          InputValidators.personName(maxLength: 50),
                      decoration: const InputDecoration(labelText: 'Nama'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('customer_edit_wa_field'),
                            controller: waCtrl,
                            autocorrect: false,
                            enableSuggestions: false,
                            keyboardType: TextInputType.phone,
                            inputFormatters: InputValidators.phone(),
                            decoration: const InputDecoration(
                              labelText: 'No. WhatsApp',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const ValueKey('customer_edit_email_field'),
                      controller: emailCtrl,
                      autocorrect: false,
                      enableSuggestions: false,
                      keyboardType: TextInputType.emailAddress,
                      inputFormatters: InputValidators.maxLength(50),
                      decoration: const InputDecoration(
                        labelText: 'Email (opsional)',
                      ),
                    ),
                    if (editErr != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        editErr!,
                        style: const TextStyle(
                          color: PosColors.danger,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ] else ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: PosColors.canvas,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${row.segment} • WhatsApp: ${row.whatsapp.isEmpty ? 'WA belum ada' : row.whatsapp}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: PosColors.espresso,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (row.email.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Email: ${row.email}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: PosColors.mutedText,
                              ),
                            ),
                          ],
                          if (row.uid != null && !_canEditCustomer) ...[
                            const SizedBox(height: 8),
                            Row(
                              key: const ValueKey(
                                'customer_edit_restricted_notice',
                              ),
                              children: const [
                                Icon(
                                  Icons.lock_outline_rounded,
                                  size: 14,
                                  color: PosColors.mutedText,
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Mode lihat saja — hanya Manager/Admin yang dapat mengedit data customer.',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: PosColors.mutedText,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text(
                    'Riwayat Transaksi Terakhir',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  if (row.orders.isEmpty)
                    const Text(
                      'Belum ada transaksi yang tercatat.',
                      style:
                          TextStyle(fontSize: 12.5, color: PosColors.mutedText),
                    )
                  else
                    ...row.orders.take(10).map(
                          (o) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              row.key == 'guest'
                                  ? '${o.orderNumber} • ${o.customerName}'
                                  : o.orderNumber,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              '${_shortDateFmt.format(o.createdAt)} • ${o.items.map((i) => '${i.qty}× ${i.namaMenu}').join(', ')}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            trailing: Text(
                              CurrencyFormatter.formatIdr(o.totalHarga),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ),
                ],
              ),
            ),
            ),
          ),
          actions: [
            if (row.uid != null &&
                widget.authService != null &&
                _canEditCustomer)
              FilledButton(
                key: const ValueKey('customer_save_profile_btn'),
                onPressed: saving
                    ? null
                    : () async {
                        if (!_canEditCustomer) return;
                        final nameErr = InputValidators.validateText(
                          nameCtrl.text,
                          label: 'Nama pelanggan',
                          minLength: 2,
                          maxLength: 80,
                        );
                        if (nameErr != null) {
                          setDialogState(() => editErr = nameErr);
                          return;
                        }
                        final waErr = InputValidators.validatePhone(
                          waCtrl.text,
                          required: false,
                          label: 'No. WhatsApp',
                        );
                        if (waErr != null) {
                          setDialogState(() => editErr = waErr);
                          return;
                        }
                        final emailErr = InputValidators.validateEmail(
                          emailCtrl.text,
                          required: false,
                          label: 'Email',
                        );
                        if (emailErr != null) {
                          setDialogState(() => editErr = emailErr);
                          return;
                        }
                        final contactErr =
                            AuthService.validateCustomerContactUniqueness(
                          existingUsers: widget.users,
                          whatsapp: waCtrl.text,
                          email: emailCtrl.text,
                          excludeUid: row.uid,
                        );
                        if (contactErr != null) {
                          setDialogState(() => editErr = contactErr);
                          return;
                        }
                        setDialogState(() {
                          saving = true;
                          editErr = null;
                        });
                        try {
                          await widget.authService!.updateCustomerInfo(
                            uid: row.uid!,
                            nama: nameCtrl.text,
                            whatsapp: waCtrl.text,
                            email: emailCtrl.text,
                            customerSegment: 'Individu',
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                        } on FormatException catch (e) {
                          if (!ctx.mounted) return;
                          setDialogState(() {
                            saving = false;
                            editErr = e.message;
                          });
                        } catch (e) {
                          if (!ctx.mounted) return;
                          setDialogState(() {
                            saving = false;
                            editErr = 'Gagal menyimpan profil: $e';
                          });
                        }
                      },
                child: Text(saving ? 'Menyimpan...' : 'Simpan Profil'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Tutup'),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _miniStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: PosColors.mutedText),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleRows();
    _cachedVisibleCount = visible.length;
    final renderedCount =
        visible.length < _visibleLimit ? visible.length : _visibleLimit;

    return ListView(
      controller: _scrollCtrl,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      children: [
        StaggeredFadeSlideIn(
          order: 0,
          child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            const Text(
              'PELANGGAN',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
                color: PosColors.espresso,
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('export_customers_pdf_btn'),
                  onPressed: _exportingPdf ? null : () => _exportPdf(visible),
                  icon: _exportingPdf
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.picture_as_pdf_outlined, size: 17),
                  label: Text(_exportingPdf ? 'Menyiapkan...' : 'Export PDF'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _exportCsv(visible),
                  icon: const Icon(Icons.table_view_outlined, size: 17),
                  label: const Text('Export CSV'),
                ),
                FilledButton.icon(
                  onPressed: _openAddCustomerDialog,
                  style: FilledButton.styleFrom(
                    backgroundColor: PosColors.espresso,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Tambah'),
                ),
              ],
            ),
          ],
        ),
        ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, c) {
              final cols = c.maxWidth >= 860
                  ? 4
                  : c.maxWidth >= 520
                      ? 2
                      : 1;
              const gap = 12.0;
              final cardWidth = (c.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  StaggeredFadeSlideIn(
                    order: 1,
                    child: SizedBox(
                    width: cardWidth,
                    child: Container(
                      height: 108,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            PosColors.caramel,
                            PosColors.caramel.withValues(alpha: 0.85),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'TOTAL PELANGGAN',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${_snapshot.totalCustomers}',
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ),
                  StaggeredFadeSlideIn(
                    order: 2,
                    child: SizedBox(
                    width: cardWidth,
                    child: InkWell(
                      onTap: () => setState(() {
                        _filter = _filter == _CustomerFilter.repeatOrder
                            ? _CustomerFilter.semua
                            : _CustomerFilter.repeatOrder;
                      }),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        height: 108,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _filter == _CustomerFilter.repeatOrder
                                ? PosColors.caramel
                                : PosColors.border,
                            width: _filter == _CustomerFilter.repeatOrder
                                ? 1.5
                                : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              'REPEAT ORDER ›',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.8,
                                color: PosColors.mutedText,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  '${_snapshot.repeatCustomers}',
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.espresso,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '(${_snapshot.repeatPercent}%)',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: PosColors.mutedText,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Beli ≥ 2 kali · klik untuk lihat daftar',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: PosColors.mutedText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  ),
                  StaggeredFadeSlideIn(
                    order: 3,
                    child: SizedBox(
                    width: cardWidth,
                    child: Container(
                      height: 108,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'RATA-RATA / PELANGGAN',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: PosColors.mutedText,
                            ),
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              CurrencyFormatter.formatIdr(_snapshot.avgSpend),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: PosColors.espresso,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ),
                  StaggeredFadeSlideIn(
                    order: 4,
                    child: SizedBox(
                    width: cardWidth,
                    child: Container(
                      height: 108,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'TOTAL BELANJA',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: PosColors.mutedText,
                            ),
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              CurrencyFormatter.formatIdr(_snapshot.totalSpend),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: PosColors.espresso,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 225,
                child: TextField(
                  controller: _searchCtrl,
                  inputFormatters: InputValidators.searchQuery(maxLength: 80),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded, size: 18),
                    hintText: 'Cari nama / no. WA',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: PosColors.border),
                ),
                child: Wrap(
                  spacing: 2,
                  runSpacing: 2,
                  children: _CustomerFilter.values
                      .map(
                        (f) => _segmentedPill(
                          label: f.label,
                          selected: _filter == f,
                          onTap: () => setState(() {
                            _filter = f;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                      )
                      .toList(),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: PosColors.border),
                ),
                child: Wrap(
                  spacing: 2,
                  runSpacing: 2,
                  children: _CustomerSort.values
                      .map(
                        (s) => _segmentedPill(
                          label: s.label,
                          selected: _sort == s,
                          onTap: () => setState(() {
                            _sort = s;
                            _visibleLimit = _pageSize;
                          }),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          StaggeredFadeSlideIn(
            order: 5,
            child: Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_filter == _CustomerFilter.top10)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                    decoration: const BoxDecoration(
                      color: PosColors.softCream,
                      border: Border(
                        bottom: BorderSide(color: PosColors.border),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.emoji_events_outlined,
                          size: 18,
                          color: PosColors.caramel,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'TOP 10 PERINGKAT PENGELUARAN TERBANYAK',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.7,
                                  color: PosColors.espresso,
                                ),
                              ),
                              Text(
                                'Peringkat akun pelanggan terdaftar berdasarkan total belanja terbesar (di luar gabungan Akun Guest).',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: PosColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${visible.length} akun',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: PosColors.espresso,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(28),
                    child: Center(
                      child: Text(
                        _filter == _CustomerFilter.top10
                            ? 'Belum ada akun pelanggan terdaftar dengan transaksi lunas.'
                            : 'Tidak ada pelanggan yang sesuai filter.',
                        style: const TextStyle(color: PosColors.mutedText),
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: renderedCount,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, idx) {
                        final r = visible[idx];
                        final rank = _snapshot.rankByKey[r.key];
                        final topSpend = _snapshot.top10Rows.isNotEmpty
                            ? _snapshot.top10Rows.first.totalSpend
                            : 0.0;
                        final spendRatio = (_filter == _CustomerFilter.top10 &&
                                topSpend > 0)
                            ? (r.totalSpend / topSpend).clamp(0.0, 1.0)
                            : null;
                        final paletteIdx =
                            r.name.hashCode.abs() % _avatarBgColors.length;
                        final waDisplay =
                            r.whatsapp.isNotEmpty ? r.whatsapp : 'WA belum ada';
                        final lastText = r.lastOrderDate != null
                            ? ' • terakhir ${_shortDateFmt.format(r.lastOrderDate!)}'
                            : '';

                        final rowTile = InkWell(
                          onTap: () => _openCustomerDetail(r),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                UserProfileAvatar(
                                  name: r.name,
                                  photoUrl: r.photoUrl,
                                  radius: 19,
                                  backgroundColor: _avatarBgColors[paletteIdx],
                                  foregroundColor: _avatarFgColors[paletteIdx],
                                  fallbackText: _initials(r.name),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          if (rank != null)
                                            _buildRankBadge(rank),
                                          Text(
                                            r.name,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: PosColors.espresso,
                                            ),
                                          ),
                                          if (r.isNewInApp)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFEDE9FE),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: const Text(
                                                'Baru di aplikasi',
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: Color(0xFF6D28D9),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '$waDisplay • ${r.orderCount}× beli • ${r.itemCount} item$lastText',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: PosColors.mutedText,
                                        ),
                                      ),
                                      if (spendRatio != null) ...[
                                        const SizedBox(height: 6),
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          child: LinearProgressIndicator(
                                            value: spendRatio,
                                            minHeight: 5,
                                            backgroundColor:
                                                PosColors.softCream,
                                            color: rank == 1
                                                ? PosColors.caramel
                                                : PosColors.espresso
                                                    .withValues(alpha: 0.72),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      CurrencyFormatter.formatIdr(r.totalSpend),
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.espresso,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      r.topItemName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: PosColors.mutedText,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                        return rowTile;
                      },
                    ),
              ],
            ),
          ),
          ),
          if (visible.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Menampilkan $renderedCount dari ${visible.length} pelanggan',
                  style: const TextStyle(
                    fontSize: 12,
                    color: PosColors.mutedText,
                  ),
                ),
                if (renderedCount < visible.length)
                  OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _visibleLimit =
                          (_visibleLimit + _pageSize).clamp(0, visible.length);
                    }),
                    icon: const Icon(Icons.expand_more_rounded, size: 17),
                    label: Text(
                      'Muat ${_pageSize < (visible.length - renderedCount) ? _pageSize : (visible.length - renderedCount)} lagi',
                    ),
                  ),
              ],
            ),
          ],
        ],
      );
  }

  Widget _segmentedPill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? PosColors.espresso : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? Colors.white : PosColors.mutedText,
          ),
        ),
      ),
    );
  }
}

class _OwnedControllersHost extends StatefulWidget {
  const _OwnedControllersHost({
    required this.controllers,
    required this.builder,
  });

  final List<TextEditingController> controllers;
  final WidgetBuilder builder;

  @override
  State<_OwnedControllersHost> createState() => _OwnedControllersHostState();
}

class _OwnedControllersHostState extends State<_OwnedControllersHost> {
  @override
  void dispose() {
    for (final c in widget.controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}


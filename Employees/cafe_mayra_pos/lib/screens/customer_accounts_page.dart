import 'dart:convert';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/report_downloader_stub.dart'
    if (dart.library.js_interop) '../services/report_downloader_web.dart';
import '../theme/pos_theme.dart';

enum _CustomerFilter {
  semua('Semua'),
  repeatOrder('Repeat order'),
  sekaliBeli('Sekali beli'),
  individu('Individu'),
  bazarEvent('Bazar/Event'),
  kantorInstansi('Kantor/Instansi'),
  reseller('Reseller'),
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
    required this.totalCustomers,
    required this.repeatCustomers,
    required this.repeatPercent,
    required this.avgSpend,
    required this.totalSpend,
  });

  final List<_CustomerSummaryRow> rows;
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
    this.authService,
  });

  final List<OrderModel> orders;
  final List<AppUser> users;
  final AuthService? authService;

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
      final totalVisible = _visibleRows().length;
      if (_visibleLimit < totalVisible) {
        setState(() {
          _visibleLimit = (_visibleLimit + _pageSize).clamp(0, totalVisible);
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

  String _inferSegmentFromName(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('kantor') ||
        lower.contains('kelurahan') ||
        lower.contains('instansi') ||
        lower.contains('pt ') ||
        lower.contains('cv ')) {
      return 'Kantor/Instansi';
    }
    if (lower.contains('bazar') ||
        lower.contains('event') ||
        lower.contains('arisan')) {
      return 'Bazar/Event';
    }
    if (lower.contains('reseller') || lower.contains('kafe')) {
      return 'Reseller';
    }
    return 'Individu';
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
        .where((o) => o.statusBayar != PaymentStatus.voided)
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

      final rawSegment = user?.customerSegment.trim() ?? '';
      final resolvedSegment = (rawSegment.isNotEmpty && rawSegment != 'Individu')
          ? rawSegment
          : _inferSegmentFromName(name);

      rows.add(
        _CustomerSummaryRow(
          key: entry.key,
          name: name,
          whatsapp: user?.whatsapp ?? '',
          email: user?.email ?? '',
          segment: resolvedSegment,
          isAppUser: user != null && !user.isGuest,
          uid: user?.uid,
          photoUrl:
              user?.effectivePhotoUrl ?? AppUser.pickRandomPhotoUrl(name),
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

    return _CustomerMetricsSnapshot(
      rows: rows,
      totalCustomers: totalCustomers,
      repeatCustomers: repeatCustomers,
      repeatPercent: repeatPercent,
      avgSpend: avgSpend,
      totalSpend: totalSpend,
    );
  }

  List<_CustomerSummaryRow> _visibleRows() {
    final q = _searchCtrl.text.trim().toLowerCase();
    final list = _snapshot.rows.where((r) {
      if (q.isNotEmpty) {
        final matchName = r.name.toLowerCase().contains(q);
        final matchWa = r.whatsapp.toLowerCase().contains(q);
        final matchEmail = r.email.toLowerCase().contains(q);
        if (!matchName && !matchWa && !matchEmail) return false;
      }
      switch (_filter) {
        case _CustomerFilter.semua:
          return true;
        case _CustomerFilter.repeatOrder:
          return r.isRepeat;
        case _CustomerFilter.sekaliBeli:
          return r.orderCount == 1;
        case _CustomerFilter.individu:
          return r.segment == 'Individu';
        case _CustomerFilter.bazarEvent:
          return r.segment == 'Bazar/Event';
        case _CustomerFilter.kantorInstansi:
          return r.segment == 'Kantor/Instansi';
        case _CustomerFilter.reseller:
          return r.segment == 'Reseller';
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
        'Nama,Segmen,WhatsApp,Email,Jumlah Beli,Total Item,Total Belanja,Menu Favorit,Terakhir Beli');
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

  Future<void> _openAddCustomerDialog() async {
    final nameCtrl = TextEditingController();
    final waCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    String segment = 'Individu';
    String? err;
    bool saving = false;

    await showDialog<void>(
      context: context,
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
                      decoration: const InputDecoration(
                        labelText: 'Nama Pelanggan / Instansi',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: waCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'No. WhatsApp (opsional)',
                        hintText: '0812-xxxx-xxxx',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email (opsional)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: segment,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Segmen'),
                      items: const [
                        DropdownMenuItem(
                            value: 'Individu', child: Text('Individu')),
                        DropdownMenuItem(
                            value: 'Kantor/Instansi',
                            child: Text('Kantor/Instansi')),
                        DropdownMenuItem(
                            value: 'Bazar/Event', child: Text('Bazar/Event')),
                        DropdownMenuItem(
                            value: 'Reseller', child: Text('Reseller')),
                      ],
                      onChanged: (v) =>
                          setDialogState(() => segment = v ?? 'Individu'),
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
                      if (nameCtrl.text.trim().isEmpty) {
                        setDialogState(
                            () => err = 'Nama pelanggan wajib diisi.');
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
                          customerSegment: segment,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      } on FormatException catch (e) {
                        setDialogState(() {
                          saving = false;
                          err = e.message;
                        });
                      } catch (e) {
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
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      nameCtrl.dispose();
      waCtrl.dispose();
      emailCtrl.dispose();
    });
  }

  Future<void> _openCustomerDetail(_CustomerSummaryRow row) async {
    final waCtrl = TextEditingController(text: row.whatsapp);
    final emailCtrl = TextEditingController(text: row.email);
    final nameCtrl = TextEditingController(text: row.name);
    String segment = row.segment;
    String? editErr;
    bool saving = false;

    await showDialog<void>(
      context: context,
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
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close_rounded),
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
                  if (row.uid != null && widget.authService != null) ...[
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Nama'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: waCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'No. WhatsApp',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: segment,
                            decoration:
                                const InputDecoration(labelText: 'Segmen'),
                            items: const [
                              DropdownMenuItem(
                                  value: 'Individu', child: Text('Individu')),
                              DropdownMenuItem(
                                  value: 'Kantor/Instansi',
                                  child: Text('Kantor/Instansi')),
                              DropdownMenuItem(
                                  value: 'Bazar/Event',
                                  child: Text('Bazar/Event')),
                              DropdownMenuItem(
                                  value: 'Reseller', child: Text('Reseller')),
                            ],
                            onChanged: (v) =>
                                setDialogState(() => segment = v ?? 'Individu'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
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
                    const SizedBox(height: 10),
                    Text(
                      'Segmen: ${row.segment} • WhatsApp: ${row.whatsapp.isEmpty ? 'WA belum ada' : row.whatsapp}',
                      style: const TextStyle(color: PosColors.mutedText),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text(
                    'Riwayat Transaksi Terakhir',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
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
            if (row.uid != null && widget.authService != null)
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (nameCtrl.text.trim().isEmpty) {
                          setDialogState(
                              () => editErr = 'Nama pelanggan wajib diisi.');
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
                            customerSegment: segment,
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                        } on FormatException catch (e) {
                          setDialogState(() {
                            saving = false;
                            editErr = e.message;
                          });
                        } catch (e) {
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
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      waCtrl.dispose();
      emailCtrl.dispose();
      nameCtrl.dispose();
    });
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
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleRows();
    final renderedCount =
        visible.length < _visibleLimit ? visible.length : _visibleLimit;

    return ListView(
      controller: _scrollCtrl,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            const Text(
              'PELANGGAN',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
                color: PosColors.espresso,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _exportCsv(visible),
                  icon: const Icon(Icons.description_outlined, size: 17),
                  label: const Text('Export'),
                ),
                const SizedBox(width: 8),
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
                  SizedBox(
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
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${_snapshot.totalCustomers}',
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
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
                                fontWeight: FontWeight.w800,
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
                                    fontWeight: FontWeight.w800,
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
                  SizedBox(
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
                              fontWeight: FontWeight.w800,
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
                                fontWeight: FontWeight.w800,
                                color: PosColors.espresso,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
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
                              fontWeight: FontWeight.w800,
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
                                fontWeight: FontWeight.w800,
                                color: PosColors.espresso,
                              ),
                            ),
                          ),
                        ],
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
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: visible.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(
                      child: Text(
                        'Tidak ada pelanggan yang sesuai filter.',
                        style: TextStyle(color: PosColors.mutedText),
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: renderedCount,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, idx) {
                        final r = visible[idx];
                        final paletteIdx =
                            r.name.hashCode.abs() % _avatarBgColors.length;
                        final waDisplay =
                            r.whatsapp.isNotEmpty ? r.whatsapp : 'WA belum ada';
                        final lastText = r.lastOrderDate != null
                            ? ' • terakhir ${_shortDateFmt.format(r.lastOrderDate!)}'
                            : '';

                        return InkWell(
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
                                          Text(
                                            r.name,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: PosColors.espresso,
                                            ),
                                          ),
                                          if (r.segment != 'Individu' ||
                                              r.isNewInApp)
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
                                              child: Text(
                                                r.isNewInApp &&
                                                        r.segment == 'Individu'
                                                    ? 'Baru di aplikasi'
                                                    : r.segment,
                                                style: const TextStyle(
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
                                        fontWeight: FontWeight.w800,
                                        color: PosColors.espresso,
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
                      },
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


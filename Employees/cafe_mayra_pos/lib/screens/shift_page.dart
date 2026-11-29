import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';

class ShiftPage extends StatelessWidget {
  const ShiftPage({
    super.key,
    required this.currentUser,
    required this.openShift,
    required this.allShifts,
    required this.shiftRepo,
  });

  final AppUser currentUser;
  final ShiftModel? openShift;
  final List<ShiftModel> allShifts;
  final ShiftRepository shiftRepo;

  Future<void> _openShiftDialog(BuildContext context) async {
    final ctrl = TextEditingController(text: '200000');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buka Shift Kasir'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Modal / Kas Awal di Laci (Rp)',
            prefixText: 'Rp ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Mulai Shift'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final kasAwal = double.tryParse(ctrl.text.trim()) ?? 0;
    await shiftRepo.openShift(
      kasirId: currentUser.uid,
      kasirNama: currentUser.nama,
      kasAwal: kasAwal,
    );
  }

  Future<void> _closeShiftDialog(
    BuildContext context,
    ShiftModel shift,
  ) async {
    final expected = shift.kasSeharusnya;
    final ctrl = TextEditingController(text: expected.round().toString());
    final closed = await showDialog<ShiftModel>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final actual = double.tryParse(ctrl.text.trim()) ?? 0;
          final selisih = actual - expected;

          return AlertDialog(
            title: const Text('Tutup Shift Kasir'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _kv('Kas Awal',
                          CurrencyFormatter.formatIdr(shift.kasAwal)),
                      _kv('Total Penjualan Tunai',
                          CurrencyFormatter.formatIdr(shift.totalTunai)),
                      _kv('Total Non-Tunai (QRIS/Debit)',
                          CurrencyFormatter.formatIdr(shift.totalNonTunai)),
                      const Divider(),
                      _kv(
                        'Estimasi Kas Tunai di Laci',
                        CurrencyFormatter.formatIdr(expected),
                        bold: true,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: ctrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setDialogState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Kas Tunai Aktual di Laci (Rp)',
                          prefixText: 'Rp ',
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: selisih == 0
                              ? PosColors.sage.withValues(alpha: 0.12)
                              : PosColors.danger.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              selisih == 0
                                  ? 'Kas Klop'
                                  : selisih > 0
                                      ? 'Selisih Lebih (+)'
                                      : 'Selisih Kurang (-)',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: selisih == 0
                                    ? PosColors.sage
                                    : PosColors.danger,
                              ),
                            ),
                            Text(
                              CurrencyFormatter.formatIdr(selisih.abs()),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: selisih == 0
                                    ? PosColors.sage
                                    : PosColors.danger,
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
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Batal'),
              ),
              FilledButton(
                style:
                    FilledButton.styleFrom(backgroundColor: PosColors.danger),
                onPressed: () async {
                  final res = await shiftRepo.closeShift(
                    shift: shift,
                    kasAkhirAktual: actual,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, res);
                },
                child: const Text('Konfirmasi Tutup Shift'),
              ),
            ],
          );
        },
      ),
    );
    if (closed != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Shift ditutup. Selisih kas: ${CurrencyFormatter.formatIdr(closed.selisihKas)}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Manajemen Shift Kasir',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: openShift == null
                ? Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Belum ada shift kasir yang aktif untuk akun Anda.',
                          style: TextStyle(fontSize: 15),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () => _openShiftDialog(context),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Buka Shift Sekarang'),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: PosColors.sage.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'SHIFT AKTIF',
                              style: TextStyle(
                                color: PosColors.sage,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'Kasir: ${openShift!.kasirNama} • Dibuka ${DateFormatter.dateTime(openShift!.waktuBuka)}',
                            style: const TextStyle(color: PosColors.mutedText),
                          ),
                          const Spacer(),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: PosColors.danger,
                            ),
                            onPressed: () =>
                                _closeShiftDialog(context, openShift!),
                            icon: const Icon(Icons.stop_circle_outlined),
                            label: const Text('Tutup Shift'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _metricBox('Kas Awal', openShift!.kasAwal),
                          _metricBox('Total Tunai', openShift!.totalTunai),
                          _metricBox(
                              'Total Non-Tunai', openShift!.totalNonTunai),
                          _metricBox(
                            'Estimasi Kas Laci',
                            openShift!.kasSeharusnya,
                            highlight: true,
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'Riwayat Rekap Shift Kasir',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        if (allShifts.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('Belum ada riwayat shift.')),
            ),
          )
        else
          ...allShifts.map((s) {
            final isClosed = s.statusShift == ShiftStatus.closed;
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: isClosed
                      ? PosColors.softCream
                      : PosColors.sage.withValues(alpha: 0.16),
                  child: Icon(
                    isClosed ? Icons.lock_outline : Icons.lock_open_rounded,
                    color: isClosed ? PosColors.espresso : PosColors.sage,
                  ),
                ),
                title: Text(
                  '${s.kasirNama} • ${s.statusShift.label}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Buka: ${DateFormatter.dateTime(s.waktuBuka)}${s.waktuTutup != null ? ' • Tutup: ${DateFormatter.dateTime(s.waktuTutup!)}' : ''}\nKas Awal: ${CurrencyFormatter.formatIdr(s.kasAwal)} • Tunai: ${CurrencyFormatter.formatIdr(s.totalTunai)} • Non-Tunai: ${CurrencyFormatter.formatIdr(s.totalNonTunai)}',
                ),
                trailing: isClosed
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Aktual: ${CurrencyFormatter.formatIdr(s.kasAkhirAktual)}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'Selisih: ${CurrencyFormatter.formatIdr(s.selisihKas)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: s.selisihKas == 0
                                  ? PosColors.sage
                                  : PosColors.danger,
                            ),
                          ),
                        ],
                      )
                    : null,
              ),
            );
          }),
      ],
    );
  }

  Widget _metricBox(String label, double value, {bool highlight = false}) {
    return Container(
      width: 200,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: highlight ? PosColors.softCream : PosColors.canvas,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 12, color: PosColors.mutedText)),
          const SizedBox(height: 4),
          Text(
            CurrencyFormatter.formatIdr(value),
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: highlight ? PosColors.caramel : PosColors.espresso,
            ),
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k,
              style: TextStyle(
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              )),
          Text(v,
              style: TextStyle(
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              )),
        ],
      ),
    );
  }
}

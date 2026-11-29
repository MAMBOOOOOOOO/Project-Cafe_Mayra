import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';

class PromoManagementPage extends StatelessWidget {
  const PromoManagementPage({
    super.key,
    required this.promos,
    required this.promoRepo,
  });

  final List<PromoModel> promos;
  final PromoRepository promoRepo;

  Future<void> _openEditor(BuildContext context, [PromoModel? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.nama ?? '');
    final codeCtrl = TextEditingController(text: existing?.kode ?? '');
    final bannerCtrl =
        TextEditingController(text: existing?.bannerImageUrl ?? '');
    final valueCtrl = TextEditingController(
      text: existing != null
          ? CurrencyFormatter.formatNumber(existing.nilai)
          : '10',
    );
    final minCtrl = TextEditingController(
      text: existing != null
          ? CurrencyFormatter.formatNumber(existing.minBelanja)
          : '0',
    );
    final maxCtrl = TextEditingController(
      text: existing != null
          ? CurrencyFormatter.formatNumber(existing.maksDiskon)
          : '0',
    );
    PromoType tipe = existing?.tipe ?? PromoType.persen;
    bool isActive = existing?.isActive ?? true;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Buat Promo Baru' : 'Edit Promo'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 450),
            child: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama Promo',
                        hintText: 'Contoh: Promo Kenangan Pagi 15%',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: codeCtrl,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Kode Promo',
                        hintText: 'Contoh: MAYRA15',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: bannerCtrl,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'URL Foto Banner Promosi',
                        hintText: 'https://...',
                      ),
                    ),
                    if (bannerCtrl.text.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          height: 110,
                          width: double.infinity,
                          child: Image.network(
                            bannerCtrl.text.trim(),
                            fit: BoxFit.cover,
                            cacheWidth: 500,
                            filterQuality: FilterQuality.low,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) => Container(
                              color: PosColors.softCream,
                              alignment: Alignment.center,
                              child: const Text(
                                'Preview gambar tidak tersedia',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  const SizedBox(height: 12),
                  DropdownButtonFormField<PromoType>(
                    initialValue: tipe,
                    decoration: const InputDecoration(labelText: 'Tipe Promo'),
                    items: PromoType.values
                        .map((t) => DropdownMenuItem(
                              value: t,
                              child: Text(t.label),
                            ))
                        .toList(),
                    onChanged: (v) =>
                        setDialogState(() => tipe = v ?? PromoType.persen),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: valueCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: tipe == PromoType.persen
                          ? 'Nilai Potongan (%)'
                          : 'Nilai Potongan (Rp)',
                      prefixText: tipe == PromoType.nominal ? 'Rp ' : null,
                      suffixText: tipe == PromoType.persen ? '%' : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: minCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Min. Belanja (Rp)',
                            prefixText: 'Rp ',
                          ),
                        ),
                      ),
                      if (tipe == PromoType.persen) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: maxCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Maks. Potongan (0 = bebas)',
                              prefixText: 'Rp ',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Promo Aktif'),
                    value: isActive,
                    onChanged: (v) => setDialogState(() => isActive = v),
                  ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Simpan Promo'),
            ),
          ],
        ),
      ),
    );

    if (saved != true) return;
    final nilai = double.tryParse(valueCtrl.text.trim()) ?? 0;
    if (nameCtrl.text.trim().isEmpty || nilai <= 0) return;

    await promoRepo.upsertPromo(
      PromoModel(
        promoId: existing?.promoId ?? '',
        nama: nameCtrl.text.trim(),
        kode: codeCtrl.text.trim().toUpperCase().isEmpty
            ? 'PROMO'
            : codeCtrl.text.trim().toUpperCase(),
        tipe: tipe,
        nilai: nilai,
        minBelanja: double.tryParse(minCtrl.text.trim()) ?? 0,
        maksDiskon: tipe == PromoType.persen
            ? (double.tryParse(maxCtrl.text.trim()) ?? 0)
            : 0,
        bannerImageUrl: bannerCtrl.text.trim(),
        isActive: isActive,
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, PromoModel promo) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Promo?'),
        content: Text(
          'Promo "${promo.nama}" (${promo.kode}) akan dihapus permanen dari Aplikasi Customer.',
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
    if (confirmed == true) {
      await promoRepo.deletePromo(promo.promoId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Promo Eksklusif Aplikasi Customer',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
                Text(
                  'Kelola kode & banner promo yang tampil pada Aplikasi Customer Cafe Mayra (pengaturan tampilan Layar ke-2 ada di menu Konfigurasi Layar ke-2)',
                  style: TextStyle(color: PosColors.mutedText),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (promos.isEmpty)
                  OutlinedButton.icon(
                    onPressed: () => promoRepo.seedDefaultPromosIfEmpty(),
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Muat Promo Contoh'),
                  ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => _openEditor(context),
                  icon: const Icon(Icons.add),
                  label: const Text('Tambah Promo'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (promos.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text('Belum ada promo. Buat promo baru di atas.'),
              ),
            ),
          )
        else
          ...promos.map((p) {
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 56,
                    height: 56,
                    color: p.isActive
                        ? PosColors.caramel.withValues(alpha: 0.16)
                        : Colors.grey.shade200,
                    child: p.bannerImageUrl.isNotEmpty
                        ? Image.network(
                            p.bannerImageUrl,
                            fit: BoxFit.cover,
                            cacheWidth: 160,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) => Icon(
                              Icons.local_offer_rounded,
                              color: p.isActive
                                  ? PosColors.caramel
                                  : Colors.grey,
                            ),
                          )
                        : Icon(
                            Icons.local_offer_rounded,
                            color: p.isActive ? PosColors.caramel : Colors.grey,
                          ),
                  ),
                ),
                title: Row(
                  children: [
                    Text(
                      p.nama,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: PosColors.softCream,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        p.kode,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: Text(p.benefitSummary),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: p.isActive,
                      onChanged: (v) => promoRepo.toggleActive(p.promoId, v),
                    ),
                    IconButton(
                      tooltip: 'Edit Promo',
                      onPressed: () => _openEditor(context, p),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: 'Hapus Promo',
                      onPressed: () => _confirmDelete(context, p),
                      icon: const Icon(Icons.delete_outline,
                          color: PosColors.danger),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

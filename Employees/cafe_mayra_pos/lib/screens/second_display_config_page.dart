import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/window_launcher.dart';
import '../theme/pos_theme.dart';
import '../widgets/media_gallery_dialog.dart';
import '../widgets/searchable_keyword_dropdown.dart';
import '../widgets/unsaved_settings_bar.dart';
import 'customer_display_window_page.dart';

class SecondDisplayConfigPage extends StatefulWidget {
  const SecondDisplayConfigPage({
    super.key,
    required this.settings,
    required this.menus,
    this.activeBranchId = '',
    this.settingsRepo,
    this.mediaRepo,
    this.initialMedia,
    this.onSaveSettings,
  });

  final CafeSettings settings;
  final List<MenuItemModel> menus;
  final String activeBranchId;
  final SettingsRepository? settingsRepo;
  final MediaRepository? mediaRepo;
  final List<MediaImageItem>? initialMedia;
  final Future<void> Function(CafeSettings updated)? onSaveSettings;

  @override
  State<SecondDisplayConfigPage> createState() =>
      _SecondDisplayConfigPageState();
}

class _SecondDisplayConfigPageState extends State<SecondDisplayConfigPage> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _welcomeCtrl;

  late CafeSettings _baseline;
  late bool _showShowcase;
  late bool _showMenus;
  late bool _showQrisConfirm;
  late String _transition;
  late int _intervalSeconds;
  late int _durationMs;
  late List<DisplayCustomSlide> _customSlides;
  bool _saving = false;
  bool _previewSplitQris = false;
  bool _syncing = false;

  void _onTextChanged() {
    if (!_syncing && mounted) setState(() {});
  }

  Widget _bezelTab({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: selected ? PosColors.caramel : Colors.white12,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : Colors.white70,
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController()..addListener(_onTextChanged);
    _welcomeCtrl = TextEditingController()..addListener(_onTextChanged);
    _syncFromWidget(widget.settings);
  }

  @override
  void didUpdateWidget(covariant SecondDisplayConfigPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings && !_saving && !_hasChanges) {
      _syncFromWidget(widget.settings);
    }
  }

  void _syncFromWidget(CafeSettings s) {
    _syncing = true;
    try {
      _baseline = s;
      _titleCtrl.text = s.displayTitle;
      _welcomeCtrl.text = s.displayWelcomeMessage;
      _showShowcase = s.displayShowShowcase;
      _showMenus = s.displayShowMenus;
      _showQrisConfirm = s.displayShowQrisConfirmButton;
      _transition = const ['slide', 'fade', 'scale', 'flip']
              .contains(s.carouselTransition)
          ? s.carouselTransition
          : 'slide';
      _intervalSeconds = const [2, 3, 4, 5, 8]
              .contains(s.carouselIntervalSeconds)
          ? s.carouselIntervalSeconds
          : 4;
      _durationMs = const [250, 450, 700, 1000]
              .contains(s.carouselTransitionDurationMs)
          ? s.carouselTransitionDurationMs
          : 450;
      _customSlides = List<DisplayCustomSlide>.from(s.displayCustomSlides);
    } finally {
      _syncing = false;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _welcomeCtrl.dispose();
    super.dispose();
  }

  CafeSettings get _draftSettings => _baseline.copyWith(
        displayTitle: _titleCtrl.text.trim().isEmpty
            ? 'Produk Unggulan Hari Ini'
            : _titleCtrl.text.trim(),
        displayWelcomeMessage: _welcomeCtrl.text.trim().isEmpty
            ? 'Rincian pesanan & QRIS pembayaran akan muncul otomatis di layar ini saat kasir menginput pesanan.'
            : _welcomeCtrl.text.trim(),
        displayShowShowcase: _showShowcase,
        displayShowMenus: _showMenus,
        displayShowQrisConfirmButton: _showQrisConfirm,
        carouselTransition: _transition,
        carouselIntervalSeconds: _intervalSeconds,
        carouselTransitionDurationMs: _durationMs,
        displayCustomSlides: _customSlides,
      );

  bool _slidesDiffer(
    List<DisplayCustomSlide> a,
    List<DisplayCustomSlide> b,
  ) {
    if (a.length != b.length) return true;
    for (int i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].badge != b[i].badge ||
          a[i].title != b[i].title ||
          a[i].subtitle != b[i].subtitle ||
          a[i].imageUrl != b[i].imageUrl ||
          a[i].isActive != b[i].isActive) {
        return true;
      }
    }
    return false;
  }

  bool get _hasChanges {
    final d = _draftSettings;
    final b = _baseline;
    return d.displayTitle != b.displayTitle ||
        d.displayWelcomeMessage != b.displayWelcomeMessage ||
        d.displayShowShowcase != b.displayShowShowcase ||
        d.displayShowMenus != b.displayShowMenus ||
        d.displayShowQrisConfirmButton != b.displayShowQrisConfirmButton ||
        d.carouselTransition != b.carouselTransition ||
        d.carouselIntervalSeconds != b.carouselIntervalSeconds ||
        d.carouselTransitionDurationMs != b.carouselTransitionDurationMs ||
        _slidesDiffer(d.displayCustomSlides, b.displayCustomSlides);
  }

  Future<void> _openSlideEditor([int? editIndex]) async {
    final existing = editIndex != null ? _customSlides[editIndex] : null;
    final result = await showDialog<DisplayCustomSlide>(
      context: context,
      builder: (_) => _SlideEditorDialog(
        existing: existing,
        settings: _draftSettings,
        menus: widget.menus,
        mediaRepo: widget.mediaRepo,
        initialMedia: widget.initialMedia,
        activeBranchId: widget.activeBranchId,
      ),
    );

    if (result != null && mounted) {
      setState(() {
        if (editIndex != null) {
          _customSlides[editIndex] = result;
        } else {
          _customSlides.add(result);
        }
      });
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final updated = _draftSettings;
      if (widget.onSaveSettings != null) {
        await widget.onSaveSettings!(updated);
      } else if (widget.settingsRepo != null) {
        await widget.settingsRepo!.saveSettings(updated);
      }
      if (!mounted) return;
      setState(() => _baseline = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: PosColors.sage,
          content: Text('Konfigurasi Layar ke-2 disimpan & tersinkronisasi.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _openSecondMonitor() {
    final branchId = widget.activeBranchId.trim();
    final opened = WindowLauncher.openCustomerDisplayWindow(branchId: branchId);
    if (!opened) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => CustomerDisplayWindowPage(initialBranchId: branchId),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final previewSettings = _draftSettings;
    final displayUrl =
        WindowLauncher.customerDisplayUrl(branchId: widget.activeBranchId.trim());
    final dirty = _hasChanges;

    return Stack(
      children: [
        Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                children: [
            LayoutBuilder(
              builder: (context, c) {
                const titleBlock = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Konfigurasi Layar ke-2 (Customer Display)',
                      style:
                          TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Atur tampilan showcase, pesan sambutan, konfirmasi QRIS, dan animasi slide untuk monitor pelanggan.',
                      style: TextStyle(color: PosColors.mutedText),
                    ),
                  ],
                );
                final openBtn = OutlinedButton.icon(
                  onPressed: _openSecondMonitor,
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Buka Layar ke-2'),
                );
                if (c.maxWidth >= 680) {
                  return Row(
                    children: [
                      const Expanded(child: titleBlock),
                      const SizedBox(width: 12),
                      openBtn,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleBlock,
                    const SizedBox(height: 10),
                    openBtn,
                  ],
                );
              },
            ),
        const SizedBox(height: 16),

        // Preview Section
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LayoutBuilder(
                  builder: (context, hdrC) {
                    final urlChip = InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () async {
                        await Clipboard.setData(
                            ClipboardData(text: displayUrl));
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('URL disalin: $displayUrl'),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: PosColors.softCream,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.link_rounded, size: 15),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                displayUrl,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                    if (hdrC.maxWidth >= 620) {
                      return Row(
                        children: [
                          const Icon(Icons.monitor_rounded,
                              color: PosColors.caramel),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Pratinjau Langsung Layar ke-2',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          urlChip,
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.monitor_rounded,
                                color: PosColors.caramel),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Pratinjau Langsung Layar ke-2',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        urlChip,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                Container(
                  decoration: BoxDecoration(
                    color: PosColors.espresso,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: PosColors.border),
                  ),
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                  child: Column(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 500),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              color: PosColors.canvas,
                              alignment: Alignment.center,
                              child: FittedBox(
                                fit: BoxFit.contain,
                                child: SizedBox(
                                  width: 1280,
                                  height: 720,
                                  child: CustomerDisplayContent(
                                    settings: previewSettings,
                                    menus: widget.menus,
                                    isPreview: true,
                                    state: _previewSplitQris
                                        ? CustomerDisplayState(
                                            items: [
                                              OrderItem(
                                                menuId: widget.menus.isNotEmpty
                                                    ? widget.menus.first.menuId
                                                    : 'preview_1',
                                                namaMenu: widget
                                                        .menus.isNotEmpty
                                                    ? widget.menus.first.nama
                                                    : 'Caramel Macchiato',
                                                hargaSatuan: widget
                                                        .menus.isNotEmpty
                                                    ? widget.menus.first
                                                        .hargaSetelahDiskon
                                                    : 26000,
                                                qty: 1,
                                              ),
                                            ],
                                            subtotal: widget.menus.isNotEmpty
                                                ? widget.menus.first
                                                    .hargaSetelahDiskon
                                                : 26000,
                                            totalHarga: widget.menus.isNotEmpty
                                                ? widget.menus.first
                                                    .hargaSetelahDiskon
                                                : 26000,
                                            orderNumber: 'TRX-PREVIEW-001',
                                            customerName: 'Pelanggan Umum',
                                            paymentMode: 'qris',
                                            qrisPayload: OrderCalculator
                                                .buildQrisPayload(
                                              merchantId: previewSettings
                                                  .qrisMerchantId,
                                              orderNumber: 'TRX-PREVIEW-001',
                                              totalHarga:
                                                  widget.menus.isNotEmpty
                                                      ? widget.menus.first
                                                          .hargaSetelahDiskon
                                                      : 26000,
                                            ),
                                          )
                                        : const CustomerDisplayState(),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _bezelTab(
                                label: 'Tampilan Idle',
                                selected: !_previewSplitQris,
                                onTap: () =>
                                    setState(() => _previewSplitQris = false),
                              ),
                              const SizedBox(width: 6),
                              _bezelTab(
                                label: 'Simulasi QRIS',
                                selected: _previewSplitQris,
                                onTap: () =>
                                    setState(() => _previewSplitQris = true),
                              ),
                            ],
                          ),
                          Text(
                            _showQrisConfirm
                                ? 'Tombol Konfirmasi QRIS: Tampil'
                                : 'Tombol Konfirmasi QRIS: Tersembunyi',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _showQrisConfirm
                                  ? const Color(0xFFB7E1A1)
                                  : Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Content & Layout Settings
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.tune_rounded, color: PosColors.caramel),
                    SizedBox(width: 8),
                    Text(
                      'Konten & Fitur Layar ke-2',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _titleCtrl,
                  inputFormatters: InputValidators.maxLength(160),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Subjudul Showcase',
                    hintText: 'Contoh: Produk Unggulan & Promo Hari Ini',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _welcomeCtrl,
                  inputFormatters: InputValidators.maxLength(160),
                  maxLines: 2,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Pesan Sambutan Saat Belum Ada Pesanan',
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tampilkan Panel Showcase (Kiri)'),
                  subtitle: const Text(
                    'Jika dimatikan, layar ke-2 fokus penuh menampilkan rincian pesanan & QRIS.',
                  ),
                  value: _showShowcase,
                  onChanged: (v) => setState(() => _showShowcase = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tampilkan Slide Menu Produk di Showcase'),
                  subtitle: const Text(
                    'Menampilkan foto & harga menu unggulan yang sedang tersedia.',
                  ),
                  value: _showMenus,
                  onChanged: _showShowcase
                      ? (v) => setState(() => _showMenus = v)
                      : null,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Tampilkan Tombol Konfirmasi Pembayaran QRIS',
                  ),
                  subtitle: const Text(
                    'Pelanggan dapat menekan Konfirmasi Pembayaran QRIS langsung di monitor ke-2.',
                  ),
                  value: _showQrisConfirm,
                  onChanged: (v) => setState(() => _showQrisConfirm = v),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Custom Image & Text Slides
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.photo_library_outlined,
                        color: PosColors.caramel),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Slide Custom (Gambar & Tulisan)',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Tambahkan gambar & tulisan khusus untuk ditampilkan pada showcase Layar ke-2.',
                            style: TextStyle(
                              fontSize: 12,
                              color: PosColors.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: () => _openSlideEditor(),
                      icon: const Icon(Icons.add_photo_alternate_rounded,
                          size: 18),
                      label: const Text('Tambah Slide'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_customSlides.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: PosColors.canvas,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: PosColors.border),
                    ),
                    child: const Text(
                      'Belum ada slide custom. Klik "Tambah Slide" untuk menambahkan gambar dan tulisan khusus.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: PosColors.mutedText),
                    ),
                  )
                else
                  ...List.generate(_customSlides.length, (i) {
                    final slide = _customSlides[i];
                    return Card(
                      color: PosColors.canvas,
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: 56,
                            height: 56,
                            color: PosColors.softCream,
                            child: slide.imageUrl.isNotEmpty
                                ? CafeImageView(
                                    source: slide.imageUrl,
                                    fit: BoxFit.cover,
                                    cacheWidth: 160,
                                    fallback: const Icon(
                                      Icons.image_outlined,
                                      color: PosColors.caramel,
                                    ),
                                  )
                                : const Icon(
                                    Icons.image_outlined,
                                    color: PosColors.caramel,
                                  ),
                          ),
                        ),
                        title: Text(
                          '${slide.badge} • ${slide.title}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          slide.subtitle.isNotEmpty
                              ? slide.subtitle
                              : '(Tanpa subjudul)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch(
                              value: slide.isActive,
                              onChanged: (v) => setState(() {
                                _customSlides[i] = slide.copyWith(isActive: v);
                              }),
                            ),
                            IconButton(
                              tooltip: 'Edit Slide',
                              onPressed: () => _openSlideEditor(i),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            IconButton(
                              tooltip: 'Hapus Slide',
                              onPressed: () => setState(
                                  () => _customSlides.removeAt(i)),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                color: PosColors.danger,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Carousel Animation & Timing
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.animation_rounded, color: PosColors.caramel),
                    SizedBox(width: 8),
                    Text(
                      'Animasi & Durasi Carousel Showcase',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 14,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 225,
                      child: SearchableKeywordDropdown<String>(
                        value: _transition,
                        decoration:
                            const InputDecoration(labelText: 'Efek Transisi'),
                        options: const [
                          SearchableKeywordOption(
                              value: 'slide', label: 'Slide (Geser)'),
                          SearchableKeywordOption(
                              value: 'fade', label: 'Fade (Pudar)'),
                          SearchableKeywordOption(
                              value: 'scale', label: 'Zoom (Skala)'),
                          SearchableKeywordOption(
                              value: 'flip', label: 'Flip 3D (Putar)'),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _transition = v);
                        },
                      ),
                    ),
                    SizedBox(
                      width: 210,
                      child: SearchableKeywordDropdown<int>(
                        value: _durationMs,
                        decoration: const InputDecoration(
                            labelText: 'Kecepatan Transisi'),
                        options: const [
                          SearchableKeywordOption(
                              value: 250, label: 'Cepat (250 ms)'),
                          SearchableKeywordOption(
                              value: 450, label: 'Normal (450 ms)'),
                          SearchableKeywordOption(
                              value: 700, label: 'Halus (700 ms)'),
                          SearchableKeywordOption(
                              value: 1000, label: 'Lambat (1000 ms)'),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _durationMs = v);
                        },
                      ),
                    ),
                    SizedBox(
                      width: 195,
                      child: SearchableKeywordDropdown<int>(
                        value: _intervalSeconds,
                        decoration: const InputDecoration(
                            labelText: 'Interval Ganti Slide'),
                        options: const [
                          SearchableKeywordOption(value: 2, label: '2 detik'),
                          SearchableKeywordOption(value: 3, label: '3 detik'),
                          SearchableKeywordOption(value: 4, label: '4 detik'),
                          SearchableKeywordOption(value: 5, label: '5 detik'),
                          SearchableKeywordOption(value: 8, label: '8 detik'),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _intervalSeconds = v);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
                    SizedBox(height: dirty ? 96 : 24),
                  ],
                ),
              ),
          ],
        ),
        UnsavedSettingsBar(
          visible: dirty,
          saving: _saving,
          onSave: _save,
          onReset: () => setState(() => _syncFromWidget(_baseline)),
        ),
      ],
    );
  }
}

class _SlideEditorDialog extends StatefulWidget {
  const _SlideEditorDialog({
    this.existing,
    this.settings = const CafeSettings(),
    this.menus = const [],
    this.mediaRepo,
    this.initialMedia,
    this.activeBranchId = '',
  });

  final DisplayCustomSlide? existing;
  final CafeSettings settings;
  final List<MenuItemModel> menus;
  final MediaRepository? mediaRepo;
  final List<MediaImageItem>? initialMedia;
  final String activeBranchId;

  @override
  State<_SlideEditorDialog> createState() => _SlideEditorDialogState();
}

class _SlideEditorDialogState extends State<_SlideEditorDialog> {
  late final TextEditingController _badgeCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _subtitleCtrl;
  late final TextEditingController _imageCtrl;
  late bool _active;

  @override
  void initState() {
    super.initState();
    _badgeCtrl =
        TextEditingController(text: widget.existing?.badge ?? 'SPESIAL');
    _titleCtrl = TextEditingController(text: widget.existing?.title ?? '');
    _subtitleCtrl =
        TextEditingController(text: widget.existing?.subtitle ?? '');
    _imageCtrl = TextEditingController(text: widget.existing?.imageUrl ?? '');
    _active = widget.existing?.isActive ?? true;
  }

  @override
  void dispose() {
    _badgeCtrl.dispose();
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _imageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Tambah Slide Custom Layar ke-2'
            : 'Edit Slide Custom',
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _badgeCtrl,
                  inputFormatters: InputValidators.maxLength(30),
                  decoration: const InputDecoration(
                    labelText: 'Label / Badge',
                    hintText: 'Contoh: SPESIAL, BARU, INFO',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _titleCtrl,
                  inputFormatters: InputValidators.maxLength(80),
                  decoration: const InputDecoration(
                    labelText: 'Judul Tulisan di Layar',
                    hintText: 'Contoh: Es Kopi Susu Gula Aren',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _subtitleCtrl,
                  inputFormatters: InputValidators.maxLength(160),
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Subjudul / Deskripsi Tulisan',
                    hintText: 'Contoh: Pesan sekarang lewat Aplikasi Customer!',
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: PosColors.softCream,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: 96,
                          height: 72,
                          color: Colors.white,
                          child: _imageCtrl.text.trim().isNotEmpty
                              ? CafeImageView(
                                  source: _imageCtrl.text.trim(),
                                  fit: BoxFit.cover,
                                  cacheWidth: 320,
                                  fallback: const Icon(
                                    Icons.image_not_supported_outlined,
                                    color: PosColors.mutedText,
                                  ),
                                )
                              : const Icon(
                                  Icons.photo_camera_outlined,
                                  color: PosColors.caramel,
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Foto Slide Layar ke-2',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Pilih atau upload foto dari Galeri Database tanpa URL.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: PosColors.mutedText,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                FilledButton.tonal(
                                  onPressed: () async {
                                    final picked =
                                        await showMediaGalleryDialog(
                                      context,
                                      settings: widget.settings,
                                      menus: widget.menus,
                                      mediaRepo: widget.mediaRepo,
                                      initialMedia: widget.initialMedia,
                                      activeBranchId: widget.activeBranchId,
                                      pickerMode: true,
                                    );
                                    if (picked != null && mounted) {
                                      setState(() => _imageCtrl.text = picked);
                                    }
                                  },
                                  child: const Text('Ubah'),
                                ),
                                if (_imageCtrl.text.trim().isNotEmpty)
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: PosColors.danger,
                                    ),
                                    onPressed: () =>
                                        setState(() => _imageCtrl.clear()),
                                    child: const Text('Hapus'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aktifkan Slide Ini'),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            if (_titleCtrl.text.trim().isEmpty) return;
            Navigator.pop(
              context,
              DisplayCustomSlide(
                id: widget.existing?.id ??
                    DateTime.now().microsecondsSinceEpoch.toString(),
                badge: _badgeCtrl.text.trim().isEmpty
                    ? 'SPESIAL'
                    : _badgeCtrl.text.trim(),
                title: _titleCtrl.text.trim(),
                subtitle: _subtitleCtrl.text.trim(),
                imageUrl: widget.settings.resolveMediaImageUrl(_imageCtrl.text),
                isActive: _active,
              ),
            );
          },
          child: const Text('Simpan Slide'),
        ),
      ],
    );
  }
}

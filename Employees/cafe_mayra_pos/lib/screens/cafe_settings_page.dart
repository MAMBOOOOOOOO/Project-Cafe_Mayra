import 'dart:convert';
import 'dart:typed_data';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/image_picker_helper.dart';
import '../services/settings_backup_service.dart';
import '../services/thermal_connection_service.dart';
import '../services/thermal_printer_service.dart';
import '../theme/pos_theme.dart';
import '../widgets/unsaved_settings_bar.dart';

class CafeSettingsPage extends StatefulWidget {
  const CafeSettingsPage({
    super.key,
    required this.settings,
    this.settingsRepo,
    this.orders = const [],
    this.menus = const [],
    this.inventory = const [],
    this.onSaveSettings,
    this.onOpenReports,
    this.onOpenDebugReset,
  });

  final CafeSettings settings;
  final SettingsRepository? settingsRepo;
  final List<OrderModel> orders;
  final List<MenuItemModel> menus;
  final List<InventoryItem> inventory;
  final Future<void> Function(CafeSettings updated)? onSaveSettings;
  final VoidCallback? onOpenReports;
  final VoidCallback? onOpenDebugReset;

  @override
  State<CafeSettingsPage> createState() => _CafeSettingsPageState();
}

class _BankAccountControllers {
  _BankAccountControllers(TransferBankAccount account)
      : bank = TextEditingController(text: account.bankName),
        number = TextEditingController(text: account.accountNumber),
        holder = TextEditingController(text: account.accountHolder);

  final TextEditingController bank;
  final TextEditingController number;
  final TextEditingController holder;

  TransferBankAccount toModel() => TransferBankAccount(
        bankName: bank.text.trim(),
        accountNumber: number.text.trim(),
        accountHolder: holder.text.trim(),
      );

  void dispose() {
    bank.dispose();
    number.dispose();
    holder.dispose();
  }
}

class _CafeSettingsPageState extends State<CafeSettingsPage> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _sloganCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _headerCtrl;
  late final TextEditingController _footerCtrl;
  late final TextEditingController _receiptPromoCtrl;
  late final TextEditingController _wifiNameCtrl;
  late final TextEditingController _wifiPasswordCtrl;
  late final TextEditingController _taxCtrl;
  late final TextEditingController _serviceCtrl;
  late final TextEditingController _qrisIdCtrl;
  late final TextEditingController _mediaBaseUrlCtrl;
  late final TextEditingController _mediaUploadUrlCtrl;

  final List<_BankAccountControllers> _bankCtrls = [];

  late CafeSettings _baseline;
  late String _printMode;
  late int _serialBaudRate;
  late String _selectedPrinterName;
  late int _paperMm;
  late bool _printLogo;
  late String _receiptLogoBase64;
  late bool _receiptShowSlogan;
  late bool _receiptShowBranch;
  late bool _receiptShowPhone;
  late bool _receiptShowCustomizations;
  late bool _receiptShowWifi;
  late bool _autoPrintReceipt;
  late bool _enableSecondDisplay;
  late bool _tunai;
  late bool _qris;
  late bool _debit;
  late bool _kredit;
  late String _qrisImageBase64;

  Uint8List? _cachedLogoBytes;
  String _cachedLogoSource = '';
  Uint8List? _cachedQrisBytes;
  String _cachedQrisSource = '';
  bool _saving = false;
  bool _testingPrint = false;
  bool _connectingPrinter = false;

  bool _syncing = false;

  void _onChanged() {
    if (!_syncing && mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController()..addListener(_onChanged);
    _phoneCtrl = TextEditingController()..addListener(_onChanged);
    _sloganCtrl = TextEditingController()..addListener(_onChanged);
    _addressCtrl = TextEditingController()..addListener(_onChanged);
    _headerCtrl = TextEditingController()..addListener(_onChanged);
    _footerCtrl = TextEditingController()..addListener(_onChanged);
    _receiptPromoCtrl = TextEditingController()..addListener(_onChanged);
    _wifiNameCtrl = TextEditingController()..addListener(_onChanged);
    _wifiPasswordCtrl = TextEditingController()..addListener(_onChanged);
    _taxCtrl = TextEditingController()..addListener(_onChanged);
    _serviceCtrl = TextEditingController()..addListener(_onChanged);
    _qrisIdCtrl = TextEditingController()..addListener(_onChanged);
    _mediaBaseUrlCtrl = TextEditingController()..addListener(_onChanged);
    _mediaUploadUrlCtrl = TextEditingController()..addListener(_onChanged);
    _syncFromWidget(widget.settings, fallbackBankIfEmpty: true);
  }

  @override
  void didUpdateWidget(covariant CafeSettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings && !_saving && !_hasChanges) {
      _syncFromWidget(widget.settings, fallbackBankIfEmpty: false);
    }
  }

  void _clearBankControllers() {
    for (final c in _bankCtrls) {
      c.dispose();
    }
    _bankCtrls.clear();
  }

  void _setBankControllers(
    List<TransferBankAccount> accounts, {
    bool fallbackIfEmpty = false,
  }) {
    _clearBankControllers();
    final source = (accounts.isEmpty && fallbackIfEmpty)
        ? const [
            TransferBankAccount(
              bankName: 'BCA',
              accountNumber: '000-000-000',
              accountHolder: 'Cafe Mayra',
            ),
          ]
        : accounts.take(3).toList();
    for (final acc in source) {
      final ctrl = _BankAccountControllers(acc);
      ctrl.bank.addListener(_onChanged);
      ctrl.number.addListener(_onChanged);
      ctrl.holder.addListener(_onChanged);
      _bankCtrls.add(ctrl);
    }
  }

  void _syncFromWidget(CafeSettings s, {bool fallbackBankIfEmpty = false}) {
    _syncing = true;
    try {
      _baseline = s;
      _nameCtrl.text = s.namaKafe;
      _phoneCtrl.text = s.telepon;
      _sloganCtrl.text = s.slogan;
      _addressCtrl.text = s.alamat;
      _headerCtrl.text = s.headerStruk;
      _footerCtrl.text = s.footerStruk;
      _receiptPromoCtrl.text = s.receiptPromoText;
      _wifiNameCtrl.text = s.receiptWifiName;
      _wifiPasswordCtrl.text = s.receiptWifiPassword;
      _taxCtrl.text = s.pajakPersen.toString();
      _serviceCtrl.text = s.servicePersen.toString();
      _qrisIdCtrl.text = s.qrisMerchantId;
      _mediaBaseUrlCtrl.text = s.mediaBaseUrl;
      _mediaUploadUrlCtrl.text = s.mediaUploadUrl;
      _printMode = s.printMode;
      _serialBaudRate = const [9600, 19200, 38400, 57600, 115200]
              .contains(s.serialBaudRate)
          ? s.serialBaudRate
          : 9600;
      _selectedPrinterName = s.selectedPrinterName;
      _paperMm = (s.paperSizeMm == 58 || s.paperSizeMm == 80)
          ? s.paperSizeMm
          : 58;
      _printLogo = s.printLogo;
      _receiptLogoBase64 = s.receiptLogoBase64;
      _receiptShowSlogan = s.receiptShowSlogan;
      _receiptShowBranch = s.receiptShowBranch;
      _receiptShowPhone = s.receiptShowPhone;
      _receiptShowCustomizations = s.receiptShowCustomizations;
      _receiptShowWifi = s.receiptShowWifi;
      _autoPrintReceipt = s.autoPrintReceipt;
      _enableSecondDisplay = s.enableSecondDisplay;
      _tunai = s.tunaiEnabled;
      _qris = s.qrisEnabled;
      _debit = s.debitEnabled;
      _kredit = s.kreditEnabled;
      _qrisImageBase64 = s.qrisImageBase64;
      _setBankControllers(
        s.transferAccounts,
        fallbackIfEmpty: fallbackBankIfEmpty && s.transferAccounts.isEmpty,
      );
    } finally {
      _syncing = false;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _sloganCtrl.dispose();
    _addressCtrl.dispose();
    _headerCtrl.dispose();
    _footerCtrl.dispose();
    _receiptPromoCtrl.dispose();
    _wifiNameCtrl.dispose();
    _wifiPasswordCtrl.dispose();
    _taxCtrl.dispose();
    _serviceCtrl.dispose();
    _qrisIdCtrl.dispose();
    _mediaBaseUrlCtrl.dispose();
    _mediaUploadUrlCtrl.dispose();
    _clearBankControllers();
    super.dispose();
  }

  List<TransferBankAccount> get _currentAccounts => _bankCtrls
      .map((c) => c.toModel())
      .where(
        (a) =>
            a.bankName.isNotEmpty ||
            a.accountNumber.isNotEmpty ||
            a.accountHolder.isNotEmpty,
      )
      .toList();

  CafeSettings get _draftSettings => _baseline.copyWith(
        namaKafe: _nameCtrl.text.trim(),
        slogan: _sloganCtrl.text.trim(),
        alamat: _addressCtrl.text.trim(),
        telepon: _phoneCtrl.text.trim(),
        headerStruk: _headerCtrl.text.trim(),
        footerStruk: _footerCtrl.text.trim(),
        receiptPromoText: _receiptPromoCtrl.text.trim(),
        receiptWifiName: _wifiNameCtrl.text.trim(),
        receiptWifiPassword: _wifiPasswordCtrl.text.trim(),
        pajakPersen:
            (InputValidators.parseDecimal(_taxCtrl.text) ?? 0).clamp(0.0, 100.0),
        servicePersen:
            (InputValidators.parseDecimal(_serviceCtrl.text) ?? 0)
                .clamp(0.0, 100.0),
        printMode: _printMode,
        serialBaudRate: _serialBaudRate,
        selectedPrinterName: _selectedPrinterName,
        paperSizeMm: _paperMm,
        printLogo: _printLogo,
        receiptLogoBase64: _receiptLogoBase64,
        receiptShowSlogan: _receiptShowSlogan,
        receiptShowBranch: _receiptShowBranch,
        receiptShowPhone: _receiptShowPhone,
        receiptShowCustomizations: _receiptShowCustomizations,
        receiptShowWifi: _receiptShowWifi,
        autoPrintReceipt: _autoPrintReceipt,
        enableSecondDisplay: _enableSecondDisplay,
        tunaiEnabled: _tunai,
        qrisEnabled: _qris,
        debitEnabled: _debit,
        kreditEnabled: _kredit,
        qrisMerchantId: _qrisIdCtrl.text.trim(),
        qrisImageBase64: _qrisImageBase64,
        transferAccounts: _currentAccounts,
        mediaBaseUrl: _mediaBaseUrlCtrl.text.trim().isNotEmpty
            ? _mediaBaseUrlCtrl.text.trim()
            : CafeSettings.defaultMediaBaseUrl,
        mediaUploadUrl: _mediaUploadUrlCtrl.text.trim().isNotEmpty
            ? _mediaUploadUrlCtrl.text.trim()
            : CafeSettings.defaultMediaUploadUrl,
      );

  bool _listEquals<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  bool get _hasChanges {
    final b = _baseline;
    final d = _draftSettings;
    return d.namaKafe != b.namaKafe.trim() ||
        d.slogan != b.slogan.trim() ||
        d.alamat != b.alamat.trim() ||
        d.telepon != b.telepon.trim() ||
        d.headerStruk != b.headerStruk.trim() ||
        d.footerStruk != b.footerStruk.trim() ||
        d.receiptPromoText != b.receiptPromoText.trim() ||
        d.receiptWifiName != b.receiptWifiName.trim() ||
        d.receiptWifiPassword != b.receiptWifiPassword.trim() ||
        d.pajakPersen != b.pajakPersen ||
        d.servicePersen != b.servicePersen ||
        d.printMode != b.printMode ||
        d.serialBaudRate != b.serialBaudRate ||
        d.selectedPrinterName != b.selectedPrinterName ||
        d.paperSizeMm != b.paperSizeMm ||
        d.printLogo != b.printLogo ||
        d.receiptLogoBase64 != b.receiptLogoBase64 ||
        d.receiptShowSlogan != b.receiptShowSlogan ||
        d.receiptShowBranch != b.receiptShowBranch ||
        d.receiptShowPhone != b.receiptShowPhone ||
        d.receiptShowCustomizations != b.receiptShowCustomizations ||
        d.receiptShowWifi != b.receiptShowWifi ||
        d.autoPrintReceipt != b.autoPrintReceipt ||
        d.enableSecondDisplay != b.enableSecondDisplay ||
        d.tunaiEnabled != b.tunaiEnabled ||
        d.qrisEnabled != b.qrisEnabled ||
        d.debitEnabled != b.debitEnabled ||
        d.kreditEnabled != b.kreditEnabled ||
        d.qrisMerchantId != b.qrisMerchantId.trim() ||
        d.qrisImageBase64 != b.qrisImageBase64 ||
        d.mediaBaseUrl != b.mediaBaseUrl ||
        d.mediaUploadUrl != b.mediaUploadUrl ||
        !_listEquals(d.transferAccounts, b.transferAccounts);
  }

  Uint8List? _decodedLogoBytes() {
    if (_receiptLogoBase64.trim().isEmpty) {
      _cachedLogoSource = '';
      _cachedLogoBytes = null;
      return null;
    }
    if (_cachedLogoSource == _receiptLogoBase64 && _cachedLogoBytes != null) {
      return _cachedLogoBytes;
    }
    try {
      final bytes = base64Decode(_receiptLogoBase64.trim());
      _cachedLogoSource = _receiptLogoBase64;
      _cachedLogoBytes = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> _pickReceiptLogo() async {
    final encoded = await pickImageAsBase64(maxDimension: 480);
    if (!mounted) return;
    if (encoded == null || encoded.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tidak ada gambar logo yang dipilih (atau upload tidak didukung di platform ini).',
          ),
        ),
      );
      return;
    }
    setState(() {
      _receiptLogoBase64 = encoded;
      _printLogo = true;
    });
  }

  Uint8List? _decodedQrisBytes() {
    if (_qrisImageBase64.isEmpty) {
      _cachedQrisSource = '';
      _cachedQrisBytes = null;
      return null;
    }
    if (_cachedQrisSource == _qrisImageBase64 && _cachedQrisBytes != null) {
      return _cachedQrisBytes;
    }
    try {
      final bytes = base64Decode(_qrisImageBase64);
      _cachedQrisSource = _qrisImageBase64;
      _cachedQrisBytes = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  String? _validateBeforeSave() {
    final nameErr = InputValidators.validateText(
      _nameCtrl.text,
      label: 'Nama Kafe',
      minLength: 2,
      maxLength: 80,
    );
    if (nameErr != null) return nameErr;

    final phoneErr = InputValidators.validatePhone(
      _phoneCtrl.text,
      required: false,
      label: 'Nomor Telepon',
    );
    if (phoneErr != null) return phoneErr;

    final taxErr = InputValidators.validatePercent(
      _taxCtrl.text,
      label: 'Pajak (%)',
    );
    if (taxErr != null) return taxErr;

    final serviceErr = InputValidators.validatePercent(
      _serviceCtrl.text,
      label: 'Biaya Layanan (%)',
    );
    if (serviceErr != null) return serviceErr;

    final mediaBaseErr = InputValidators.validateUrl(
      _mediaBaseUrlCtrl.text,
      required: false,
      label: 'Folder Gambar Server',
    );
    if (mediaBaseErr != null) return mediaBaseErr;

    final mediaUploadErr = InputValidators.validateUrl(
      _mediaUploadUrlCtrl.text,
      required: false,
      label: 'Endpoint Upload Foto Server',
    );
    if (mediaUploadErr != null) return mediaUploadErr;

    return null;
  }

  Future<void> _save({String message = 'Pengaturan Cafe Mayra disimpan.'}) async {
    final validationError = _validateBeforeSave();
    if (validationError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.danger,
          content: Text(validationError),
        ),
      );
      return;
    }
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
        SnackBar(
          backgroundColor: PosColors.sage,
          content: Text(message),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.danger,
          content: Text('Gagal menyimpan pengaturan: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _handleTestPrint() async {
    setState(() => _testingPrint = true);
    try {
      await ThermalPrinterService.printTestReceipt(_draftSettings);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.danger,
          content: Text('Gagal membuka preview tes print: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _testingPrint = false);
    }
  }

  Future<void> _openPrinterDialog() async {
    final selected = await showDialog<String>(
      context: context,
      builder: (_) => _PrinterNameDialog(
        initialName: _selectedPrinterName,
        printMode: _printMode,
      ),
    );
    if (selected != null && mounted) {
      setState(() => _selectedPrinterName = selected);
    }
  }

  Future<void> _pickQrisImage() async {
    final encoded = await pickImageAsBase64(maxDimension: 680);
    if (!mounted) return;
    if (encoded == null || encoded.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Tidak ada gambar yang dipilih (atau upload tidak didukung di platform ini).'),
        ),
      );
      return;
    }
    setState(() => _qrisImageBase64 = encoded);
    await _save(message: 'Foto QRIS toko diperbarui.');
  }

  Future<void> _connectHardwarePrinter({required bool bluetooth}) async {
    if (_connectingPrinter) return;
    setState(() => _connectingPrinter = true);
    try {
      final svc = ThermalConnectionService.instance;
      final deviceName = bluetooth
          ? await svc.connectBluetooth()
          : await svc.connectCable(baudRate: _serialBaudRate);
      if (!mounted) return;
      setState(() {
        _printMode = bluetooth ? 'bluetooth' : 'cable';
        _selectedPrinterName = deviceName;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.sage,
          content: Text('Printer terhubung: $deviceName'),
        ),
      );
    } on StateError catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.amber,
          content: Text(err.message),
        ),
      );
    } finally {
      if (mounted) setState(() => _connectingPrinter = false);
    }
  }

  Future<void> _disconnectHardwarePrinter() async {
    await ThermalConnectionService.instance.disconnect();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Koneksi printer fisik diputuskan.')),
    );
  }

  Future<void> _downloadBackup() async {
    final filename = SettingsBackupService.downloadBackupJson(
      settings: _draftSettings,
      orders: widget.orders,
      menus: widget.menus,
      inventory: widget.inventory,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: PosColors.sage,
        content: Text('Backup data diunduh ($filename).'),
      ),
    );
  }

  void _addBankAccount() {
    if (_bankCtrls.length >= 3) return;
    setState(() {
      final ctrl = _BankAccountControllers(
        const TransferBankAccount(
          bankName: '',
          accountNumber: '',
          accountHolder: '',
        ),
      );
      ctrl.bank.addListener(_onChanged);
      ctrl.number.addListener(_onChanged);
      ctrl.holder.addListener(_onChanged);
      _bankCtrls.add(ctrl);
    });
  }

  void _removeBankAccount(int index) {
    if (_bankCtrls.length <= 1) {
      _bankCtrls[index].bank.clear();
      _bankCtrls[index].number.clear();
      _bankCtrls[index].holder.clear();
      setState(() {});
      return;
    }
    setState(() {
      final removed = _bankCtrls.removeAt(index);
      removed.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final dirty = _hasChanges;

    return Stack(
      children: [
        Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, 20, 20, dirty ? 96 : 28),
              children: [
                const Text(
                  'PENGATURAN',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                    color: PosColors.espresso,
                  ),
                ),
                const SizedBox(height: 14),
                _buildReportsCard(),
                const SizedBox(height: 14),
                _buildStoreProfileCard(),
                const SizedBox(height: 14),
                _buildCustomReceiptCard(),
                const SizedBox(height: 14),
                _buildPrinterCard(),
                const SizedBox(height: 14),
                _buildFeaturesVisibilityCard(),
                const SizedBox(height: 14),
                _buildDemoDataCard(),
                const SizedBox(height: 14),
                _buildPaymentMethodsCard(),
              ],
            ),
          ),
        ),
        UnsavedSettingsBar(
          visible: dirty,
          saving: _saving,
          onSave: () => _save(),
          onReset: () => setState(() => _syncFromWidget(_baseline)),
        ),
      ],
    );
  }

  Widget _sectionCard({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(20),
  }) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(padding: padding, child: child),
    );
  }

  Widget _fieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
          color: PosColors.mutedText,
        ),
      ),
    );
  }

  Widget _buildReportsCard() {
    return CustomPaint(
      painter: _DashedRoundedBorderPainter(
        color: PosColors.sage.withValues(alpha: 0.45),
        radius: 14,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                const Text(
                  'Laporan Keuangan & HPP',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: PosColors.espresso,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: PosColors.sage.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'TERINTEGRASI',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: PosColors.sage,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Pemasukan, HPP bahan baku, laba-rugi harian/bulanan, dan performa produk. Setiap transaksi kasir otomatis masuk ke laporan.',
              style: TextStyle(fontSize: 12.5, color: PosColors.mutedText),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: widget.onOpenReports,
              style: FilledButton.styleFrom(
                backgroundColor: PosColors.sage,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.bar_chart_rounded, size: 18),
              label: const Text('Buka Laporan Keuangan'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStoreProfileCard() {
    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Profil toko',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: PosColors.espresso,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Dipakai di header, nota cetak/PDF, dan pesan WhatsApp.',
            style: TextStyle(fontSize: 12.5, color: PosColors.mutedText),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, c) {
              final twoCol = c.maxWidth >= 560;
              final nameField = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('NAMA TOKO'),
                  TextField(
                    controller: _nameCtrl,
                    inputFormatters: InputValidators.maxLength(80),
                    decoration: const InputDecoration(
                      labelText: 'Nama Kafe',
                      floatingLabelBehavior: FloatingLabelBehavior.never,
                    ),
                  ),
                ],
              );
              final phoneField = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('WHATSAPP / TELEPON'),
                  TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    inputFormatters: InputValidators.phone(),
                    decoration: const InputDecoration(
                      labelText: 'Nomor Telepon',
                      floatingLabelBehavior: FloatingLabelBehavior.never,
                      hintText: '0812-0000-0000',
                    ),
                  ),
                ],
              );
              if (twoCol) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: nameField),
                    const SizedBox(width: 12),
                    Expanded(child: phoneField),
                  ],
                );
              }
              return Column(
                children: [
                  nameField,
                  const SizedBox(height: 12),
                  phoneField,
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          _fieldLabel('SLOGAN'),
          TextField(
            controller: _sloganCtrl,
            inputFormatters: InputValidators.maxLength(120),
            decoration: const InputDecoration(
              hintText: 'Ngopi santai, cerita panjang',
            ),
          ),
          const SizedBox(height: 12),
          _fieldLabel('ALAMAT'),
          TextField(
            controller: _addressCtrl,
            inputFormatters: InputValidators.maxLength(160),
            decoration: const InputDecoration(
              labelText: 'Alamat Kafe',
              floatingLabelBehavior: FloatingLabelBehavior.never,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel('PAJAK (%)'),
                    TextField(
                      controller: _taxCtrl,
                      inputFormatters:
                          InputValidators.unsignedDecimal(maxLength: 6),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Pajak (%)',
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel('BIAYA LAYANAN (%)'),
                    TextField(
                      controller: _serviceCtrl,
                      inputFormatters:
                          InputValidators.unsignedDecimal(maxLength: 6),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Biaya Layanan (%)',
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCustomReceiptCard() {
    final draft = _draftSettings;
    final toggleChips = <({String label, bool value, ValueChanged<bool> onChanged})>[
      (
        label: 'Logo Kafe',
        value: _printLogo,
        onChanged: (v) => setState(() => _printLogo = v),
      ),
      (
        label: 'Slogan',
        value: _receiptShowSlogan,
        onChanged: (v) => setState(() => _receiptShowSlogan = v),
      ),
      (
        label: 'Info Cabang',
        value: _receiptShowBranch,
        onChanged: (v) => setState(() => _receiptShowBranch = v),
      ),
      (
        label: 'No. Telepon',
        value: _receiptShowPhone,
        onChanged: (v) => setState(() => _receiptShowPhone = v),
      ),
      (
        label: 'Detail Varian & Add-On',
        value: _receiptShowCustomizations,
        onChanged: (v) => setState(() => _receiptShowCustomizations = v),
      ),
      (
        label: 'Info Wi-Fi',
        value: _receiptShowWifi,
        onChanged: (v) => setState(() => _receiptShowWifi = v),
      ),
    ];

    final logoBytes = _decodedLogoBytes();
    final editorPane = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel('ELEMEN YANG DITAMPILKAN'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: toggleChips
              .map(
                (t) => ChoiceChip(
                  label: Text(
                    t.label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: t.value ? FontWeight.w700 : FontWeight.w600,
                      color: t.value ? Colors.white : PosColors.espresso,
                    ),
                  ),
                  selected: t.value,
                  showCheckmark: false,
                  selectedColor: PosColors.espresso,
                  backgroundColor: PosColors.surface,
                  side: BorderSide(
                    color: t.value ? PosColors.espresso : PosColors.border,
                  ),
                  shape: const StadiumBorder(),
                  onSelected: t.onChanged,
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 14),
        _fieldLabel('LOGO KAFE DI STRUK'),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: PosColors.softCream,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: PosColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: PosColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: logoBytes != null
                    ? Image.memory(
                        logoBytes,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.broken_image_outlined,
                          color: PosColors.mutedText,
                        ),
                      )
                    : const Center(
                        child: Icon(
                          Icons.storefront_rounded,
                          size: 22,
                          color: PosColors.caramel,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      logoBytes != null
                          ? 'Gambar logo kustom aktif'
                          : 'Belum upload logo (memakai monogram inisial)',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: PosColors.espresso,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Tampil di pratinjau, PDF nota/struk, dan Struk Digital.',
                      style: TextStyle(
                        fontSize: 11,
                        color: PosColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: _pickReceiptLogo,
                    icon: const Icon(Icons.upload_rounded, size: 16),
                    label: Text(logoBytes != null ? 'Ganti Logo' : 'Upload Logo'),
                  ),
                  if (_receiptLogoBase64.isNotEmpty)
                    IconButton(
                      tooltip: 'Hapus gambar logo',
                      onPressed: () => setState(() => _receiptLogoBase64 = ''),
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: PosColors.danger,
                        size: 20,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _fieldLabel('HEADER STRUK'),
        TextField(
          controller: _headerCtrl,
          inputFormatters: InputValidators.maxLength(200),
          decoration: const InputDecoration(
            labelText: 'Header Struk',
            floatingLabelBehavior: FloatingLabelBehavior.never,
            hintText: 'Contoh: Selamat Datang di Cafe Mayra',
          ),
        ),
        const SizedBox(height: 12),
        _fieldLabel('FOOTER STRUK'),
        TextField(
          controller: _footerCtrl,
          inputFormatters: InputValidators.maxLength(200),
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Footer Struk',
            floatingLabelBehavior: FloatingLabelBehavior.never,
            hintText: 'Terima kasih telah berkunjung!',
          ),
        ),
        const SizedBox(height: 12),
        _fieldLabel('TEKS PROMO / CATATAN STRUK (OPSIONAL)'),
        TextField(
          controller: _receiptPromoCtrl,
          inputFormatters: InputValidators.maxLength(200),
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Promo / Catatan Struk',
            floatingLabelBehavior: FloatingLabelBehavior.never,
            hintText: 'Contoh: Tunjukkan struk untuk diskon 10% besok!',
          ),
        ),
        if (_receiptShowWifi) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel('NAMA WI-FI (SSID)'),
                    TextField(
                      controller: _wifiNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama Wi-Fi (SSID)',
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                        hintText: 'CafeMayra_Guest',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel('PASSWORD WI-FI'),
                    TextField(
                      controller: _wifiPasswordCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Password Wi-Fi',
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                        hintText: 'Opsional / Gratis',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );

    final previewPane = _buildReceiptPreview(draft);

    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Custom Struk',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: PosColors.espresso,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Atur tampilan logo, detail cabang, header/footer, info Wi-Fi, dan promo pada nota cetak maupun struk digital.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: PosColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: _testingPrint ? null : _handleTestPrint,
                icon: const Icon(Icons.receipt_long_rounded, size: 17),
                label: Text(_testingPrint ? 'Membuat...' : 'Tes Struk'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, c) {
              if (c.maxWidth >= 780) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: editorPane),
                    const SizedBox(width: 18),
                    Expanded(flex: 5, child: previewPane),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  editorPane,
                  const SizedBox(height: 16),
                  previewPane,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildReceiptPreview(CafeSettings draft) {
    final cafeName = draft.namaKafe.trim().isEmpty
        ? 'CAFE MAYRA'
        : draft.namaKafe.trim().toUpperCase();
    final initials = cafeName
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0])
        .join();
    final logoBytes = _decodedLogoBytes();
    final branch = draft.resolveBranchById(draft.primaryBranchId);
    final branchAddress =
        branch.alamat.trim().isNotEmpty ? branch.alamat.trim() : draft.alamat.trim();
    final phone = branch.telepon.trim().isNotEmpty
        ? branch.telepon.trim()
        : draft.telepon.trim();
    const subtotal = 77000.0;
    const discount = 7000.0;
    const discounted = subtotal - discount;
    final taxAmount = discounted * (draft.pajakPersen / 100);
    final serviceAmount = discounted * (draft.servicePersen / 100);
    final total = discounted + taxAmount + serviceAmount;
    const cashPaid = 100000.0;
    final change = (cashPaid - total).clamp(0.0, double.infinity);

    const monoStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 10.8,
      color: PosColors.espresso,
      height: 1.38,
    );

    Widget lineRow(String label, String value, {bool bold = false}) {
      final st = bold ? monoStyle.copyWith(fontWeight: FontWeight.w700) : monoStyle;
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: st)),
          Text(value, style: st),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PosColors.softCream,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'PRATINJAU STRUK (100%)',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: PosColors.mutedText,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: PosColors.border),
                ),
                child: Text(
                  '${draft.paperSizeMm} mm',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: PosColors.espresso,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFDF8),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: PosColors.border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (draft.printLogo)
                  Center(
                    child: logoBytes != null
                        ? Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            constraints: const BoxConstraints(
                              maxHeight: 54,
                              maxWidth: 120,
                            ),
                            child: Image.memory(
                              logoBytes,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const SizedBox.shrink(),
                            ),
                          )
                        : Container(
                            margin: const EdgeInsets.only(bottom: 5),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: PosColors.espresso,
                                width: 1.2,
                              ),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              initials.isEmpty ? 'CM' : initials,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: PosColors.espresso,
                              ),
                            ),
                          ),
                  ),
                Text(
                  cafeName,
                  textAlign: TextAlign.center,
                  style: monoStyle.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (draft.receiptShowSlogan && draft.slogan.trim().isNotEmpty)
                  Text(
                    draft.slogan.trim(),
                    textAlign: TextAlign.center,
                    style: monoStyle.copyWith(
                      fontSize: 10,
                      color: PosColors.mutedText,
                    ),
                  ),
                if (draft.receiptShowBranch && branch.nama.trim().isNotEmpty)
                  Text(
                    'Cabang: ${branch.nama.trim()}',
                    textAlign: TextAlign.center,
                    style: monoStyle,
                  ),
                if (draft.receiptShowBranch && branchAddress.isNotEmpty)
                  Text(
                    branchAddress,
                    textAlign: TextAlign.center,
                    style: monoStyle,
                  ),
                if (draft.receiptShowPhone && phone.isNotEmpty)
                  Text(
                    'Telp: $phone',
                    textAlign: TextAlign.center,
                    style: monoStyle,
                  ),
                if (draft.headerStruk.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      draft.headerStruk.trim(),
                      textAlign: TextAlign.center,
                      style: monoStyle,
                    ),
                  ),
                const Divider(height: 14, thickness: 0.7),
                Text('Order   : TRX-20261206-001', style: monoStyle),
                Text('Waktu   : 06 Des 2026 19:06', style: monoStyle),
                Text('Customer: Budi Santoso', style: monoStyle),
                Text('Layanan : Dine In', style: monoStyle),
                const Divider(height: 14, thickness: 0.7),
                lineRow('1x Kopi Susu Senja', 'Rp 27.000', bold: true),
                if (draft.receiptShowCustomizations)
                  Text(
                    '  Large | Less Sugar | Normal Ice | +Extra Shot',
                    style: monoStyle.copyWith(
                      fontSize: 9.8,
                      color: PosColors.mutedText,
                    ),
                  ),
                const SizedBox(height: 4),
                lineRow('1x Matcha Cream Latte', 'Rp 25.000', bold: true),
                if (draft.receiptShowCustomizations)
                  Text(
                    '  Regular | Normal Sugar | Less Ice',
                    style: monoStyle.copyWith(
                      fontSize: 9.8,
                      color: PosColors.mutedText,
                    ),
                  ),
                const SizedBox(height: 4),
                lineRow('1x Croissant Butter', 'Rp 25.000', bold: true),
                if (draft.receiptShowCustomizations)
                  Text(
                    '  Hangat | Dine-In Plate',
                    style: monoStyle.copyWith(
                      fontSize: 9.8,
                      color: PosColors.mutedText,
                    ),
                  ),
                const Divider(height: 14, thickness: 0.7),
                lineRow('Subtotal', CurrencyFormatter.formatIdr(subtotal)),
                lineRow('Promo (HEMAT)', '-${CurrencyFormatter.formatIdr(discount)}'),
                if (taxAmount > 0)
                  lineRow(
                    'Pajak (${draft.pajakPersen.toStringAsFixed(draft.pajakPersen == draft.pajakPersen.roundToDouble() ? 0 : 1)}%)',
                    CurrencyFormatter.formatIdr(taxAmount),
                  ),
                if (serviceAmount > 0)
                  lineRow(
                    'Layanan (${draft.servicePersen.toStringAsFixed(draft.servicePersen == draft.servicePersen.roundToDouble() ? 0 : 1)}%)',
                    CurrencyFormatter.formatIdr(serviceAmount),
                  ),
                const SizedBox(height: 3),
                lineRow('TOTAL', CurrencyFormatter.formatIdr(total), bold: true),
                lineRow('Bayar (Tunai)', CurrencyFormatter.formatIdr(cashPaid)),
                lineRow('Kembali', CurrencyFormatter.formatIdr(change)),
                if (draft.debitEnabled && draft.transferAccounts.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Transfer: ${draft.transferAccounts.first.bankName} ${draft.transferAccounts.first.accountNumber}',
                    style: monoStyle.copyWith(
                      fontSize: 9.8,
                      color: PosColors.mutedText,
                    ),
                  ),
                ],
                if (draft.receiptShowWifi &&
                    draft.receiptWifiName.trim().isNotEmpty) ...[
                  const Divider(height: 14, thickness: 0.7),
                  Text(
                    draft.receiptWifiPassword.trim().isNotEmpty
                        ? 'Wi-Fi: ${draft.receiptWifiName.trim()} | Pass: ${draft.receiptWifiPassword.trim()}'
                        : 'Wi-Fi: ${draft.receiptWifiName.trim()}',
                    textAlign: TextAlign.center,
                    style: monoStyle.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
                if (draft.receiptPromoText.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    draft.receiptPromoText.trim(),
                    textAlign: TextAlign.center,
                    style: monoStyle.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
                if (draft.footerStruk.trim().isNotEmpty) ...[
                  const Divider(height: 14, thickness: 0.7),
                  Text(
                    draft.footerStruk.trim(),
                    textAlign: TextAlign.center,
                    style: monoStyle,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrinterCard() {
    final isBluetooth = _printMode == 'bluetooth';
    final isCable = _printMode == 'cable';
    final isWindow = !isBluetooth && !isCable;

    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Printer nota',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: PosColors.espresso,
            ),
          ),
          const SizedBox(height: 12),
          _fieldLabel('CARA CETAK'),
          Row(
            children: [
              Expanded(
                child: _printModeOption(
                  label: 'Bluetooth',
                  selected: isBluetooth,
                  onTap: () => setState(() => _printMode = 'bluetooth'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _printModeOption(
                  label: 'Kabel USB',
                  selected: isCable,
                  onTap: () => setState(() => _printMode = 'cable'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _printModeOption(
                  label: 'Jendela print',
                  selected: isWindow,
                  onTap: () => setState(() => _printMode = 'window'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isBluetooth
                ? 'Menyambung ke printer thermal Bluetooth via Web Bluetooth GATT (ESC/POS).'
                : isCable
                    ? 'Menyambung ke printer kabel USB/Serial via Web Serial (ESC/POS). Otomatis fallback ke dialog print bila belum tersambung.'
                    : 'Menggunakan dialog print sistem / browser saat mencetak nota dan tiket dapur PDF.',
            style: const TextStyle(fontSize: 12, color: PosColors.mutedText),
          ),
          if (isCable) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Text(
                  'Baud Rate Kabel',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: PosColors.espresso,
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 168,
                  child: DropdownButtonFormField<int>(
                    initialValue: _serialBaudRate,
                    isExpanded: true,
                    isDense: true,
                    decoration: const InputDecoration(
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    items: const [
                      DropdownMenuItem(value: 9600, child: Text('9600 bps')),
                      DropdownMenuItem(value: 19200, child: Text('19200 bps')),
                      DropdownMenuItem(value: 38400, child: Text('38400 bps')),
                      DropdownMenuItem(value: 57600, child: Text('57600 bps')),
                      DropdownMenuItem(
                        value: 115200,
                        child: Text('115200 bps'),
                      ),
                    ],
                    onChanged: (v) =>
                        setState(() => _serialBaudRate = v ?? 9600),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          ValueListenableBuilder<ThermalConnectionState>(
            valueListenable: ThermalConnectionService.instance.state,
            builder: (context, connState, _) {
              final connected = connState.isConnected;
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: connected
                      ? PosColors.sage.withValues(alpha: 0.08)
                      : PosColors.softCream,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: connected
                        ? PosColors.sage.withValues(alpha: 0.4)
                        : PosColors.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          connected
                              ? (connState.type == ThermalConnectionType.bluetooth
                                  ? Icons.bluetooth_connected_rounded
                                  : Icons.usb_rounded)
                              : Icons.print_disabled_outlined,
                          size: 18,
                          color: connected ? PosColors.sage : PosColors.mutedText,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            connected
                                ? 'Terhubung (${connState.type.label}): ${connState.deviceName}'
                                : (_selectedPrinterName.isNotEmpty
                                    ? 'Printer tersimpan: $_selectedPrinterName (belum terhubung sesi ini)'
                                    : 'Belum terhubung ke printer Bluetooth / Kabel'),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color:
                                  connected ? PosColors.sage : PosColors.espresso,
                            ),
                          ),
                        ),
                        if (connected)
                          TextButton(
                            onPressed: _disconnectHardwarePrinter,
                            child: const Text('Putuskan'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: _connectingPrinter
                              ? null
                              : () => _connectHardwarePrinter(bluetooth: true),
                          icon: const Icon(Icons.bluetooth_searching_rounded,
                              size: 16),
                          label: const Text('Sambungkan Bluetooth'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _connectingPrinter
                              ? null
                              : () => _connectHardwarePrinter(bluetooth: false),
                          icon: const Icon(Icons.cable_rounded, size: 16),
                          label: const Text('Sambungkan Kabel'),
                        ),
                        OutlinedButton(
                          onPressed: _openPrinterDialog,
                          child: const Text('Pilih printer'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Kertas',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: PosColors.espresso,
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 148,
                    child: DropdownButtonFormField<int>(
                      initialValue: _paperMm,
                      isExpanded: true,
                      isDense: true,
                      decoration: const InputDecoration(
                        contentPadding: EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                      ),
                      items: const [
                        DropdownMenuItem(value: 58, child: Text('58 mm')),
                        DropdownMenuItem(value: 80, child: Text('80 mm')),
                      ],
                      onChanged: (v) => setState(() => _paperMm = v ?? 58),
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: () => setState(() => _printLogo = !_printLogo),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: _printLogo,
                        activeColor: PosColors.caramel,
                        onChanged: (v) =>
                            setState(() => _printLogo = v ?? true),
                      ),
                      const Text(
                        'Logo',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              InkWell(
                onTap: () =>
                    setState(() => _autoPrintReceipt = !_autoPrintReceipt),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: _autoPrintReceipt,
                        activeColor: PosColors.caramel,
                        onChanged: (v) =>
                            setState(() => _autoPrintReceipt = v ?? true),
                      ),
                      const Flexible(
                        child: Text(
                          'Cetak otomatis setelah transaksi',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _testingPrint ? null : _handleTestPrint,
              style: FilledButton.styleFrom(
                backgroundColor: PosColors.caramel,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.print_outlined, size: 18),
              label: Text(_testingPrint ? 'Membuat...' : 'Tes print'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeaturesVisibilityCard() {
    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tampilan Fitur POS',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: PosColors.espresso,
            ),
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Tampilkan Fitur Layar ke-2 Customer',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            subtitle: const Text(
              'Sembunyikan menu & tombol Layar ke-2 jika kasir hanya menggunakan 1 layar tablet/HP.',
              style: TextStyle(fontSize: 12.5, color: PosColors.mutedText),
            ),
            value: _enableSecondDisplay,
            onChanged: (v) => setState(() => _enableSecondDisplay = v),
          ),
          const Divider(height: 20),
          TextField(
            controller: _mediaBaseUrlCtrl,
            keyboardType: TextInputType.url,
            inputFormatters: InputValidators.maxLength(300),
            decoration: const InputDecoration(
              labelText: 'Folder Gambar Server (URL Base)',
              hintText:
                  'https://rajaantawijaya.my.id/project/cafe_mayra/demo/images/',
              helperText:
                  'Folder publik tempat file gambar disimpan di server Anda.',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _mediaUploadUrlCtrl,
            keyboardType: TextInputType.url,
            inputFormatters: InputValidators.maxLength(300),
            decoration: const InputDecoration(
              labelText: 'Endpoint Upload Foto Server (Python API)',
              hintText:
                  'https://rajaantawijaya.my.id/project/cafe_mayra/demo/api/upload',
              helperText:
                  'Endpoint penerima upload dari POS ke folder images di VPS Anda.',
            ),
          ),
        ],
      ),
    );
  }

  Widget _printModeOption({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        decoration: BoxDecoration(
          color: selected
              ? PosColors.sage.withValues(alpha: 0.08)
              : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? PosColors.sage : PosColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: PosColors.espresso,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDemoDataCard() {
    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Data demo',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: PosColors.espresso,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Kembalikan data contoh (transaksi, antrean & stok) ke kondisi awal atau unduh cadangan data.',
            style: TextStyle(fontSize: 12.5, color: PosColors.mutedText),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: widget.onOpenDebugReset,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Kembalikan data demo'),
              ),
              FilledButton.icon(
                onPressed: _downloadBackup,
                style: FilledButton.styleFrom(
                  backgroundColor: PosColors.sage,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.description_outlined, size: 18),
                label: const Text('Download backup (.json)'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentMethodsCard() {
    final qrisBytes = _decodedQrisBytes();
    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Metode pembayaran',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: PosColors.espresso,
            ),
          ),
          const SizedBox(height: 14),
          _fieldLabel('METODE BAYAR AKTIF'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _methodPill(
                label: 'Tunai',
                selected: _tunai,
                onTap: () => setState(() => _tunai = !_tunai),
              ),
              _methodPill(
                label: 'QRIS',
                selected: _qris,
                onTap: () => setState(() => _qris = !_qris),
              ),
              _methodPill(
                label: 'Transfer',
                selected: _debit,
                onTap: () => setState(() => _debit = !_debit),
              ),
              _methodPill(
                label: 'Kredit',
                selected: _kredit,
                onTap: () => setState(() => _kredit = !_kredit),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _fieldLabel('REKENING UNTUK PEMBAYARAN TRANSFER'),
          const Text(
            'Tercetak di nota dan tampil di layar kasir bila cara bayar Transfer. Maksimal 3 rekening.',
            style: TextStyle(fontSize: 12, color: PosColors.mutedText),
          ),
          const SizedBox(height: 10),
          for (int i = 0; i < _bankCtrls.length; i++) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: LayoutBuilder(
                builder: (context, bankC) {
                  final deleteBtn = IconButton(
                    tooltip: 'Hapus rekening',
                    onPressed: () => _removeBankAccount(i),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: PosColors.danger,
                    ),
                  );
                  if (bankC.maxWidth >= 560) {
                    return Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _bankCtrls[i].bank,
                            decoration:
                                const InputDecoration(hintText: 'Bank (BCA)'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _bankCtrls[i].number,
                            keyboardType: TextInputType.number,
                            inputFormatters: InputValidators.bankAccount(),
                            decoration:
                                const InputDecoration(hintText: 'No. Rekening'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _bankCtrls[i].holder,
                            decoration:
                                const InputDecoration(hintText: 'Atas Nama'),
                          ),
                        ),
                        const SizedBox(width: 4),
                        deleteBtn,
                      ],
                    );
                  }
                  return Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _bankCtrls[i].bank,
                              decoration:
                                  const InputDecoration(hintText: 'Bank (BCA)'),
                            ),
                          ),
                          const SizedBox(width: 6),
                          deleteBtn,
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _bankCtrls[i].number,
                              keyboardType: TextInputType.number,
                              inputFormatters: InputValidators.bankAccount(),
                              decoration: const InputDecoration(
                                  hintText: 'No. Rekening'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _bankCtrls[i].holder,
                              decoration:
                                  const InputDecoration(hintText: 'Atas Nama'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 4),
          if (_bankCtrls.length < 3)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: _addBankAccount,
                child: const Text('+ Tambah rekening'),
              ),
            ),
          const SizedBox(height: 18),
          _fieldLabel('FOTO QRIS TOKO'),
          const Text(
            'Tampil di layar Pembayaran saat cara bayar QRIS, untuk dipindai pelanggan.',
            style: TextStyle(fontSize: 12, color: PosColors.mutedText),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, c) {
              final narrow = c.maxWidth < 520;
              final qrisPreview = Container(
                width: 170,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PosColors.border),
                ),
                child: qrisBytes != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(
                          qrisBytes,
                          width: 150,
                          height: 180,
                          fit: BoxFit.contain,
                        ),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            decoration: BoxDecoration(
                              color: PosColors.danger,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'QRIS',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _nameCtrl.text.trim().isEmpty
                                ? 'CAFE MAYRA'
                                : _nameCtrl.text.trim().toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: PosColors.espresso,
                            ),
                          ),
                          const SizedBox(height: 6),
                          QrImageView(
                            data: OrderCalculator.buildQrisPayload(
                              merchantId: _qrisIdCtrl.text.trim(),
                              orderNumber: 'PREVIEW',
                              totalHarga: 0,
                            ),
                            size: 118,
                            backgroundColor: Colors.white,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _qrisIdCtrl.text.trim().isEmpty
                                ? 'ID.CO.CAFEMAYRA.QRIS'
                                : _qrisIdCtrl.text.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 9,
                              color: PosColors.mutedText,
                            ),
                          ),
                        ],
                      ),
              );

              final qrisControls = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _qrisIdCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Merchant ID QRIS',
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: _saving ? null : _pickQrisImage,
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.caramel,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(42),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text('Ganti foto QRIS'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _qrisImageBase64.isEmpty
                        ? null
                        : () => setState(() => _qrisImageBase64 = ''),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(40),
                    ),
                    child: const Text('Hapus foto'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Foto/screenshot QRIS dari bank atau aplikasi e-wallet. Pastikan kode QR terlihat jelas dan tidak terpotong.',
                    style:
                        TextStyle(fontSize: 11.5, color: PosColors.mutedText),
                  ),
                ],
              );

              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: qrisPreview),
                    const SizedBox(height: 12),
                    qrisControls,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  qrisPreview,
                  const SizedBox(width: 16),
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: qrisControls,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _methodPill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? PosColors.softCream : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? PosColors.caramel : PosColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? Icons.check_rounded : Icons.add_rounded,
              size: 14,
              color: selected ? PosColors.caramel : PosColors.mutedText,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? PosColors.espresso : PosColors.mutedText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedRoundedBorderPainter extends CustomPainter {
  _DashedRoundedBorderPainter({
    required this.color,
    required this.radius,
  });

  final Color color;
  final double radius;

  Size? _cachedSize;
  double? _cachedRadius;
  Path? _cachedDashPath;

  Path _dashPathFor(Size size) {
    if (_cachedSize == size &&
        _cachedRadius == radius &&
        _cachedDashPath != null) {
      return _cachedDashPath!;
    }
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final source = Path()..addRRect(rrect);
    final dashed = Path();
    const dashWidth = 6.0;
    const dashSpace = 4.0;
    for (final metric in source.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dashWidth).clamp(0.0, metric.length);
        dashed.addPath(metric.extractPath(distance, next), Offset.zero);
        distance = next + dashSpace;
      }
    }
    _cachedSize = size;
    _cachedRadius = radius;
    _cachedDashPath = dashed;
    return dashed;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawPath(_dashPathFor(size), paint);
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class _PrinterNameDialog extends StatefulWidget {
  const _PrinterNameDialog({
    required this.initialName,
    required this.printMode,
  });

  final String initialName;
  final String printMode;

  @override
  State<_PrinterNameDialog> createState() => _PrinterNameDialogState();
}

class _PrinterNameDialogState extends State<_PrinterNameDialog> {
  static const _presets = [
    'POS-58 Thermal USB',
    'RPP02N Bluetooth Printer',
    'Epson TM-T82X (80mm)',
    'Print Dialog Browser / PDF',
  ];

  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Pilih Printer Nota'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.printMode == 'bluetooth'
                      ? 'Pastikan printer Bluetooth aktif & sudah di-pair di perangkat, lalu pilih atau ketik nama printer:'
                      : 'Masukkan nama printer default atau pilih preset untuk referensi kasir:',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: PosColors.mutedText,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _ctrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Printer',
                    hintText: 'Contoh: RPP02N Bluetooth Printer',
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _presets
                      .map(
                        (p) => ActionChip(
                          label: Text(p, style: const TextStyle(fontSize: 12)),
                          onPressed: () => _ctrl.text = p,
                        ),
                      )
                      .toList(),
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
          onPressed: () => Navigator.pop(context, _ctrl.text.trim()),
          child: const Text('Simpan Printer'),
        ),
      ],
    );
  }
}

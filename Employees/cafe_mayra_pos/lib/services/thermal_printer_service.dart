import 'dart:typed_data';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class ThermalPrinterService {
  static PdfPageFormat _formatForPaper(int mm) {
    return mm == 80 ? PdfPageFormat.roll80 : PdfPageFormat.roll57;
  }

  static Future<void> printTestReceipt(CafeSettings settings) async {
    final sample = OrderModel(
      orderId: 'test_print',
      orderNumber: 'TRX-TEST-001',
      customerId: 'walk_in',
      customerName: 'Pelanggan Uji Coba',
      kasirId: 'kasir',
      shiftId: 'shift_test',
      tipeOrder: OrderType.posWeb,
      tipeLayanan: ServiceType.dineIn,
      items: const [
        OrderItem(
          menuId: 'm1',
          namaMenu: 'Kopi Susu Senja',
          hargaSatuan: 22000,
          qty: 1,
          cupSize: 'Regular',
        ),
      ],
      subtotal: 22000,
      diskon: 0,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 22000,
      metodeBayar: PaymentMethod.tunai,
      uangDiterima: 25000,
      kembalian: 3000,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.selesai,
      createdAt: DateTime.now(),
    );
    await printCustomerReceipt(sample, settings);
  }

  static Future<void> printCustomerReceipt(
    OrderModel order,
    CafeSettings settings,
  ) async {
    final doc = pw.Document();
    _addCustomerReceiptPage(doc, order, settings);
    final bytes = await doc.save();
    await Printing.layoutPdf(
      name: 'Struk_${order.orderNumber}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  static Future<void> shareCustomerReceiptPdf(
    OrderModel order,
    CafeSettings settings,
  ) async {
    final doc = pw.Document();
    _addCustomerReceiptPage(doc, order, settings);
    final bytes = await doc.save();
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'Nota_${order.orderNumber}.pdf',
    );
  }

  static Future<void> printKitchenTicket(
    OrderModel order,
    CafeSettings settings, {
    List<MenuItemModel> menus = const [],
    List<InventoryItem> inventory = const [],
  }) async {
    final bytes = await buildKitchenTicketBytes(
      order,
      settings,
      menus: menus,
      inventory: inventory,
    );
    await Printing.layoutPdf(
      name: 'Dapur_${order.orderNumber}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  /// Prints both customer receipt and barista/kitchen ticket in one print job.
  static Future<void> printReceiptAndKitchenTicket(
    OrderModel order,
    CafeSettings settings, {
    List<MenuItemModel> menus = const [],
    List<InventoryItem> inventory = const [],
  }) async {
    final doc = pw.Document();
    _addCustomerReceiptPage(doc, order, settings);
    _addKitchenTicketPage(
      doc,
      order,
      settings,
      menus: menus,
      inventory: inventory,
    );
    final bytes = await doc.save();
    await Printing.layoutPdf(
      name: 'Struk_Tiket_${order.orderNumber}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  static Future<Uint8List> buildKitchenTicketBytes(
    OrderModel order,
    CafeSettings settings, {
    List<MenuItemModel> menus = const [],
    List<InventoryItem> inventory = const [],
  }) async {
    final doc = pw.Document();
    _addKitchenTicketPage(
      doc,
      order,
      settings,
      menus: menus,
      inventory: inventory,
    );
    return doc.save();
  }

  static List<String> recipeLinesForItem(
    OrderItem item, {
    List<MenuItemModel> menus = const [],
    List<InventoryItem> inventory = const [],
  }) {
    if (menus.isEmpty) return const [];
    final normalizedName = item.namaMenu.trim().toLowerCase();
    MenuItemModel? menu;
    for (final m in menus) {
      if (m.menuId == item.menuId && item.menuId.isNotEmpty) {
        menu = m;
        break;
      }
      if (m.nama.trim().toLowerCase() == normalizedName) {
        menu ??= m;
      }
    }
    if (menu == null || menu.resep.isEmpty) return const [];

    final unitByInvId = {for (final inv in inventory) inv.itemId: inv.satuan};
    return menu.resep.map((ing) {
      final unit = unitByInvId[ing.inventoryItemId] ?? '';
      final unitSuffix = unit.isNotEmpty ? ' $unit' : '';
      final totalAmount = ing.jumlahPakai * item.qty;
      if (item.qty > 1) {
        return '${ing.namaBahan}: ${_formatAmount(totalAmount)}$unitSuffix (${_formatAmount(ing.jumlahPakai)}x${item.qty})';
      }
      return '${ing.namaBahan}: ${_formatAmount(ing.jumlahPakai)}$unitSuffix';
    }).toList();
  }

  static String _formatAmount(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(1);
  }

  static void _addCustomerReceiptPage(
    pw.Document doc,
    OrderModel order,
    CafeSettings settings,
  ) {
    final is58 = settings.paperSizeMm <= 58;
    final fs = is58 ? 8.0 : 9.0;

    doc.addPage(
      pw.Page(
        pageFormat: _formatForPaper(settings.paperSizeMm),
        margin: const pw.EdgeInsets.all(8),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Center(
              child: pw.Column(
                children: [
                  if (settings.printLogo)
                    pw.Container(
                      margin: const pw.EdgeInsets.only(bottom: 3),
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(width: 0.8),
                        borderRadius: const pw.BorderRadius.all(
                            pw.Radius.circular(4)),
                      ),
                      child: pw.Text(
                        settings.namaKafe.trim().isEmpty
                            ? 'CM'
                            : settings.namaKafe
                                .trim()
                                .split(RegExp(r'\s+'))
                                .take(2)
                                .map((w) => w.isEmpty ? '' : w[0].toUpperCase())
                                .join(),
                        style: pw.TextStyle(
                          fontSize: is58 ? 8.5 : 10,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                  pw.Text(
                    settings.namaKafe.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: is58 ? 11 : 13,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  if (settings.slogan.trim().isNotEmpty)
                    pw.Text(
                      settings.slogan,
                      style: pw.TextStyle(fontSize: fs - 0.5),
                      textAlign: pw.TextAlign.center,
                    ),
                  pw.Text(settings.alamat,
                      style: pw.TextStyle(fontSize: fs),
                      textAlign: pw.TextAlign.center),
                  pw.Text('Telp: ${settings.telepon}',
                      style: pw.TextStyle(fontSize: fs)),
                  if (settings.headerStruk.trim().isNotEmpty)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(top: 3),
                      child: pw.Text(
                        settings.headerStruk,
                        style: pw.TextStyle(fontSize: fs),
                        textAlign: pw.TextAlign.center,
                      ),
                    ),
                ],
              ),
            ),
            pw.Divider(thickness: 0.6),
            pw.Text('Order   : ${order.orderNumber}',
                style: pw.TextStyle(fontSize: fs)),
            pw.Text('Waktu   : ${DateFormatter.dateTime(order.createdAt)}',
                style: pw.TextStyle(fontSize: fs)),
            pw.Text('Customer: ${order.customerName}',
                style: pw.TextStyle(fontSize: fs)),
            pw.Text(
              'Layanan : ${order.tipeLayanan.label}',
              style: pw.TextStyle(fontSize: fs),
            ),
            pw.Divider(thickness: 0.6),
            ...order.items.map(
              (item) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 3),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Expanded(
                          child: pw.Text(
                            '${item.qty}x ${item.namaMenu}',
                            style: pw.TextStyle(
                              fontSize: fs,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ),
                        pw.Text(
                          CurrencyFormatter.formatIdr(item.subtotal),
                          style: pw.TextStyle(fontSize: fs),
                        ),
                      ],
                    ),
                    pw.Text(
                      '  ${item.customizationSummary.replaceAll(' • ', ' | ')}',
                      style: pw.TextStyle(fontSize: fs - 1),
                    ),
                  ],
                ),
              ),
            ),
            pw.Divider(thickness: 0.6),
            _line('Subtotal', CurrencyFormatter.formatIdr(order.subtotal), fs),
            if (order.diskon > 0)
              _line(
                order.promoName != null ? 'Promo' : 'Potongan',
                '-${CurrencyFormatter.formatIdr(order.diskon)}',
                fs,
              ),
            if (order.pajak > 0)
              _line('Pajak', CurrencyFormatter.formatIdr(order.pajak), fs),
            if (order.biayaLayanan > 0)
              _line('Layanan', CurrencyFormatter.formatIdr(order.biayaLayanan), fs),
            if (order.pembulatan != 0)
              _line(
                'Pembulatan Tunai',
                '${order.pembulatan > 0 ? '+' : '-'}${CurrencyFormatter.formatIdr(order.pembulatan.abs())}',
                fs,
              ),
            pw.SizedBox(height: 2),
            _line('TOTAL', CurrencyFormatter.formatIdr(order.totalHarga),
                fs + 1,
                bold: true),
            _line('Bayar (${order.metodeBayar.label})',
                CurrencyFormatter.formatIdr(order.uangDiterima), fs),
            if (order.metodeBayar == PaymentMethod.tunai)
              _line('Kembali',
                  CurrencyFormatter.formatIdr(order.kembalian), fs),
            if (order.metodeBayar == PaymentMethod.debit &&
                settings.transferAccounts.isNotEmpty) ...[
              pw.SizedBox(height: 3),
              pw.Text(
                'Rekening Transfer:',
                style: pw.TextStyle(
                  fontSize: fs - 0.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              ...settings.transferAccounts.map(
                (acc) => pw.Text(
                  '${acc.bankName} ${acc.accountNumber} (${acc.accountHolder})',
                  style: pw.TextStyle(fontSize: fs - 0.5),
                ),
              ),
            ],
            if (order.statusBayar == PaymentStatus.voided)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 4),
                child: pw.Center(
                  child: pw.Text(
                    '*** TRANSAKSI VOID ***',
                    style: pw.TextStyle(
                      fontSize: fs + 1,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ),
            pw.Divider(thickness: 0.6),
            pw.Center(
              child: pw.Text(
                settings.footerStruk,
                style: pw.TextStyle(fontSize: fs),
                textAlign: pw.TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static void _addKitchenTicketPage(
    pw.Document doc,
    OrderModel order,
    CafeSettings settings, {
    List<MenuItemModel> menus = const [],
    List<InventoryItem> inventory = const [],
  }) {
    final is58 = settings.paperSizeMm <= 58;
    final fs = is58 ? 9.0 : 10.0;

    doc.addPage(
      pw.Page(
        pageFormat: _formatForPaper(settings.paperSizeMm),
        margin: const pw.EdgeInsets.all(8),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Center(
              child: pw.Text(
                'TIKET BARISTA / DAPUR',
                style: pw.TextStyle(
                  fontSize: fs + 2,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            pw.Divider(thickness: 0.8),
            pw.Text('Order : ${order.orderNumber}',
                style: pw.TextStyle(fontSize: fs, fontWeight: pw.FontWeight.bold)),
            pw.Text(
              'Tipe  : ${order.tipeLayanan.label}',
              style: pw.TextStyle(fontSize: fs, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text('Nama  : ${order.customerName}',
                style: pw.TextStyle(fontSize: fs)),
            pw.Text('Waktu : ${DateFormatter.timeOnly(order.createdAt)}',
                style: pw.TextStyle(fontSize: fs)),
            pw.Divider(thickness: 0.8),
            ...order.items.map((item) {
              final recipeLines = recipeLinesForItem(
                item,
                menus: menus,
                inventory: inventory,
              );
              return pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 6),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      '[ ${item.qty}x ] ${item.namaMenu}',
                      style: pw.TextStyle(
                        fontSize: fs + 1,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      '  - ${item.customizationSummary.replaceAll(' • ', ' | ')}',
                      style: pw.TextStyle(fontSize: fs - 1),
                    ),
                    if (recipeLines.isNotEmpty) ...[
                      pw.SizedBox(height: 2),
                      pw.Text(
                        item.qty > 1
                            ? '  Resep (Total ${item.qty} porsi):'
                            : '  Resep:',
                        style: pw.TextStyle(
                          fontSize: fs - 1,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      ...recipeLines.map(
                        (line) => pw.Text(
                          '    * $line',
                          style: pw.TextStyle(fontSize: fs - 1.5),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
            if (order.catatan.trim().isNotEmpty) ...[
              pw.Divider(thickness: 0.6),
              pw.Text(
                'CATATAN: ${order.catatan}',
                style: pw.TextStyle(
                  fontSize: fs,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static pw.Widget _line(String label, String value, double fs,
      {bool bold = false}) {
    final style = pw.TextStyle(
      fontSize: fs,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label, style: style),
        pw.Text(value, style: style),
      ],
    );
  }
}

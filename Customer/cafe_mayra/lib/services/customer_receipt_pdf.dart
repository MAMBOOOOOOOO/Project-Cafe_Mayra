import 'dart:convert';
import 'dart:typed_data';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class CustomerReceiptPdf {
  static Future<void> printOrShareReceipt(
    OrderModel order,
    CafeSettings settings,
  ) async {
    final bytes = await _buildBytes(order, settings);
    await Printing.layoutPdf(
      name: 'Struk_${order.orderNumber}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  static Future<Uint8List> _buildBytes(
    OrderModel order,
    CafeSettings settings,
  ) async {
    final doc = pw.Document();
    Uint8List? logoBytes;
    if (settings.printLogo && settings.receiptLogoBase64.trim().isNotEmpty) {
      try {
        logoBytes = base64Decode(settings.receiptLogoBase64.trim());
      } catch (_) {}
    }
    final branch = settings.resolveBranchById(order.branchId);
    final branchAddress = branch.alamat.trim().isNotEmpty
        ? branch.alamat.trim()
        : settings.alamat.trim();
    final phone = branch.telepon.trim().isNotEmpty
        ? branch.telepon.trim()
        : settings.telepon.trim();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(12),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Center(
                child: pw.Column(
                  children: [
                    if (logoBytes != null)
                      pw.Container(
                        margin: const pw.EdgeInsets.only(bottom: 6),
                        height: 44,
                        child: pw.Image(
                          pw.MemoryImage(logoBytes),
                          fit: pw.BoxFit.contain,
                        ),
                      ),
                    pw.Text(
                      settings.namaKafe,
                      style: pw.TextStyle(
                        fontSize: 15,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    if (settings.receiptShowSlogan &&
                        settings.slogan.trim().isNotEmpty)
                      pw.Text(
                        settings.slogan,
                        style: const pw.TextStyle(fontSize: 8.5),
                        textAlign: pw.TextAlign.center,
                      ),
                    if (settings.receiptShowBranch &&
                        branch.nama.isNotEmpty &&
                        settings.resolveBranches().length > 1)
                      pw.Text('Cabang: ${branch.nama}',
                          style: const pw.TextStyle(fontSize: 9)),
                    if (settings.receiptShowBranch && branchAddress.isNotEmpty)
                      pw.Text(branchAddress,
                          style: const pw.TextStyle(fontSize: 9)),
                    if (settings.receiptShowPhone && phone.isNotEmpty)
                      pw.Text('Telp: $phone',
                          style: const pw.TextStyle(fontSize: 9)),
                    if (settings.headerStruk.trim().isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 4),
                        child: pw.Text(
                          settings.headerStruk,
                          style: const pw.TextStyle(fontSize: 9),
                          textAlign: pw.TextAlign.center,
                        ),
                      ),
                  ],
                ),
              ),
              pw.Divider(),
              pw.Text('No. Order : ${order.orderNumber}',
                  style: const pw.TextStyle(fontSize: 9)),
              pw.Text('Tanggal   : ${DateFormatter.dateTime(order.createdAt)}',
                  style: const pw.TextStyle(fontSize: 9)),
              pw.Text('Pelanggan : ${order.customerName}',
                  style: const pw.TextStyle(fontSize: 9)),
              pw.Text(
                'Layanan   : ${order.tipeLayanan.label}',
                style: const pw.TextStyle(fontSize: 9),
              ),
              pw.Text('Status    : ${order.statusBayar.label}',
                  style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
              pw.Divider(),
              ...order.items.map(
                (item) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 4),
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
                                  fontSize: 9, fontWeight: pw.FontWeight.bold),
                            ),
                          ),
                          pw.Text(
                            CurrencyFormatter.formatIdr(item.subtotal),
                            style: const pw.TextStyle(fontSize: 9),
                          ),
                        ],
                      ),
                      if (settings.receiptShowCustomizations)
                        pw.Text(
                          '   ${item.customizationSummary}',
                          style: const pw.TextStyle(fontSize: 8),
                        ),
                    ],
                  ),
                ),
              ),
              pw.Divider(),
              _row('Subtotal', CurrencyFormatter.formatIdr(order.subtotal)),
              if (order.diskon > 0)
                _row(
                  order.promoName != null ? 'Promo' : 'Potongan',
                  '-${CurrencyFormatter.formatIdr(order.diskon)}',
                ),
              if (order.pajak > 0)
                _row('Pajak', CurrencyFormatter.formatIdr(order.pajak)),
              if (order.biayaLayanan > 0)
                _row('Layanan', CurrencyFormatter.formatIdr(order.biayaLayanan)),
              if (order.pembulatan != 0)
                _row(
                  'Pembulatan Tunai',
                  '${order.pembulatan > 0 ? '+' : '-'}${CurrencyFormatter.formatIdr(order.pembulatan.abs())}',
                ),
              pw.SizedBox(height: 3),
              _row('TOTAL', CurrencyFormatter.formatIdr(order.totalHarga),
                  bold: true),
              if (order.metodeBayar == PaymentMethod.tunai &&
                  order.uangDiterima > 0) ...[
                _row('Metode Bayar', order.metodeBayar.label),
                _row(
                  'Uang Tunai',
                  CurrencyFormatter.formatIdr(order.uangDiterima),
                ),
                _row(
                  'Kembalian',
                  CurrencyFormatter.formatIdr(order.kembalian),
                  bold: true,
                ),
              ],
              if (settings.receiptShowWifi &&
                  settings.receiptWifiName.trim().isNotEmpty) ...[
                pw.Divider(),
                pw.Center(
                  child: pw.Text(
                    settings.receiptWifiPassword.trim().isNotEmpty
                        ? 'Wi-Fi: ${settings.receiptWifiName.trim()} | Pass: ${settings.receiptWifiPassword.trim()}'
                        : 'Wi-Fi: ${settings.receiptWifiName.trim()}',
                    style: pw.TextStyle(
                        fontSize: 9, fontWeight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              ],
              if (settings.receiptPromoText.trim().isNotEmpty) ...[
                pw.SizedBox(height: 3),
                pw.Center(
                  child: pw.Text(
                    settings.receiptPromoText.trim(),
                    style: pw.TextStyle(
                        fontSize: 9, fontWeight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              ],
              if (settings.footerStruk.trim().isNotEmpty) ...[
                pw.Divider(),
                pw.Center(
                  child: pw.Text(
                    settings.footerStruk,
                    style: const pw.TextStyle(fontSize: 9),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
    return doc.save();
  }

  static pw.Widget _row(String label, String value, {bool bold = false}) {
    final style = pw.TextStyle(
      fontSize: bold ? 10 : 9,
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

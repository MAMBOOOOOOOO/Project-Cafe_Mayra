import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:excel/excel.dart';
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'report_downloader_stub.dart'
    if (dart.library.js_interop) 'report_downloader_web.dart';

class ReportExporter {
  static Future<void> exportPdfReport({
    required CafeSettings settings,
    required List<OrderModel> orders,
    required DateTime startDate,
    required DateTime endDate,
    String branchLabel = '',
    Set<String> guestUserIds = const {},
  }) async {
    final doc = pw.Document();
    final paidOrders =
        orders.where((o) => o.statusBayar == PaymentStatus.lunas).toList();
    final totalRevenue =
        paidOrders.fold<double>(0, (s, o) => s + o.totalHarga);
    final totalCash = paidOrders
        .where((o) => o.metodeBayar == PaymentMethod.tunai)
        .fold<double>(0, (s, o) => s + o.totalHarga);
    final totalNonCash = totalRevenue - totalCash;
    final cleanBranch = branchLabel.trim();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => [
          pw.Text(
            'LAPORAN PENJUALAN & KEUANGAN - ${settings.namaKafe.toUpperCase()}',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            [
              'Periode: ${DateFormatter.dateOnly(startDate)} s/d ${DateFormatter.dateOnly(endDate)}',
              if (cleanBranch.isNotEmpty) 'Cakupan: $cleanBranch',
            ].join('  •  '),
            style: const pw.TextStyle(fontSize: 10),
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                    'Transaksi Lunas: ${paidOrders.length}',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                pw.Text(
                    'Tunai: ${CurrencyFormatter.formatIdr(totalCash)}'),
                pw.Text(
                    'Non-Tunai: ${CurrencyFormatter.formatIdr(totalNonCash)}'),
                pw.Text(
                    'Total Omzet: ${CurrencyFormatter.formatIdr(totalRevenue)}',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Rincian Transaksi',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerStyle:
                pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            headers: [
              'No. Order',
              'Cabang',
              'Waktu',
              'Sumber',
              'Pelanggan',
              'Metode',
              'Status',
              'Total',
            ],
            data: orders
                .map((o) => [
                      o.orderNumber,
                      settings.resolveBranchById(o.branchId).nama,
                      DateFormatter.dateTime(o.createdAt),
                      o.tipeOrder.label,
                      o.reportCustomerLabel(guestUserIds: guestUserIds),
                      o.metodeBayar.label,
                      o.statusBayar.label,
                      CurrencyFormatter.formatIdr(o.totalHarga),
                    ])
                .toList(),
          ),
        ],
      ),
    );

    final bytes = await doc.save();
    await Printing.layoutPdf(
      name:
          'Laporan_Cafe_Mayra_${DateFormatter.fileTimestamp(DateTime.now())}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  static Future<bool> exportExcelReport({
    required CafeSettings settings,
    required List<OrderModel> orders,
    required DateTime startDate,
    required DateTime endDate,
    String branchLabel = '',
    Set<String> guestUserIds = const {},
  }) async {
    final excel = Excel.createExcel();
    final txSheet = excel['Transaksi'];
    excel.delete('Sheet1');
    final cleanBranch = branchLabel.trim();

    txSheet.appendRow([
      TextCellValue(
        cleanBranch.isNotEmpty
            ? '${settings.namaKafe} - Laporan Penjualan ($cleanBranch)'
            : '${settings.namaKafe} - Laporan Penjualan',
      ),
      TextCellValue(
          '${DateFormatter.dateOnly(startDate)} s/d ${DateFormatter.dateOnly(endDate)}'),
    ]);
    txSheet.appendRow([
      TextCellValue('No. Order'),
      TextCellValue('Cabang'),
      TextCellValue('Waktu'),
      TextCellValue('Sumber'),
      TextCellValue('Layanan'),
      TextCellValue('Pelanggan'),
      TextCellValue('Metode Bayar'),
      TextCellValue('Status Bayar'),
      TextCellValue('Subtotal'),
      TextCellValue('Diskon'),
      TextCellValue('Pajak'),
      TextCellValue('Total Harga'),
    ]);

    for (final o in orders) {
      txSheet.appendRow([
        TextCellValue(o.orderNumber),
        TextCellValue(settings.resolveBranchById(o.branchId).nama),
        TextCellValue(DateFormatter.dateTime(o.createdAt)),
        TextCellValue(o.tipeOrder.label),
        TextCellValue(o.tipeLayanan.label),
        TextCellValue(o.reportCustomerLabel(guestUserIds: guestUserIds)),
        TextCellValue(o.metodeBayar.label),
        TextCellValue(o.statusBayar.label),
        DoubleCellValue(o.subtotal),
        DoubleCellValue(o.diskon),
        DoubleCellValue(o.pajak),
        DoubleCellValue(o.totalHarga),
      ]);
    }

    final raw = excel.encode();
    if (raw == null) return false;
    final bytes = Uint8List.fromList(raw);
    final filename =
        'Laporan_Cafe_Mayra_${DateFormatter.fileTimestamp(DateTime.now())}.xlsx';

    if (kIsWeb) {
      downloadBytesAsFile(
        bytes,
        filename,
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      return true;
    } else {
      await Printing.sharePdf(bytes: bytes, filename: filename);
      return true;
    }
  }
}

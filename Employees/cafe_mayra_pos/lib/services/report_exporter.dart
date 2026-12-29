import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:excel/excel.dart';
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'report_downloader_stub.dart'
    if (dart.library.js_interop) 'report_downloader_web.dart';

class CustomerReportEntry {
  const CustomerReportEntry({
    required this.key,
    required this.name,
    required this.segment,
    required this.whatsapp,
    required this.email,
    required this.orderCount,
    required this.itemCount,
    required this.totalSpend,
    required this.topItemName,
    required this.lastOrderDateText,
  });

  final String key;
  final String name;
  final String segment;
  final String whatsapp;
  final String email;
  final int orderCount;
  final int itemCount;
  final double totalSpend;
  final String topItemName;
  final String lastOrderDateText;

  bool get isGuestBucket => key == 'guest';
}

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

  /// Builds PDF bytes for Customer Accounts report featuring:
  /// 1. Summary KPIs (total customers, repeat order, avg spend, total spend)
  /// 2. Top 10 Ranked Registered Customer Accounts by Total Spending
  /// 3. Full Customer Accounts Ledger
  static Future<Uint8List> buildCustomerReportPdfBytes({
    required CafeSettings settings,
    required List<CustomerReportEntry> allRows,
    required List<CustomerReportEntry> topSpenders,
    required int totalCustomers,
    required int repeatCustomers,
    required int repeatPercent,
    required double avgSpend,
    required double totalSpend,
    String filterLabel = 'Semua',
  }) async {
    final doc = pw.Document();
    final printedAt = DateFormatter.dateTime(DateTime.now());
    final guestRow =
        allRows.where((r) => r.isGuestBucket).cast<CustomerReportEntry?>().firstOrNull;

    String contactFor(CustomerReportEntry r) {
      if (r.whatsapp.trim().isNotEmpty) return r.whatsapp.trim();
      if (r.email.trim().isNotEmpty) return r.email.trim();
      return '-';
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => [
          pw.Text(
            'LAPORAN AKUN PELANGGAN - ${settings.namaKafe.toUpperCase()}',
            style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Dicetak: $printedAt  |  Filter tampilan: $filterLabel  |  Jumlah baris: ${allRows.length}',
            style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              border: pw.Border.all(color: PdfColors.grey400),
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('TOTAL PELANGGAN',
                        style: const pw.TextStyle(
                            fontSize: 8, color: PdfColors.grey700)),
                    pw.Text('$totalCustomers akun',
                        style: pw.TextStyle(
                            fontSize: 11, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('REPEAT ORDER',
                        style: const pw.TextStyle(
                            fontSize: 8, color: PdfColors.grey700)),
                    pw.Text('$repeatCustomers ($repeatPercent%)',
                        style: pw.TextStyle(
                            fontSize: 11, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('RATA-RATA / PELANGGAN',
                        style: const pw.TextStyle(
                            fontSize: 8, color: PdfColors.grey700)),
                    pw.Text(CurrencyFormatter.formatIdr(avgSpend),
                        style: pw.TextStyle(
                            fontSize: 11, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('TOTAL BELANJA',
                        style: const pw.TextStyle(
                            fontSize: 8, color: PdfColors.grey700)),
                    pw.Text(CurrencyFormatter.formatIdr(totalSpend),
                        style: pw.TextStyle(
                            fontSize: 11, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Top 10 Peringkat Akun Pengeluaran Terbanyak',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            'Peringkat akun pelanggan terdaftar berdasarkan total belanja terbesar (tidak termasuk gabungan Akun Guest).',
            style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 6),
          if (topSpenders.isEmpty)
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey300),
              ),
              child: pw.Text(
                'Belum ada akun pelanggan terdaftar dengan transaksi lunas.',
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
              ),
            )
          else
            pw.TableHelper.fromTextArray(
              headerDecoration: const pw.BoxDecoration(color: PdfColors.brown800),
              headerStyle: pw.TextStyle(
                fontSize: 8.5,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellAlignments: {
                0: pw.Alignment.center,
                3: pw.Alignment.centerRight,
                4: pw.Alignment.centerRight,
                6: pw.Alignment.centerRight,
              },
              headers: [
                'Rank',
                'Nama Akun',
                'Kontak (WA/Email)',
                'Transaksi',
                'Item',
                'Menu Favorit',
                'Total Belanja',
              ],
              data: [
                for (int i = 0; i < topSpenders.length; i++)
                  [
                    '#${i + 1}',
                    topSpenders[i].name,
                    contactFor(topSpenders[i]),
                    '${topSpenders[i].orderCount}x',
                    '${topSpenders[i].itemCount}',
                    topSpenders[i].topItemName,
                    CurrencyFormatter.formatIdr(topSpenders[i].totalSpend),
                  ],
              ],
            ),
          if (guestRow != null) ...[
            pw.SizedBox(height: 6),
            pw.Text(
              'Catatan Akun Guest (Walk-in gabungan): ${guestRow.orderCount}x transaksi, ${guestRow.itemCount} item, total ${CurrencyFormatter.formatIdr(guestRow.totalSpend)}.',
              style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
            ),
          ],
          pw.SizedBox(height: 18),
          pw.Text(
            'Daftar Lengkap Pelanggan (${allRows.length} akun)',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            headerStyle:
                pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellAlignments: {
              0: pw.Alignment.center,
              4: pw.Alignment.centerRight,
              5: pw.Alignment.centerRight,
              7: pw.Alignment.centerRight,
            },
            headers: [
              'No',
              'Nama',
              'Tipe',
              'Kontak',
              'Beli',
              'Item',
              'Terakhir Beli',
              'Total Belanja',
            ],
            data: [
              for (int i = 0; i < allRows.length; i++)
                [
                  '${i + 1}',
                  allRows[i].name,
                  allRows[i].segment,
                  contactFor(allRows[i]),
                  '${allRows[i].orderCount}x',
                  '${allRows[i].itemCount}',
                  allRows[i].lastOrderDateText,
                  CurrencyFormatter.formatIdr(allRows[i].totalSpend),
                ],
            ],
          ),
        ],
      ),
    );

    return doc.save();
  }

  static Future<void> exportCustomerReportPdf({
    required CafeSettings settings,
    required List<CustomerReportEntry> allRows,
    required List<CustomerReportEntry> topSpenders,
    required int totalCustomers,
    required int repeatCustomers,
    required int repeatPercent,
    required double avgSpend,
    required double totalSpend,
    String filterLabel = 'Semua',
  }) async {
    final bytes = await buildCustomerReportPdfBytes(
      settings: settings,
      allRows: allRows,
      topSpenders: topSpenders,
      totalCustomers: totalCustomers,
      repeatCustomers: repeatCustomers,
      repeatPercent: repeatPercent,
      avgSpend: avgSpend,
      totalSpend: totalSpend,
      filterLabel: filterLabel,
    );
    await Printing.layoutPdf(
      name:
          'Pelanggan_Cafe_Mayra_${DateFormatter.fileTimestamp(DateTime.now())}.pdf',
      onLayout: (_) async => bytes,
    );
  }
}

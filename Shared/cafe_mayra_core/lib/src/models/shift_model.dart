import 'package:cloud_firestore/cloud_firestore.dart';
import 'app_user.dart';
import 'enums.dart';

class ShiftModel {
  const ShiftModel({
    required this.shiftId,
    required this.kasirId,
    required this.kasirNama,
    required this.waktuBuka,
    required this.kasAwal,
    required this.totalTunai,
    required this.totalNonTunai,
    required this.statusShift,
    this.waktuTutup,
    this.kasAkhirAktual = 0,
    this.selisihKas = 0,
  });

  final String shiftId;
  final String kasirId;
  final String kasirNama;
  final DateTime waktuBuka;
  final DateTime? waktuTutup;
  final double kasAwal;
  final double totalTunai;
  final double totalNonTunai;
  final double kasAkhirAktual;
  final double selisihKas;
  final ShiftStatus statusShift;

  double get kasSeharusnya => kasAwal + totalTunai;
  double get totalPenjualan => totalTunai + totalNonTunai;

  factory ShiftModel.fromMap(Map<String, dynamic> map, {String? id}) {
    return ShiftModel(
      shiftId: (map['shift_id'] as String?) ?? id ?? '',
      kasirId: (map['kasir_id'] as String?) ?? '',
      kasirNama: (map['kasir_nama'] as String?) ?? 'Kasir',
      waktuBuka: parseFirestoreDate(map['waktu_buka']),
      waktuTutup: map['waktu_tutup'] != null
          ? parseFirestoreDate(map['waktu_tutup'])
          : null,
      kasAwal: ((map['kas_awal'] as num?) ?? 0).toDouble(),
      totalTunai: ((map['total_tunai'] as num?) ?? 0).toDouble(),
      totalNonTunai: ((map['total_non_tunai'] as num?) ?? 0).toDouble(),
      kasAkhirAktual: ((map['kas_akhir_aktual'] as num?) ?? 0).toDouble(),
      selisihKas: ((map['selisih_kas'] as num?) ?? 0).toDouble(),
      statusShift: ShiftStatus.fromValue(map['status_shift'] as String?),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'shift_id': shiftId,
      'kasir_id': kasirId,
      'kasir_nama': kasirNama,
      'waktu_buka': Timestamp.fromDate(waktuBuka),
      'waktu_tutup':
          waktuTutup != null ? Timestamp.fromDate(waktuTutup!) : null,
      'kas_awal': kasAwal,
      'total_tunai': totalTunai,
      'total_non_tunai': totalNonTunai,
      'kas_akhir_aktual': kasAkhirAktual,
      'selisih_kas': selisihKas,
      'status_shift': statusShift.value,
    };
  }
}

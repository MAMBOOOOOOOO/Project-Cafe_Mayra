import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/enums.dart';
import '../models/shift_model.dart';

class ShiftRepository {
  ShiftRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _ref =>
      _firestore.collection('shifts');

  Stream<ShiftModel?> watchOpenShiftForCashier(String kasirId) {
    return _ref
        .where('kasir_id', isEqualTo: kasirId)
        .where('status_shift', isEqualTo: ShiftStatus.open.value)
        .limit(1)
        .snapshots()
        .map((snap) {
      if (snap.docs.isEmpty) return null;
      final doc = snap.docs.first;
      return ShiftModel.fromMap(doc.data(), id: doc.id);
    });
  }

  Stream<List<ShiftModel>> watchAllShifts() {
    return _ref.orderBy('waktu_buka', descending: true).snapshots().map(
          (snap) => snap.docs
              .map((d) => ShiftModel.fromMap(d.data(), id: d.id))
              .toList(),
        );
  }

  Future<ShiftModel> openShift({
    required String kasirId,
    required String kasirNama,
    required double kasAwal,
  }) async {
    final existing = await _ref
        .where('kasir_id', isEqualTo: kasirId)
        .where('status_shift', isEqualTo: ShiftStatus.open.value)
        .limit(1)
        .get();
    if (existing.docs.isNotEmpty) {
      final doc = existing.docs.first;
      return ShiftModel.fromMap(doc.data(), id: doc.id);
    }

    final docRef = _ref.doc();
    final shift = ShiftModel(
      shiftId: docRef.id,
      kasirId: kasirId,
      kasirNama: kasirNama,
      waktuBuka: DateTime.now(),
      kasAwal: kasAwal,
      totalTunai: 0,
      totalNonTunai: 0,
      statusShift: ShiftStatus.open,
    );
    await docRef.set(shift.toMap());
    return shift;
  }

  Future<ShiftModel> closeShift({
    required ShiftModel shift,
    required double kasAkhirAktual,
  }) async {
    final now = DateTime.now();
    final expectedCash = shift.kasAwal + shift.totalTunai;
    final selisih = kasAkhirAktual - expectedCash;

    await _ref.doc(shift.shiftId).update({
      'waktu_tutup': Timestamp.fromDate(now),
      'kas_akhir_aktual': kasAkhirAktual,
      'selisih_kas': selisih,
      'status_shift': ShiftStatus.closed.value,
    });

    return ShiftModel(
      shiftId: shift.shiftId,
      kasirId: shift.kasirId,
      kasirNama: shift.kasirNama,
      waktuBuka: shift.waktuBuka,
      waktuTutup: now,
      kasAwal: shift.kasAwal,
      totalTunai: shift.totalTunai,
      totalNonTunai: shift.totalNonTunai,
      kasAkhirAktual: kasAkhirAktual,
      selisihKas: selisih,
      statusShift: ShiftStatus.closed,
    );
  }
}

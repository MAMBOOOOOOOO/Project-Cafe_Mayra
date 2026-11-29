import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/promo_model.dart';

class PromoRepository {
  PromoRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _ref =>
      _firestore.collection('promos');

  Stream<List<PromoModel>> watchPromos() {
    return _ref.orderBy('nama').snapshots().map(
          (snap) => snap.docs
              .map((d) => PromoModel.fromMap(d.data(), id: d.id))
              .toList(),
        );
  }

  Stream<List<PromoModel>> watchActivePromos() {
    return _ref
        .where('is_active', isEqualTo: true)
        .snapshots()
        .map((snap) {
          final list = snap.docs
              .map((d) => PromoModel.fromMap(d.data(), id: d.id))
              .toList();
          list.sort((a, b) => a.nama.compareTo(b.nama));
          return list;
        });
  }

  Future<void> upsertPromo(PromoModel promo) async {
    final docRef = promo.promoId.isEmpty ? _ref.doc() : _ref.doc(promo.promoId);
    final toSave = promo.copyWith(
      promoId: docRef.id,
      updatedAt: DateTime.now(),
    );
    await docRef.set(toSave.toMap());
  }

  Future<void> toggleActive(String promoId, bool isActive) async {
    await _ref.doc(promoId).update({
      'is_active': isActive,
      'updated_at': Timestamp.fromDate(DateTime.now()),
    });
  }

  Future<void> deletePromo(String promoId) async {
    await _ref.doc(promoId).delete();
  }

  Future<void> seedDefaultPromosIfEmpty() async {
    final existing = await _ref.limit(1).get();
    if (existing.docs.isNotEmpty) return;

    final defaults = [
      const PromoModel(
        promoId: 'promo_mayra_pagi',
        nama: 'Promo Mayra Pagi 15%',
        kode: 'MAYRA15',
        tipe: PromoType.persen,
        nilai: 15,
        minBelanja: 30000,
        maksDiskon: 12000,
        bannerImageUrl:
            'https://images.unsplash.com/photo-1510586909270-7b3ba37fd565?auto=format&fit=crop&w=1200&h=720&q=80',
        isActive: true,
      ),
      const PromoModel(
        promoId: 'promo_hemat_5k',
        nama: 'Potongan Hemat Rp 5.000',
        kode: 'HEMAT5K',
        tipe: PromoType.nominal,
        nilai: 5000,
        minBelanja: 40000,
        maksDiskon: 0,
        bannerImageUrl:
            'https://images.unsplash.com/photo-1763647872237-c76e660cf38b?auto=format&fit=crop&w=1200&h=720&q=80',
        isActive: true,
      ),
    ];

    final batch = _firestore.batch();
    for (final p in defaults) {
      batch.set(_ref.doc(p.promoId), p.toMap());
    }
    await batch.commit();
  }
}

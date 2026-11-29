import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/formatters.dart';
import 'app_user.dart';

enum PromoType {
  persen('persen', 'Persen (%)'),
  nominal('nominal', 'Nominal (Rp)');

  const PromoType(this.value, this.label);
  final String value;
  final String label;

  static PromoType fromValue(String? raw) {
    return PromoType.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => PromoType.persen,
    );
  }
}

class PromoModel {
  const PromoModel({
    required this.promoId,
    required this.nama,
    required this.kode,
    required this.tipe,
    required this.nilai,
    this.minBelanja = 0,
    this.maksDiskon = 0,
    this.bannerImageUrl = '',
    this.isActive = true,
    this.updatedAt,
  });

  final String promoId;
  final String nama;
  final String kode;
  final PromoType tipe;
  final double nilai;
  final double minBelanja;
  final double maksDiskon;
  final String bannerImageUrl;
  final bool isActive;
  final DateTime? updatedAt;

  bool isEligible(double subtotal) => isActive && subtotal >= minBelanja;

  double calculateDiscount(double subtotal) {
    if (!isEligible(subtotal) || subtotal <= 0 || nilai <= 0) return 0;
    if (tipe == PromoType.nominal) {
      return nilai.clamp(0, subtotal).toDouble();
    }
    var raw = (subtotal * (nilai / 100)).roundToDouble();
    if (maksDiskon > 0) {
      raw = raw.clamp(0, maksDiskon).toDouble();
    }
    return raw.clamp(0, subtotal).toDouble();
  }

  String get benefitSummary {
    final valueStr = tipe == PromoType.persen
        ? 'Diskon ${CurrencyFormatter.formatNumber(nilai)}%'
        : 'Potongan ${CurrencyFormatter.formatIdr(nilai)}';
    final parts = <String>[valueStr];
    if (minBelanja > 0) {
      parts.add('Min. ${CurrencyFormatter.formatIdr(minBelanja)}');
    }
    if (tipe == PromoType.persen && maksDiskon > 0) {
      parts.add('Maks. ${CurrencyFormatter.formatIdr(maksDiskon)}');
    }
    return parts.join(' • ');
  }

  factory PromoModel.fromMap(Map<String, dynamic> map, {String? id}) {
    return PromoModel(
      promoId: (map['promo_id'] as String?) ?? id ?? '',
      nama: (map['nama'] as String?) ?? '',
      kode: (map['kode'] as String?) ?? '',
      tipe: PromoType.fromValue(map['tipe'] as String?),
      nilai: ((map['nilai'] as num?) ?? 0).toDouble(),
      minBelanja: ((map['min_belanja'] as num?) ?? 0).toDouble(),
      maksDiskon: ((map['maks_diskon'] as num?) ?? 0).toDouble(),
      bannerImageUrl: (map['banner_image_url'] as String?) ?? '',
      isActive: (map['is_active'] as bool?) ?? true,
      updatedAt: map['updated_at'] != null
          ? parseFirestoreDate(map['updated_at'])
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'promo_id': promoId,
      'nama': nama,
      'kode': kode,
      'tipe': tipe.value,
      'nilai': nilai,
      'min_belanja': minBelanja,
      'maks_diskon': maksDiskon,
      'banner_image_url': bannerImageUrl,
      'is_active': isActive,
      'updated_at': Timestamp.fromDate(updatedAt ?? DateTime.now()),
    };
  }

  PromoModel copyWith({
    String? promoId,
    String? nama,
    String? kode,
    PromoType? tipe,
    double? nilai,
    double? minBelanja,
    double? maksDiskon,
    String? bannerImageUrl,
    bool? isActive,
    DateTime? updatedAt,
  }) {
    return PromoModel(
      promoId: promoId ?? this.promoId,
      nama: nama ?? this.nama,
      kode: kode ?? this.kode,
      tipe: tipe ?? this.tipe,
      nilai: nilai ?? this.nilai,
      minBelanja: minBelanja ?? this.minBelanja,
      maksDiskon: maksDiskon ?? this.maksDiskon,
      bannerImageUrl: bannerImageUrl ?? this.bannerImageUrl,
      isActive: isActive ?? this.isActive,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

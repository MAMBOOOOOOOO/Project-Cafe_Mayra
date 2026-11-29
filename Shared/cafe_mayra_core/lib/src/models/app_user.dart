import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'enums.dart';

DateTime parseFirestoreDate(dynamic raw, {DateTime? fallback}) {
  if (raw is Timestamp) return raw.toDate();
  if (raw is DateTime) return raw;
  if (raw is String) return DateTime.tryParse(raw) ?? (fallback ?? DateTime.now());
  return fallback ?? DateTime.now();
}

class AppUser {
  const AppUser({
    required this.uid,
    required this.nama,
    required this.email,
    required this.role,
    required this.createdAt,
    this.whatsapp = '',
    this.customerSegment = 'Individu',
    this.photoUrl = '',
    this.isActive = true,
    this.isGuest = false,
  });

  static final math.Random _rng = math.Random();

  /// Generates a random portrait photo URL. When [seed] is provided and
  /// non-empty, picks deterministically from 180 portrait variants so accounts
  /// without a stored photo_url keep a consistent avatar across renders.
  static String pickRandomPhotoUrl([String? seed]) {
    final slot = (seed != null && seed.trim().isNotEmpty)
        ? seed.trim().hashCode.abs() % 180
        : _rng.nextInt(180);
    final gender = slot.isEven ? 'women' : 'men';
    final num = (slot ~/ 2) + 1; // 1..90
    return 'https://randomuser.me/api/portraits/med/$gender/$num.jpg';
  }

  final String uid;
  final String nama;
  final String email;
  final UserRole role;
  final DateTime createdAt;
  final String whatsapp;
  final String customerSegment;
  final String photoUrl;
  final bool isActive;
  final bool isGuest;

  String get effectivePhotoUrl {
    if (photoUrl.trim().isNotEmpty) return photoUrl.trim();
    final seed = uid.isNotEmpty
        ? uid
        : (email.isNotEmpty ? email : nama);
    return pickRandomPhotoUrl(seed);
  }

  factory AppUser.fromMap(Map<String, dynamic> map, {String? id}) {
    final resolvedUid = (map['uid'] as String?) ?? id ?? '';
    final resolvedName = (map['nama'] as String?) ?? 'Pengguna';
    final resolvedEmail = (map['email'] as String?) ?? '';
    final rawPhoto = (map['photo_url'] as String?)?.trim() ?? '';
    return AppUser(
      uid: resolvedUid,
      nama: resolvedName,
      email: resolvedEmail,
      role: UserRole.fromValue(map['role'] as String?),
      whatsapp: (map['whatsapp'] as String?) ?? '',
      customerSegment: (map['customer_segment'] as String?) ?? 'Individu',
      photoUrl: rawPhoto.isNotEmpty
          ? rawPhoto
          : pickRandomPhotoUrl(
              resolvedUid.isNotEmpty
                  ? resolvedUid
                  : (resolvedEmail.isNotEmpty ? resolvedEmail : resolvedName),
            ),
      isActive: (map['is_active'] as bool?) ?? true,
      isGuest: (map['is_guest'] as bool?) ?? false,
      createdAt: parseFirestoreDate(map['created_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'nama': nama,
      'email': email,
      'role': role.value,
      'whatsapp': whatsapp,
      'customer_segment': customerSegment,
      'photo_url': effectivePhotoUrl,
      'is_active': isActive,
      'is_guest': isGuest,
      'created_at': Timestamp.fromDate(createdAt),
    };
  }

  AppUser copyWith({
    String? nama,
    String? email,
    UserRole? role,
    String? whatsapp,
    String? customerSegment,
    String? photoUrl,
    bool? isActive,
    bool? isGuest,
  }) {
    return AppUser(
      uid: uid,
      nama: nama ?? this.nama,
      email: email ?? this.email,
      role: role ?? this.role,
      whatsapp: whatsapp ?? this.whatsapp,
      customerSegment: customerSegment ?? this.customerSegment,
      photoUrl: photoUrl ?? this.photoUrl,
      isActive: isActive ?? this.isActive,
      isGuest: isGuest ?? this.isGuest,
      createdAt: createdAt,
    );
  }
}

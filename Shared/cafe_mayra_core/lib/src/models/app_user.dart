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
    this.birthDate,
    this.nicknameUpdatedAt,
    this.emailVerified = false,
    this.isActive = true,
    this.isGuest = false,
  });

  static const int nicknameCooldownDays = 30;

  static bool isLegacyRandomUserUrl(String raw) =>
      raw.trim().toLowerCase().contains('randomuser.me');

  final String uid;
  final String nama;
  final String email;
  final UserRole role;
  final DateTime createdAt;
  final String whatsapp;
  final String customerSegment;
  final String photoUrl;
  final DateTime? birthDate;
  final DateTime? nicknameUpdatedAt;
  final bool emailVerified;
  final bool isActive;
  final bool isGuest;

  String get effectivePhotoUrl {
    final clean = photoUrl.trim();
    if (clean.isEmpty || isLegacyRandomUserUrl(clean)) return '';
    return clean;
  }

  DateTime? get nextNicknameChangeDate =>
      nicknameUpdatedAt?.add(const Duration(days: nicknameCooldownDays));

  bool canChangeNickname([DateTime? now]) {
    final next = nextNicknameChangeDate;
    if (next == null) return true;
    return !(now ?? DateTime.now()).isBefore(next);
  }

  int nicknameCooldownDaysRemaining([DateTime? now]) {
    final next = nextNicknameChangeDate;
    if (next == null) return 0;
    final current = now ?? DateTime.now();
    if (!current.isBefore(next)) return 0;
    final diffSeconds = next.difference(current).inSeconds;
    return (diffSeconds / Duration.secondsPerDay)
        .ceil()
        .clamp(1, nicknameCooldownDays);
  }

  factory AppUser.fromMap(Map<String, dynamic> map, {String? id}) {
    final resolvedUid = (map['uid'] as String?) ?? id ?? '';
    final resolvedName = (map['nama'] as String?) ?? 'Pengguna';
    final resolvedEmail = (map['email'] as String?) ?? '';
    final rawPhoto = (map['photo_url'] as String?)?.trim() ?? '';
    final rawBirthDate = map['tanggal_lahir'];
    final rawNicknameUpdatedAt = map['nickname_updated_at'];
    return AppUser(
      uid: resolvedUid,
      nama: resolvedName,
      email: resolvedEmail,
      role: UserRole.fromValue(map['role'] as String?),
      whatsapp: (map['whatsapp'] as String?) ?? '',
      customerSegment: (map['customer_segment'] as String?) ?? 'Individu',
      photoUrl: isLegacyRandomUserUrl(rawPhoto) ? '' : rawPhoto,
      birthDate:
          rawBirthDate != null ? parseFirestoreDate(rawBirthDate) : null,
      nicknameUpdatedAt: rawNicknameUpdatedAt != null
          ? parseFirestoreDate(rawNicknameUpdatedAt)
          : null,
      emailVerified: (map['email_verified'] as bool?) ?? false,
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
      if (birthDate != null) 'tanggal_lahir': Timestamp.fromDate(birthDate!),
      if (nicknameUpdatedAt != null)
        'nickname_updated_at': Timestamp.fromDate(nicknameUpdatedAt!),
      'email_verified': emailVerified,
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
    DateTime? birthDate,
    DateTime? nicknameUpdatedAt,
    bool? emailVerified,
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
      birthDate: birthDate ?? this.birthDate,
      nicknameUpdatedAt: nicknameUpdatedAt ?? this.nicknameUpdatedAt,
      emailVerified: emailVerified ?? this.emailVerified,
      isActive: isActive ?? this.isActive,
      isGuest: isGuest ?? this.isGuest,
      createdAt: createdAt,
    );
  }
}

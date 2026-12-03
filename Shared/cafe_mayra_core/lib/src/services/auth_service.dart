import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import '../../firebase_options.dart';
import '../models/app_user.dart';
import '../models/enums.dart';

class AuthService {
  AuthService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _usersRef =>
      _firestore.collection('users');

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  User? get currentFirebaseUser => _auth.currentUser;

  Stream<AppUser?> watchUserProfile(String uid) {
    return _usersRef.doc(uid).snapshots().map((snap) {
      final data = snap.data();
      if (!snap.exists || data == null) return null;
      return AppUser.fromMap(data, id: snap.id);
    });
  }

  Future<AppUser?> fetchUserProfile(String uid) async {
    final snap = await _usersRef.doc(uid).get();
    final data = snap.data();
    if (!snap.exists || data == null) return null;
    return AppUser.fromMap(data, id: snap.id);
  }

  Stream<List<AppUser>> watchAllUsers({int limit = 250}) {
    return _usersRef
        .orderBy('created_at', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs
            .map((doc) => AppUser.fromMap(doc.data(), id: doc.id))
            .toList());
  }

  /// Watches only staff accounts (`barista`, `manager`, `admin`) via a
  /// server-side filter so StaffManagementPage avoids downloading customers.
  Stream<List<AppUser>> watchStaffUsers() {
    return _usersRef
        .where(
          'role',
          whereIn: [
            UserRole.barista.value,
            UserRole.manager.value,
            UserRole.admin.value,
          ],
        )
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((doc) => AppUser.fromMap(doc.data(), id: doc.id))
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  static const String phoneAuthDomain = '@phone.cafemayra.local';

  static bool isSyntheticPhoneAuthEmail(String raw) =>
      raw.trim().toLowerCase().endsWith(phoneAuthDomain);

  static String? phoneFromAuthAlias(String raw) {
    final trimmed = raw.trim().toLowerCase();
    if (!trimmed.endsWith(phoneAuthDomain)) return null;
    final local = trimmed.substring(0, trimmed.length - phoneAuthDomain.length);
    final norm = normalizePhone(local);
    return norm.isEmpty ? null : norm;
  }

  static String phoneToAuthAlias(String phone) {
    final norm = normalizePhone(phone);
    if (norm.isEmpty) return '';
    return '$norm$phoneAuthDomain';
  }

  /// Resolves user-entered login identifier ([identifier], either an email or
  /// Indonesian phone number) into the underlying Firebase Auth email.
  static String resolveLoginAuthEmail(String identifier) {
    final trimmed = identifier.trim();
    if (trimmed.contains('@')) return trimmed;
    final alias = phoneToAuthAlias(trimmed);
    return alias.isNotEmpty ? alias : trimmed;
  }

  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final resolvedEmail = resolveLoginAuthEmail(email);
    final cred = await _auth.signInWithEmailAndPassword(
      email: resolvedEmail,
      password: password,
    );
    final user = cred.user;
    if (user == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'Akun tidak ditemukan.',
      );
    }
    final profile = await fetchUserProfile(user.uid);
    if (profile == null) {
      final rawAuthEmail = user.email ?? resolvedEmail;
      final isPhoneAlias = isSyntheticPhoneAuthEmail(rawAuthEmail);
      final fallbackPhone = phoneFromAuthAlias(rawAuthEmail) ?? '';
      final fallback = AppUser(
        uid: user.uid,
        nama: user.displayName ??
            (isPhoneAlias ? 'Pelanggan' : rawAuthEmail.split('@').first),
        email: isPhoneAlias ? '' : rawAuthEmail,
        whatsapp: fallbackPhone,
        role: UserRole.customer,
        photoUrl: AppUser.pickRandomPhotoUrl(),
        createdAt: DateTime.now(),
      );
      await _usersRef.doc(user.uid).set(fallback.toMap());
      return fallback;
    }
    if (!profile.isActive) {
      await _auth.signOut();
      throw FirebaseAuthException(
        code: 'user-disabled',
        message: 'Akun staf Anda dinonaktifkan. Hubungi Admin.',
      );
    }
    return profile;
  }

  Future<AppUser> registerCustomer({
    required String nama,
    required String whatsapp,
    String email = '',
    required String password,
  }) async {
    final cleanPhone = normalizePhone(whatsapp);
    final cleanEmail = email.trim();
    final authEmail = cleanEmail.isNotEmpty
        ? cleanEmail
        : phoneToAuthAlias(cleanPhone);
    if (authEmail.isEmpty || !authEmail.contains('@')) {
      throw FirebaseAuthException(
        code: 'invalid-phone-number',
        message: 'Nomor telpon tidak valid.',
      );
    }
    final cred = await _auth.createUserWithEmailAndPassword(
      email: authEmail,
      password: password,
    );
    final user = cred.user!;
    await user.updateDisplayName(nama.trim());
    final profile = AppUser(
      uid: user.uid,
      nama: nama.trim(),
      email: cleanEmail,
      whatsapp: cleanPhone.isNotEmpty ? cleanPhone : whatsapp.trim(),
      role: UserRole.customer,
      photoUrl: AppUser.pickRandomPhotoUrl(),
      isActive: true,
      isGuest: false,
      createdAt: DateTime.now(),
    );
    await _usersRef.doc(user.uid).set(profile.toMap());
    return profile;
  }

  Future<AppUser> signInAsGuest({String guestName = 'Tamu Cafe Mayra'}) async {
    final cred = await _auth.signInAnonymously();
    final user = cred.user!;
    final cleanName = guestName.trim().isEmpty ? 'Tamu Cafe Mayra' : guestName.trim();
    final existing = await fetchUserProfile(user.uid);
    if (existing != null) return existing;
    final profile = AppUser(
      uid: user.uid,
      nama: cleanName,
      email: 'guest_${user.uid.substring(0, 6)}@guest.local',
      role: UserRole.customer,
      photoUrl: AppUser.pickRandomPhotoUrl(),
      isActive: true,
      isGuest: true,
      createdAt: DateTime.now(),
    );
    await _usersRef.doc(user.uid).set(profile.toMap());
    return profile;
  }

  /// Creates a staff account using a secondary FirebaseApp so the currently
  /// signed-in Admin remains authenticated.
  Future<AppUser> createStaffAccount({
    required String nama,
    required String email,
    required String password,
    required UserRole role,
  }) async {
    const helperAppName = 'CafeMayraStaffProvisioner';
    FirebaseApp? helperApp;
    try {
      helperApp = Firebase.apps.any((a) => a.name == helperAppName)
          ? Firebase.app(helperAppName)
          : await Firebase.initializeApp(
              name: helperAppName,
              options: DefaultFirebaseOptions.currentPlatform,
            );
      final helperAuth = FirebaseAuth.instanceFor(app: helperApp);
      final cred = await helperAuth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final createdUid = cred.user!.uid;
      await cred.user!.updateDisplayName(nama.trim());
      final profile = AppUser(
        uid: createdUid,
        nama: nama.trim(),
        email: email.trim(),
        role: role,
        photoUrl: AppUser.pickRandomPhotoUrl(),
        isActive: true,
        isGuest: false,
        createdAt: DateTime.now(),
      );
      await _usersRef.doc(createdUid).set(profile.toMap());
      await helperAuth.signOut();
      return profile;
    } finally {
      if (helperApp != null) {
        try {
          await helperApp.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> updateUserRoleAndStatus({
    required String uid,
    required UserRole role,
    required bool isActive,
    String? nama,
  }) async {
    final updates = <String, dynamic>{
      'role': role.value,
      'is_active': isActive,
    };
    if (nama != null && nama.trim().isNotEmpty) {
      updates['nama'] = nama.trim();
    }
    await _usersRef.doc(uid).update(updates);
  }

  /// Normalizes Indonesian phone/WhatsApp strings to digit-only local format
  /// (`08...`) so duplicates like `+62 812-34` and `081234` are caught.
  static String normalizePhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    if (digits.startsWith('62')) return '0${digits.substring(2)}';
    return digits;
  }

  static String normalizeEmail(String raw) => raw.trim().toLowerCase();

  /// Generates common formatted variants of a phone number for indexed
  /// Firestore `whereIn` lookups (`08...`, `62...`, `+62...`, and raw trimmed).
  static List<String> buildPhoneLookupVariants(String raw) {
    final trimmed = raw.trim();
    final norm = normalizePhone(trimmed);
    if (norm.isEmpty) return const [];
    final variants = <String>{
      if (trimmed.isNotEmpty) trimmed,
      norm,
      if (norm.startsWith('0') && norm.length > 1) ...[
        '62${norm.substring(1)}',
        '+62${norm.substring(1)}',
      ],
    };
    return variants.toList();
  }

  /// Generates email case variants for indexed Firestore `whereIn` lookups.
  static List<String> buildEmailLookupVariants(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const [];
    final lower = trimmed.toLowerCase();
    if (trimmed == lower) return [trimmed];
    return [trimmed, lower];
  }

  /// Returns an Indonesian validation error when [whatsapp] or [email] matches
  /// another non-guest user in [existingUsers], or `null` if unique.
  /// Duplicate display names (`nama`) are explicitly allowed.
  static String? validateCustomerContactUniqueness({
    required Iterable<AppUser> existingUsers,
    required String whatsapp,
    required String email,
    String? excludeUid,
  }) {
    final normWa = normalizePhone(whatsapp);
    final normEmail = normalizeEmail(email);

    for (final user in existingUsers) {
      if (excludeUid != null && user.uid == excludeUid) continue;
      if (user.isGuest) continue;
      if (normWa.isNotEmpty && normalizePhone(user.whatsapp) == normWa) {
        return 'No. telpon sudah digunakan oleh akun ${user.nama}.';
      }
      if (normEmail.isNotEmpty && normalizeEmail(user.email) == normEmail) {
        return 'Email sudah digunakan oleh akun ${user.nama}.';
      }
    }
    return null;
  }

  Future<void> _ensureUniqueContact({
    required String whatsapp,
    required String email,
    String? excludeUid,
  }) async {
    final phoneVariants = buildPhoneLookupVariants(whatsapp);
    final emailVariants = buildEmailLookupVariants(email);
    if (phoneVariants.isEmpty && emailVariants.isEmpty) return;

    // Use targeted indexed equality queries in parallel instead of scanning the
    // entire `users` collection on every add/edit.
    final snaps = await Future.wait([
      if (phoneVariants.isNotEmpty)
        _usersRef.where('whatsapp', whereIn: phoneVariants).limit(5).get()
      else
        Future<QuerySnapshot<Map<String, dynamic>>?>.value(null),
      if (emailVariants.isNotEmpty)
        _usersRef.where('email', whereIn: emailVariants).limit(5).get()
      else
        Future<QuerySnapshot<Map<String, dynamic>>?>.value(null),
    ]);

    final candidatesByUid = <String, AppUser>{};
    for (final snap in snaps) {
      if (snap == null) continue;
      for (final d in snap.docs) {
        candidatesByUid[d.id] = AppUser.fromMap(d.data(), id: d.id);
      }
    }

    final err = validateCustomerContactUniqueness(
      existingUsers: candidatesByUid.values,
      whatsapp: whatsapp,
      email: email,
      excludeUid: excludeUid,
    );
    if (err != null) {
      throw FormatException(err);
    }
  }

  Future<AppUser> createManualCustomerProfile({
    required String nama,
    String whatsapp = '',
    String email = '',
    String customerSegment = 'Individu',
  }) async {
    final normWa = normalizePhone(whatsapp);
    final cleanWa = normWa.isNotEmpty ? normWa : whatsapp.trim();
    final cleanEmail = normalizeEmail(email);
    await _ensureUniqueContact(whatsapp: cleanWa, email: cleanEmail);
    final docRef = _usersRef.doc();
    final profile = AppUser(
      uid: docRef.id,
      nama: nama.trim(),
      email: cleanEmail,
      role: UserRole.customer,
      whatsapp: cleanWa,
      customerSegment: customerSegment,
      photoUrl: AppUser.pickRandomPhotoUrl(),
      isActive: true,
      isGuest: false,
      createdAt: DateTime.now(),
    );
    await docRef.set(profile.toMap());
    return profile;
  }

  Future<void> updateUserPhotoUrl({
    required String uid,
    required String photoUrl,
  }) async {
    await _usersRef.doc(uid).update({'photo_url': photoUrl.trim()});
  }

  Future<void> updateCustomerInfo({
    required String uid,
    required String nama,
    String whatsapp = '',
    String? email,
    String customerSegment = 'Individu',
  }) async {
    final normWa = normalizePhone(whatsapp);
    final cleanWa = normWa.isNotEmpty ? normWa : whatsapp.trim();
    final cleanEmail = email != null ? normalizeEmail(email) : null;
    await _ensureUniqueContact(
      whatsapp: cleanWa,
      email: cleanEmail ?? '',
      excludeUid: uid,
    );
    final updates = <String, dynamic>{
      'nama': nama.trim(),
      'whatsapp': cleanWa,
      'customer_segment': customerSegment,
    };
    if (cleanEmail != null) {
      updates['email'] = cleanEmail;
    }
    await _usersRef.doc(uid).update(updates);
  }

  /// Allows an authenticated customer to add/update their own profile contact
  /// info (such as email after phone registration) within `firestore.rules`.
  Future<void> updateOwnCustomerProfile({
    required String uid,
    String? nama,
    String? email,
    String? whatsapp,
  }) async {
    final updates = <String, dynamic>{};
    if (nama != null && nama.trim().isNotEmpty) {
      updates['nama'] = nama.trim();
      await _auth.currentUser?.updateDisplayName(nama.trim());
    }
    if (email != null) {
      updates['email'] = email.trim();
    }
    if (whatsapp != null) {
      final norm = normalizePhone(whatsapp);
      updates['whatsapp'] = norm.isNotEmpty ? norm : whatsapp.trim();
    }
    if (updates.isEmpty) return;
    await _usersRef.doc(uid).update(updates);
  }

  Future<void> signOut() => _auth.signOut();
}

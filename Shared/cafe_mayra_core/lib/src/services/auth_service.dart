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

  Stream<List<AppUser>> watchAllUsers() {
    return _usersRef
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((doc) => AppUser.fromMap(doc.data(), id: doc.id))
            .toList());
  }

  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final cred = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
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
      final fallback = AppUser(
        uid: user.uid,
        nama: user.displayName ?? email.split('@').first,
        email: user.email ?? email.trim(),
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
    required String email,
    required String password,
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = cred.user!;
    await user.updateDisplayName(nama.trim());
    final profile = AppUser(
      uid: user.uid,
      nama: nama.trim(),
      email: email.trim(),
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
    final normWa = normalizePhone(whatsapp);
    final normEmail = normalizeEmail(email);
    if (normWa.isEmpty && normEmail.isEmpty) return;
    final snap = await _usersRef.get();
    final existing =
        snap.docs.map((d) => AppUser.fromMap(d.data(), id: d.id));
    final err = validateCustomerContactUniqueness(
      existingUsers: existing,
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
    await _ensureUniqueContact(whatsapp: whatsapp, email: email);
    final docRef = _usersRef.doc();
    final profile = AppUser(
      uid: docRef.id,
      nama: nama.trim(),
      email: email.trim(),
      role: UserRole.customer,
      whatsapp: whatsapp.trim(),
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
    await _ensureUniqueContact(
      whatsapp: whatsapp,
      email: email ?? '',
      excludeUid: uid,
    );
    final updates = <String, dynamic>{
      'nama': nama.trim(),
      'whatsapp': whatsapp.trim(),
      'customer_segment': customerSegment,
    };
    if (email != null) {
      updates['email'] = email.trim();
    }
    await _usersRef.doc(uid).update(updates);
  }

  Future<void> signOut() => _auth.signOut();
}

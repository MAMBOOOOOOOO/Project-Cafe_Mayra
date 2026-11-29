import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/cafe_settings.dart';

class SettingsRepository {
  SettingsRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> get _doc =>
      _firestore.collection('settings').doc('cafe_profile');

  Stream<CafeSettings> watchSettings() {
    return _doc.snapshots().map((snap) {
      final data = snap.data();
      if (!snap.exists || data == null) return const CafeSettings();
      return CafeSettings.fromMap(data);
    });
  }

  Future<CafeSettings> fetchSettings() async {
    final snap = await _doc.get();
    final data = snap.data();
    if (!snap.exists || data == null) return const CafeSettings();
    return CafeSettings.fromMap(data);
  }

  Future<void> saveSettings(CafeSettings settings) async {
    await _doc.set(settings.toMap(), SetOptions(merge: true));
  }
}

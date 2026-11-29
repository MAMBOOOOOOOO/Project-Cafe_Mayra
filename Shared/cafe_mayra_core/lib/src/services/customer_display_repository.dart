import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/customer_display_state.dart';

class CustomerDisplayRepository {
  CustomerDisplayRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> get _doc =>
      _firestore.collection('pos_display').doc('active');

  Stream<CustomerDisplayState> watchDisplayState() {
    return _doc.snapshots().map((snap) {
      final data = snap.data();
      if (!snap.exists || data == null) return const CustomerDisplayState();
      return CustomerDisplayState.fromMap(data);
    });
  }

  Future<void> updateDisplayState(CustomerDisplayState state) async {
    await _doc.set(state.toMap());
  }

  Future<void> clearDisplayState() async {
    await _doc.set(const CustomerDisplayState().toMap());
  }
}

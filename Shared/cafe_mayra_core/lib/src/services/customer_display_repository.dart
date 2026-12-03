import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/customer_display_state.dart';

class CustomerDisplayRepository {
  CustomerDisplayRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _docForBranch(String branchId) {
    final clean = branchId.trim();
    final docId =
        (clean.isEmpty || clean == 'cabang_utama') ? 'active' : 'branch_$clean';
    return _firestore.collection('pos_display').doc(docId);
  }

  Stream<CustomerDisplayState> watchDisplayState({String branchId = ''}) {
    return _docForBranch(branchId).snapshots().map((snap) {
      final data = snap.data();
      if (!snap.exists || data == null) return const CustomerDisplayState();
      return CustomerDisplayState.fromMap(data);
    });
  }

  Future<void> updateDisplayState(
    CustomerDisplayState state, {
    String branchId = '',
  }) async {
    await _docForBranch(branchId).set(state.toMap());
  }

  Future<void> clearDisplayState({String branchId = ''}) async {
    await _docForBranch(branchId).set(const CustomerDisplayState().toMap());
  }
}

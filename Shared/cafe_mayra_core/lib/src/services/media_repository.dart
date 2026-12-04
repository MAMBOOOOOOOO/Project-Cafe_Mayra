import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/media_image.dart';

class MediaRepository {
  MediaRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _ref =>
      _firestore.collection('media_images');

  Stream<List<MediaImageItem>> watchMediaImages() {
    return _ref.orderBy('created_at', descending: true).snapshots().map(
          (snap) => snap.docs
              .map((d) => MediaImageItem.fromMap(d.data(), id: d.id))
              .toList(),
        );
  }

  Future<MediaImageItem> upsertMediaImage(MediaImageItem item) async {
    final docRef = item.imageId.isEmpty ? _ref.doc() : _ref.doc(item.imageId);
    final toSave = item.copyWith(imageId: docRef.id);
    await docRef.set(toSave.toMap());
    return toSave;
  }

  Future<void> deleteMediaImage(String imageId) async {
    await _ref.doc(imageId).delete();
  }
}


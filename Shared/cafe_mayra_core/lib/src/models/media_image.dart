import 'package:cloud_firestore/cloud_firestore.dart';

class MediaImageItem {
  const MediaImageItem({
    required this.imageId,
    required this.nama,
    required this.url,
    this.branchId = '',
    required this.createdAt,
  });

  final String imageId;
  final String nama;
  final String url;
  final String branchId;
  final DateTime createdAt;

  factory MediaImageItem.fromMap(Map<String, dynamic> map, {String? id}) {
    final ts = map['created_at'];
    DateTime createdAt;
    if (ts is Timestamp) {
      createdAt = ts.toDate();
    } else if (ts is String) {
      createdAt = DateTime.tryParse(ts) ?? DateTime.now();
    } else {
      createdAt = DateTime.now();
    }
    return MediaImageItem(
      imageId: id ?? (map['image_id'] as String?) ?? '',
      nama: ((map['nama'] as String?) ?? '').trim(),
      url: ((map['url'] as String?) ?? '').trim(),
      branchId: ((map['branch_id'] as String?) ?? '').trim(),
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'image_id': imageId,
        'nama': nama.trim(),
        'url': url.trim(),
        if (branchId.trim().isNotEmpty) 'branch_id': branchId.trim(),
        'created_at': Timestamp.fromDate(createdAt),
      };

  MediaImageItem copyWith({
    String? imageId,
    String? nama,
    String? url,
    String? branchId,
    DateTime? createdAt,
  }) {
    return MediaImageItem(
      imageId: imageId ?? this.imageId,
      nama: nama ?? this.nama,
      url: url ?? this.url,
      branchId: branchId ?? this.branchId,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}


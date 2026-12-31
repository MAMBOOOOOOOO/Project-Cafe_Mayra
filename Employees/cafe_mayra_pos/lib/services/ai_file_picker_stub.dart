import 'dart:typed_data';

class PickedAiFile {
  const PickedAiFile({
    required this.name,
    required this.mimeType,
    required this.bytes,
  });

  final String name;
  final String mimeType;
  final Uint8List bytes;
}

Future<PickedAiFile?> pickAiAttachmentFile({
  required String accept,
  int maxBytes = 15 * 1024 * 1024,
}) async {
  return null;
}

void triggerImageDownload({
  required Uint8List bytes,
  required String mimeType,
  required String fileName,
}) {}

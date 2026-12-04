import 'media_upload_service_stub.dart'
    if (dart.library.js_interop) 'media_upload_service_web.dart' as impl;

class MediaUploadService {
  static Future<String?> uploadImage({
    required String uploadUrl,
    required String fileName,
    required String base64Data,
  }) =>
      impl.uploadImage(
        uploadUrl: uploadUrl,
        fileName: fileName,
        base64Data: base64Data,
      );

  static Future<void> deleteImage({
    required String uploadUrl,
    required String imageUrl,
  }) =>
      impl.deleteImage(uploadUrl: uploadUrl, imageUrl: imageUrl);
}

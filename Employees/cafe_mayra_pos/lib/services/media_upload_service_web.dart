import 'dart:convert';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

Future<String?> uploadImage({
  required String uploadUrl,
  required String fileName,
  required String base64Data,
}) async {
  final target = uploadUrl.trim();
  if (target.isEmpty) return null;

  try {
    final headers = web.Headers();
    headers.append('Content-Type', 'application/json');

    final response = await web.window
        .fetch(
          target.toJS,
          web.RequestInit(
            method: 'POST',
            headers: headers,
            body: jsonEncode({
              'filename': fileName,
              'data_base64': base64Data,
            }).toJS,
          ),
        )
        .toDart;
    if (!response.ok) return null;
    final text = (await response.text().toDart).toDart;
    final decoded = jsonDecode(text);
    if (decoded is Map<String, dynamic>) {
      final url = (decoded['url'] as String?)?.trim() ?? '';
      return url.isNotEmpty ? url : null;
    }
  } catch (_) {}
  return null;
}

Future<void> deleteImage({
  required String uploadUrl,
  required String imageUrl,
}) async {
  final cleanUpload = uploadUrl.trim();
  if (cleanUpload.isEmpty || imageUrl.trim().isEmpty) return;

  final uri = Uri.tryParse(imageUrl.trim());
  if (uri == null || uri.pathSegments.isEmpty) return;
  final fileName = uri.pathSegments.last.trim();
  if (fileName.isEmpty) return;

  final deleteUrl = cleanUpload.endsWith('/upload')
      ? '${cleanUpload.substring(0, cleanUpload.length - '/upload'.length)}/delete'
      : '';
  if (deleteUrl.isEmpty) return;

  try {
    final headers = web.Headers();
    headers.append('Content-Type', 'application/json');
    await web.window
        .fetch(
          deleteUrl.toJS,
          web.RequestInit(
            method: 'POST',
            headers: headers,
            body: jsonEncode({'filename': fileName}).toJS,
          ),
        )
        .toDart;
  } catch (_) {}
}

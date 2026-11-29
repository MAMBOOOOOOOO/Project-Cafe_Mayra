import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

/// Prompts the browser file picker for an image, resizes it onto a canvas
/// so Firestore documents stay compact, and returns pure base64 payload.
Future<String?> pickImageAsBase64({int maxDimension = 720}) async {
  final completer = Completer<String?>();
  final input = web.document.createElement('input') as web.HTMLInputElement
    ..type = 'file'
    ..accept = 'image/*'
    ..style.display = 'none';

  void cleanup() => input.remove();

  input.onChange.listen((_) {
    final files = input.files;
    if (files == null || files.length == 0) {
      cleanup();
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    final file = files.item(0);
    if (file == null) {
      cleanup();
      if (!completer.isCompleted) completer.complete(null);
      return;
    }

    final reader = web.FileReader();
    reader.onLoadEnd.listen((_) {
      final rawResult = reader.result;
      final dataUrl = (rawResult as JSString?)?.toDart ?? '';
      if (dataUrl.isEmpty) {
        cleanup();
        if (!completer.isCompleted) completer.complete(null);
        return;
      }

      final img = web.HTMLImageElement()..src = dataUrl;
      img.onLoad.listen((_) {
        try {
          int w = img.naturalWidth;
          int h = img.naturalHeight;
          if (w <= 0 || h <= 0) {
            final commaIdx = dataUrl.indexOf(',');
            cleanup();
            completer.complete(
              commaIdx >= 0 ? dataUrl.substring(commaIdx + 1) : null,
            );
            return;
          }
          if (w > maxDimension || h > maxDimension) {
            if (w >= h) {
              h = (h * maxDimension / w).round().clamp(1, maxDimension);
              w = maxDimension;
            } else {
              w = (w * maxDimension / h).round().clamp(1, maxDimension);
              h = maxDimension;
            }
          }
          final canvas =
              web.document.createElement('canvas') as web.HTMLCanvasElement
                ..width = w
                ..height = h;
          final ctx = canvas.context2D;
          ctx.drawImage(img, 0, 0, w.toDouble(), h.toDouble());
          final resizedUrl = canvas.toDataURL('image/jpeg', 0.84.toJS);
          final commaIdx = resizedUrl.indexOf(',');
          final base64 =
              commaIdx >= 0 ? resizedUrl.substring(commaIdx + 1) : resizedUrl;
          // Ensure base64 decodes cleanly before returning.
          base64Decode(base64);
          cleanup();
          if (!completer.isCompleted) completer.complete(base64);
        } catch (_) {
          final commaIdx = dataUrl.indexOf(',');
          cleanup();
          if (!completer.isCompleted) {
            completer.complete(
              commaIdx >= 0 ? dataUrl.substring(commaIdx + 1) : null,
            );
          }
        }
      });
      img.onError.listen((_) {
        cleanup();
        if (!completer.isCompleted) completer.complete(null);
      });
    });
    reader.readAsDataURL(file);
  });

  web.document.body?.append(input);
  input.click();
  return completer.future;
}

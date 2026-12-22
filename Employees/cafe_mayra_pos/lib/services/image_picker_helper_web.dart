import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'package:web/web.dart' as web;
import 'image_picker_helper.dart';

/// Prompts the browser file picker for an image, resizes it onto a canvas
/// so Firestore documents stay compact, and returns pure base64 payload.
Future<String?> pickImageAsBase64({int maxDimension = 720}) async {
  final picked = await pickImageWithMeta(maxDimension: maxDimension);
  return picked?.base64;
}

/// Same as [pickImageAsBase64], also returning the original filename so upload
/// dialogs can pre-fill the photo name automatically.
Future<PickedImageData?> pickImageWithMeta({int maxDimension = 720}) async {
  final completer = Completer<PickedImageData?>();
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
    final pickedName = file.name;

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
            final raw = commaIdx >= 0 ? dataUrl.substring(commaIdx + 1) : '';
            completer.complete(
              raw.isEmpty
                  ? null
                  : PickedImageData(base64: raw, fileName: pickedName),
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
          if (!completer.isCompleted) {
            completer.complete(
              PickedImageData(base64: base64, fileName: pickedName),
            );
          }
        } catch (_) {
          final commaIdx = dataUrl.indexOf(',');
          cleanup();
          if (!completer.isCompleted) {
            final raw = commaIdx >= 0 ? dataUrl.substring(commaIdx + 1) : '';
            completer.complete(
              raw.isEmpty
                  ? null
                  : PickedImageData(base64: raw, fileName: pickedName),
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

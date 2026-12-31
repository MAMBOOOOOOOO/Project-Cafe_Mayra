import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;
import 'ai_file_picker_stub.dart';

export 'ai_file_picker_stub.dart' show PickedAiFile;

String _inferMimeType(String name, String rawType) {
  final clean = rawType.trim();
  if (clean.isNotEmpty) return clean;
  final lower = name.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.pdf')) return 'application/pdf';
  if (lower.endsWith('.csv')) return 'text/csv';
  if (lower.endsWith('.json')) return 'application/json';
  if (lower.endsWith('.txt') || lower.endsWith('.md')) return 'text/plain';
  return 'application/octet-stream';
}

Future<PickedAiFile?> pickAiAttachmentFile({
  required String accept,
  int maxBytes = 15 * 1024 * 1024,
}) async {
  final completer = Completer<PickedAiFile?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = accept;

  late final JSFunction onChangeJs;
  late final JSFunction onFocusJs;

  void cleanup() {
    input.removeEventListener('change', onChangeJs);
    web.window.removeEventListener('focus', onFocusJs);
  }

  onChangeJs = ((web.Event _) {
    cleanup();
    final files = input.files;
    if (files == null || files.length == 0) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    final file = files.item(0);
    if (file == null) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    if (file.size > maxBytes) {
      if (!completer.isCompleted) {
        completer.completeError(
          Exception(
            'Ukuran file terlalu besar (${(file.size / (1024 * 1024)).toStringAsFixed(1)} MB). Maksimal ${(maxBytes / (1024 * 1024)).round()} MB.',
          ),
        );
      }
      return;
    }
    final reader = web.FileReader();
    reader.addEventListener(
      'loadend',
      ((web.Event _) {
        try {
          final result = reader.result;
          if (result == null) {
            if (!completer.isCompleted) completer.complete(null);
            return;
          }
          final buffer = (result as JSArrayBuffer).toDart;
          final bytes = Uint8List.view(buffer);
          if (!completer.isCompleted) {
            completer.complete(
              PickedAiFile(
                name: file.name,
                mimeType: _inferMimeType(file.name, file.type),
                bytes: bytes,
              ),
            );
          }
        } catch (e) {
          if (!completer.isCompleted) completer.completeError(e);
        }
      }).toJS,
    );
    reader.addEventListener(
      'error',
      ((web.Event _) {
        if (!completer.isCompleted) {
          completer.completeError(
            Exception('Gagal membaca file yang dipilih.'),
          );
        }
      }).toJS,
    );
    reader.readAsArrayBuffer(file);
  }).toJS;

  onFocusJs = ((web.Event _) {
    Future<void>.delayed(const Duration(milliseconds: 700), () {
      if (!completer.isCompleted &&
          (input.files == null || input.files!.length == 0)) {
        cleanup();
        completer.complete(null);
      }
    });
  }).toJS;

  input.addEventListener('change', onChangeJs);
  web.window.addEventListener('focus', onFocusJs);
  input.click();
  return completer.future;
}

void triggerImageDownload({
  required Uint8List bytes,
  required String mimeType,
  required String fileName,
}) {
  try {
    final b64 = base64Encode(bytes);
    final anchor = web.HTMLAnchorElement()
      ..href = 'data:$mimeType;base64,$b64'
      ..download = fileName;
    anchor.click();
  } catch (_) {}
}

import 'dart:async';

import 'image_picker_helper_stub.dart'
    if (dart.library.js_interop) 'image_picker_helper_web.dart' as impl;

class PickedImageData {
  const PickedImageData({required this.base64, this.fileName = ''});

  final String base64;
  final String fileName;

  /// Clean display label derived from the file name (without extension).
  String get suggestedLabel {
    final trimmed = fileName.trim();
    if (trimmed.isEmpty) return '';
    final dot = trimmed.lastIndexOf('.');
    final stem = dot > 0 ? trimmed.substring(0, dot) : trimmed;
    return stem.replaceAll(RegExp(r'[_-]+'), ' ').trim();
  }
}

Future<String?> pickImageAsBase64({int maxDimension = 720}) =>
    impl.pickImageAsBase64(maxDimension: maxDimension);

Future<PickedImageData?> pickImageWithMeta({int maxDimension = 720}) =>
    impl.pickImageWithMeta(maxDimension: maxDimension);

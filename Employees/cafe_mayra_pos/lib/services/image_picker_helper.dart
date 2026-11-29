import 'dart:async';

import 'image_picker_helper_stub.dart'
    if (dart.library.js_interop) 'image_picker_helper_web.dart' as impl;

Future<String?> pickImageAsBase64({int maxDimension = 720}) =>
    impl.pickImageAsBase64(maxDimension: maxDimension);

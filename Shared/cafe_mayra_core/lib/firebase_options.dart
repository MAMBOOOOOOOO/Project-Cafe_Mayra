import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Firebase options for project `db-cafe-mayra` shared by Customer (Android)
/// and Employees (Web POS & Management).
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        return web;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDSe-GCIp5hFdRufyYqwG42Q8-TqJ3LvFM',
    appId: '1:623961276374:web:6b78e45c7d64cfe82c6e77',
    messagingSenderId: '623961276374',
    projectId: 'db-cafe-mayra',
    authDomain: 'db-cafe-mayra.firebaseapp.com',
    storageBucket: 'db-cafe-mayra.firebasestorage.app',
    measurementId: 'G-Q01WX157M6',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBtC3mR7rZIYvKhYIALiKMYeVL61aLv1MU',
    appId: '1:623961276374:android:9d5358a0cc88a6172c6e77',
    messagingSenderId: '623961276374',
    projectId: 'db-cafe-mayra',
    storageBucket: 'db-cafe-mayra.firebasestorage.app',
  );
}

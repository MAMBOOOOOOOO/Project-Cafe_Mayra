import 'sound_alert_stub.dart'
    if (dart.library.js_interop) 'sound_alert_web.dart' as impl;

class SoundAlertService {
  static void playNewOrderChime() => impl.playNewOrderChime();
}

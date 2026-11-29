import 'window_launcher_stub.dart'
    if (dart.library.js_interop) 'window_launcher_web.dart' as impl;

class WindowLauncher {
  static bool openCustomerDisplayWindow() =>
      impl.openCustomerDisplayWindow();

  static void toggleFullscreen() => impl.toggleBrowserFullscreen();

  static String customerDisplayUrl() => impl.customerDisplayUrl();
}

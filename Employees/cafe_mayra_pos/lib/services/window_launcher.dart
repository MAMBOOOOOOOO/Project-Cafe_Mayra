import 'window_launcher_stub.dart'
    if (dart.library.js_interop) 'window_launcher_web.dart' as impl;

class WindowLauncher {
  static bool openCustomerDisplayWindow({String branchId = ''}) =>
      impl.openCustomerDisplayWindow(branchId: branchId);

  static void toggleFullscreen() => impl.toggleBrowserFullscreen();

  static String customerDisplayUrl({String branchId = ''}) =>
      impl.customerDisplayUrl(branchId: branchId);
}

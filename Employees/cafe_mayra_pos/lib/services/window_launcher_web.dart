import 'package:web/web.dart' as web;

String customerDisplayUrl() {
  final current = Uri.base;
  final target = current.replace(
    queryParameters: {
      ...current.queryParameters,
      'view': 'customer-display',
    },
  );
  return target.toString();
}

bool openCustomerDisplayWindow() {
  final leftOffset = web.window.screen.width;
  final win = web.window.open(
    customerDisplayUrl(),
    'cafe_mayra_customer_display',
    'left=$leftOffset,top=0,width=1200,height=720,resizable=yes,scrollbars=no',
  );
  return win != null;
}

void toggleBrowserFullscreen() {
  try {
    if (web.document.fullscreenElement != null) {
      web.document.exitFullscreen();
    } else {
      web.document.documentElement?.requestFullscreen();
    }
  } catch (_) {}
}

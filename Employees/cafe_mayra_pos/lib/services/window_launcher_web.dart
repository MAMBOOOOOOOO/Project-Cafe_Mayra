import 'package:web/web.dart' as web;

String customerDisplayUrl({String branchId = ''}) {
  final current = Uri.base;
  final params = <String, String>{
    ...current.queryParameters,
    'view': 'customer-display',
  };
  final cleanBranch = branchId.trim();
  if (cleanBranch.isNotEmpty) {
    params['branch'] = cleanBranch;
  } else {
    params.remove('branch');
  }
  final target = current.replace(queryParameters: params);
  return target.toString();
}

bool openCustomerDisplayWindow({String branchId = ''}) {
  final leftOffset = web.window.screen.width;
  final win = web.window.open(
    customerDisplayUrl(branchId: branchId),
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

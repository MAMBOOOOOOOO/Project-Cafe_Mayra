bool openCustomerDisplayWindow({String branchId = ''}) => false;

void toggleBrowserFullscreen() {}

String customerDisplayUrl({String branchId = ''}) {
  final clean = branchId.trim();
  if (clean.isEmpty) return '?view=customer-display';
  return '?view=customer-display&branch=${Uri.encodeQueryComponent(clean)}';
}

import 'package:flutter/material.dart';
import '../theme/customer_theme.dart';

/// Menunda pembangunan tree halaman tab baru selama satu frame agar animasi
/// perpindahan tab tetap ringan dan responsif di perangkat bergerak.
class LazyTabGate extends StatefulWidget {
  const LazyTabGate({
    super.key,
    required this.label,
    required this.builder,
  });

  final String label;
  final WidgetBuilder builder;

  @override
  State<LazyTabGate> createState() => _LazyTabGateState();
}

class _LazyTabGateState extends State<LazyTabGate> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_ready) {
        setState(() => _ready = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) {
      return widget.builder(context);
    }
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        decoration: BoxDecoration(
          color: CustomerColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: CustomerColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: CustomerColors.caramel,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Memuat ${widget.label}...',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: CustomerColors.espresso,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

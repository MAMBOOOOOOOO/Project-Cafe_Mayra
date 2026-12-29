import 'package:flutter/material.dart';

/// Varian merek resmi ekosistem Cafe Mayra.
enum CafeMayraBrandVariant {
  /// Aplikasi Customer (Espresso gelap + uap monogram "M" terracotta).
  customer,

  /// Aplikasi Employees / POS (Terracotta Roast + lencana verifikasi POS).
  employees,
}

/// Logo vektor resmi Cafe Mayra (identik dengan file SVG `cafe_mayra_*_logo.svg`).
/// Dirender dengan [CustomPainter] agar tajam di segala resolusi tanpa dependensi eksternal.
class CafeMayraLogo extends StatelessWidget {
  const CafeMayraLogo({
    super.key,
    this.variant = CafeMayraBrandVariant.customer,
    this.size = 40,
  });

  const CafeMayraLogo.customer({
    super.key,
    this.size = 40,
  }) : variant = CafeMayraBrandVariant.customer;

  const CafeMayraLogo.employees({
    super.key,
    this.size = 40,
  }) : variant = CafeMayraBrandVariant.employees;

  final CafeMayraBrandVariant variant;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: variant == CafeMayraBrandVariant.employees
          ? 'Logo Cafe Mayra POS'
          : 'Logo Cafe Mayra',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _CafeMayraLogoPainter(variant: variant),
        ),
      ),
    );
  }
}

class _CafeMayraLogoPainter extends CustomPainter {
  const _CafeMayraLogoPainter({required this.variant});

  final CafeMayraBrandVariant variant;

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / 512.0;
    final scaleY = size.height / 512.0;
    canvas.save();
    canvas.scale(scaleX, scaleY);

    final isEmployees = variant == CafeMayraBrandVariant.employees;

    // 1. Squircle background with subtle artisanal gradient
    final bgRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(16, 16, 480, 480),
      const Radius.circular(116),
    );
    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isEmployees
            ? const [Color(0xFFC06638), Color(0xFF8E411C)]
            : const [Color(0xFF2B221D), Color(0xFF171311)],
      ).createShader(const Rect.fromLTWH(16, 16, 480, 480));
    canvas.drawRRect(bgRect, bgPaint);

    // 2. Subtle inner hairline frame
    final innerRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(34, 34, 444, 444),
      const Radius.circular(100),
    );
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = isEmployees
          ? const Color(0x3DFAF8F5)
          : const Color(0x52A8552A);
    canvas.drawRRect(innerRect, borderPaint);

    // 3. Signature "M" aroma steam
    final steamPath = Path();
    if (isEmployees) {
      steamPath
        ..moveTo(168, 172)
        ..cubicTo(168, 132, 192, 110, 208, 110)
        ..cubicTo(224, 110, 232, 138, 240, 152)
        ..cubicTo(248, 138, 256, 110, 272, 110)
        ..cubicTo(288, 110, 312, 132, 312, 172);
    } else {
      steamPath
        ..moveTo(174, 176)
        ..cubicTo(174, 134, 198, 112, 214, 112)
        ..cubicTo(230, 112, 238, 140, 246, 154)
        ..cubicTo(254, 140, 262, 112, 278, 112)
        ..cubicTo(294, 112, 318, 134, 318, 176);
    }
    final steamPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 20
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (isEmployees) {
      steamPaint.color = const Color(0xFFF5DEC9);
    } else {
      steamPaint.shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFE7A97E), Color(0xFFC86A3A)],
      ).createShader(const Rect.fromLTWH(174, 112, 144, 64));
    }
    canvas.drawPath(steamPath, steamPaint);

    // 4. Artisanal Coffee Cup Body
    final cupPath = Path();
    if (isEmployees) {
      cupPath
        ..moveTo(126, 208)
        ..lineTo(326, 208)
        ..lineTo(326, 282)
        ..cubicTo(326, 338, 281, 382, 226, 382)
        ..cubicTo(171, 382, 126, 338, 126, 282)
        ..close();
    } else {
      cupPath
        ..moveTo(132, 212)
        ..lineTo(334, 212)
        ..lineTo(334, 288)
        ..cubicTo(334, 345, 289, 390, 233, 390)
        ..cubicTo(177, 390, 132, 345, 132, 288)
        ..close();
    }
    final cupPaint = Paint()..color = const Color(0xFFFAF8F5);
    canvas.drawPath(cupPath, cupPaint);

    // 5. Subtle Inner Crema Line
    final cremaPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..color = isEmployees
          ? const Color(0x4DA8552A)
          : const Color(0x59A8552A);
    canvas.drawLine(
      isEmployees ? const Offset(162, 238) : const Offset(168, 242),
      isEmployees ? const Offset(290, 238) : const Offset(298, 242),
      cremaPaint,
    );

    // 6. Minimalist Cup Handle
    final handlePath = Path();
    if (isEmployees) {
      handlePath
        ..moveTo(326, 230)
        ..lineTo(352, 230)
        ..cubicTo(378, 230, 398, 250, 398, 276)
        ..cubicTo(398, 302, 378, 322, 352, 322)
        ..lineTo(318, 322);
    } else {
      handlePath
        ..moveTo(334, 234)
        ..lineTo(360, 234)
        ..cubicTo(388, 234, 408, 254, 408, 282)
        ..cubicTo(408, 310, 388, 330, 360, 330)
        ..lineTo(326, 330);
    }
    final handlePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFFAF8F5);
    canvas.drawPath(handlePath, handlePaint);

    // 7. Warm Saucer Arc
    final saucerPath = Path();
    if (isEmployees) {
      saucerPath
        ..moveTo(114, 414)
        ..cubicTo(156, 428, 274, 428, 318, 416);
    } else {
      saucerPath
        ..moveTo(118, 422)
        ..cubicTo(164, 438, 302, 438, 348, 422);
    }
    final saucerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18
      ..strokeCap = StrokeCap.round
      ..color = isEmployees
          ? const Color(0xFFF5DEC9)
          : const Color(0xFFE7A97E);
    canvas.drawPath(saucerPath, saucerPaint);

    // 8. Employees POS Distinction Badge
    if (isEmployees) {
      canvas.drawCircle(
        const Offset(384, 384),
        70,
        Paint()..color = const Color(0xFF1E1A17),
      );
      canvas.drawCircle(
        const Offset(384, 384),
        70,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 12
          ..color = const Color(0xFFFAF8F5),
      );
      final checkPath = Path()
        ..moveTo(354, 386)
        ..lineTo(374, 406)
        ..lineTo(416, 362);
      canvas.drawPath(
        checkPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 18
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFFFAF8F5),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CafeMayraLogoPainter oldDelegate) =>
      oldDelegate.variant != variant;
}

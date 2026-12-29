import 'package:flutter/material.dart';

/// Maskot vektor resmi Cafe Mayra ("Mayra Fox" — rubah barista dengan celemek
/// espresso dan lencana cangkir uap "M"). Identik dengan file SVG
/// `cafe_mayra_fox_mascot.svg` sehingga tajam di ukuran berapa pun tanpa
/// dependensi paket SVG eksternal.
class CafeMayraFoxMascot extends StatelessWidget {
  const CafeMayraFoxMascot({
    super.key,
    this.size = 72,
    this.showMedallion = true,
  });

  final double size;
  final bool showMedallion;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Maskot Rubah Cafe Mayra',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _CafeMayraFoxMascotPainter(showMedallion: showMedallion),
        ),
      ),
    );
  }
}

class _CafeMayraFoxMascotPainter extends CustomPainter {
  const _CafeMayraFoxMascotPainter({required this.showMedallion});

  final bool showMedallion;

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / 512.0;
    final scaleY = size.height / 512.0;
    canvas.save();
    canvas.scale(scaleX, scaleY);

    const furRect = Rect.fromLTWH(100, 78, 340, 320);
    final furPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFD68247), Color(0xFFBA6E38)],
      ).createShader(furRect);

    final creamPaint = Paint()..color = const Color(0xFFFAF8F5);
    final espressoPaint = Paint()..color = const Color(0xFF2D1E16);

    if (showMedallion) {
      canvas.drawCircle(
        const Offset(256, 256),
        236,
        Paint()..color = const Color(0xFFF3EBE1),
      );
      canvas.drawCircle(
        const Offset(256, 256),
        236,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = const Color(0xFFE7DDD0),
      );
    }

    // 1. Fluffy tail peeking behind
    final tailPath = Path()
      ..moveTo(352, 372)
      ..cubicTo(424, 356, 446, 292, 420, 248)
      ..cubicTo(396, 276, 376, 286, 352, 316)
      ..close();
    canvas.drawPath(tailPath, furPaint);

    final tailTipPath = Path()
      ..moveTo(420, 248)
      ..cubicTo(436, 276, 432, 308, 408, 326)
      ..cubicTo(398, 302, 396, 280, 404, 262)
      ..close();
    canvas.drawPath(tailTipPath, creamPaint);

    // 2. Pointed fox ears
    final leftEar = Path()
      ..moveTo(126, 206)
      ..lineTo(104, 78)
      ..lineTo(214, 148)
      ..close();
    canvas.drawPath(leftEar, furPaint);
    canvas.drawPath(
      Path()
        ..moveTo(104, 78)
        ..lineTo(113, 130)
        ..lineTo(152, 108)
        ..close(),
      espressoPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(134, 186)
        ..lineTo(122, 114)
        ..lineTo(188, 154)
        ..close(),
      creamPaint,
    );

    final rightEar = Path()
      ..moveTo(386, 206)
      ..lineTo(408, 78)
      ..lineTo(298, 148)
      ..close();
    canvas.drawPath(rightEar, furPaint);
    canvas.drawPath(
      Path()
        ..moveTo(408, 78)
        ..lineTo(399, 130)
        ..lineTo(360, 108)
        ..close(),
      espressoPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(378, 186)
        ..lineTo(390, 114)
        ..lineTo(324, 154)
        ..close(),
      creamPaint,
    );

    // 3. Barista shirt & dark roast espresso apron
    final shirtPath = Path()
      ..moveTo(136, 456)
      ..cubicTo(144, 374, 192, 338, 256, 338)
      ..cubicTo(320, 338, 368, 374, 376, 456)
      ..close();
    canvas.drawPath(shirtPath, creamPaint);

    final apronPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF3A261C), Color(0xFF221610)],
      ).createShader(const Rect.fromLTWH(168, 354, 176, 108));
    final apronPath = Path()
      ..moveTo(168, 462)
      ..lineTo(182, 354)
      ..lineTo(330, 354)
      ..lineTo(344, 462)
      ..close();
    canvas.drawPath(apronPath, apronPaint);

    final strapPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF2D1E16);
    canvas.drawLine(const Offset(210, 354), const Offset(210, 326), strapPaint);
    canvas.drawLine(const Offset(302, 354), const Offset(302, 326), strapPaint);

    // Mini cup emblem on apron
    final miniCup = Path()
      ..moveTo(234, 402)
      ..lineTo(278, 402)
      ..lineTo(278, 418)
      ..cubicTo(278, 430, 268, 440, 256, 440)
      ..cubicTo(244, 440, 234, 430, 234, 418)
      ..close();
    canvas.drawPath(miniCup, creamPaint);

    // 4. Fox head & cream cheek tufts
    final headPath = Path()
      ..moveTo(114, 236)
      ..cubicTo(114, 162, 174, 126, 256, 126)
      ..cubicTo(338, 126, 398, 162, 398, 236)
      ..cubicTo(398, 294, 334, 342, 256, 348)
      ..cubicTo(178, 342, 114, 294, 114, 236)
      ..close();
    canvas.drawPath(headPath, furPaint);

    final leftCheek = Path()
      ..moveTo(116, 244)
      ..cubicTo(146, 232, 198, 248, 256, 346)
      ..cubicTo(176, 340, 120, 296, 116, 244)
      ..close();
    canvas.drawPath(leftCheek, creamPaint);

    final rightCheek = Path()
      ..moveTo(396, 244)
      ..cubicTo(366, 232, 314, 248, 256, 346)
      ..cubicTo(336, 340, 392, 296, 396, 244)
      ..close();
    canvas.drawPath(rightCheek, creamPaint);

    // 5. Eyes, blush, nose, and smile
    canvas.drawCircle(const Offset(196, 226), 13, espressoPaint);
    canvas.drawCircle(const Offset(192, 222), 4, creamPaint);
    canvas.drawCircle(const Offset(316, 226), 13, espressoPaint);
    canvas.drawCircle(const Offset(312, 222), 4, creamPaint);

    final blushPaint = Paint()..color = const Color(0x8CE7A97E);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(166, 256), width: 28, height: 16),
      blushPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(346, 256), width: 28, height: 16),
      blushPaint,
    );

    final nosePath = Path()
      ..moveTo(242, 296)
      ..quadraticBezierTo(256, 288, 270, 296)
      ..quadraticBezierTo(256, 314, 242, 296)
      ..close();
    canvas.drawPath(nosePath, espressoPaint);

    final smilePath = Path()
      ..moveTo(238, 318)
      ..quadraticBezierTo(256, 330, 274, 318);
    canvas.drawPath(
      smilePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF2D1E16),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CafeMayraFoxMascotPainter oldDelegate) =>
      oldDelegate.showMedallion != showMedallion;
}

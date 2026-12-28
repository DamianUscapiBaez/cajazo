// Cajito, el personaje de Cajazo: una caja con el toldo de la tienda.
import 'package:flutter/material.dart';

enum CajitoMood { hello, pointing, happy }

class Cajito extends StatelessWidget {
  final double width;
  final CajitoMood mood;
  const Cajito({super.key, this.width = 120, this.mood = CajitoMood.hello});

  @override
  Widget build(BuildContext context) => Semantics(label: 'Cajito', image: true,
    child: CustomPaint(size: Size(width, width * 130 / 120), painter: _CajitoPainter(mood)));
}

class _CajitoPainter extends CustomPainter {
  final CajitoMood mood;
  const _CajitoPainter(this.mood);
  // Sus colores no cambian de noche: es un dibujo, no parte del tema.
  static const _ink = Color(0xff06263f), _sky = Color(0xff3db9ff);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120);
    Paint pen(double width, [Color color = _ink]) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    Paint fill(Color color) => Paint()..color = color;
    Path arc(double x, double y, double cx, double cy, double ex, double ey) =>
        Path()..moveTo(x, y)..quadraticBezierTo(cx, cy, ex, ey);

    final limb = pen(5);
    canvas.drawPath(Path()..moveTo(46, 108)..lineTo(46, 121)..lineTo(39, 121), limb);
    canvas.drawPath(Path()..moveTo(74, 108)..lineTo(74, 121)..lineTo(81, 121), limb);
    canvas.drawPath(mood == CajitoMood.hello ? arc(24, 76, 12, 82, 12, 93)
        : arc(24, 74, 8, 66, mood == CajitoMood.happy ? 9 : 4, mood == CajitoMood.happy ? 50 : 54), limb);
    canvas.drawPath(mood == CajitoMood.pointing ? arc(96, 76, 108, 82, 108, 93)
        : arc(96, 74, 112, mood == CajitoMood.happy ? 66 : 68, 111, 50), limb);

    final body = RRect.fromLTRBR(24, 36, 96, 109, const Radius.circular(11));
    canvas.drawRRect(body, fill(Colors.white));
    canvas.drawRRect(body, limb);
    canvas.drawRRect(RRect.fromLTRBAndCorners(40, 88, 80, 106.5,
      bottomLeft: const Radius.circular(8), bottomRight: const Radius.circular(8)), fill(_sky));
    canvas.drawLine(const Offset(53, 96), const Offset(67, 96), pen(4));

    const cloth = [_sky, Colors.white, _ink, Colors.white, _sky, Colors.white];
    for (var i = 0; i < cloth.length; i++) {
      final strip = RRect.fromLTRBAndCorners(18 + i * 14, 20, 32 + i * 14, 49,
        bottomLeft: const Radius.circular(7), bottomRight: const Radius.circular(7));
      canvas.drawRRect(strip, fill(cloth[i]));
      canvas.drawRRect(strip, pen(3));
    }
    canvas.drawLine(const Offset(17, 20), const Offset(103, 20), limb);

    if (mood == CajitoMood.happy) {
      canvas.drawPath(arc(42, 64, 47, 57, 52, 64), pen(4));
      canvas.drawPath(arc(68, 64, 73, 57, 78, 64), pen(4));
      canvas.drawPath(Path()..moveTo(50, 71)..lineTo(70, 71)
        ..arcToPoint(const Offset(50, 71), radius: const Radius.circular(10))..close(), fill(_ink));
    } else {
      for (final x in [47.0, 73.0]) {
        canvas.drawOval(Rect.fromCenter(center: Offset(x, 62), width: 8, height: 11), fill(_ink));
      }
      canvas.drawPath(arc(51, 73, 60, 81, 69, 73), pen(4));
    }
  }

  @override
  bool shouldRepaint(_CajitoPainter old) => old.mood != mood;
}

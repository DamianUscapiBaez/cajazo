// Cajita, el personaje de la aplicación: una caja con el toldo de la tienda.
import 'package:flutter/material.dart';

enum CajitaMood { hello, pointing, happy }

class Cajita extends StatelessWidget {
  final double width;
  final CajitaMood mood;

  /// Giro del brazo que saluda, en radianes.
  final double wave;
  const Cajita({super.key, this.width = 120, this.mood = CajitaMood.hello, this.wave = 0});

  @override
  Widget build(BuildContext context) => Semantics(label: 'Cajita', image: true,
    child: CustomPaint(size: Size(width, width * 130 / 120), painter: _CajitaPainter(mood, wave)));
}

class _CajitaPainter extends CustomPainter {
  final CajitaMood mood;
  final double wave;
  const _CajitaPainter(this.mood, this.wave);
  // Sus colores no cambian de noche: es un dibujo, no parte del tema.
  static const _ink = Color(0xff06263f), _coral = Color(0xffff8f86),
      _cheek = Color(0xffffb3b8);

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
    canvas.drawPath(mood == CajitaMood.hello ? arc(24, 76, 12, 82, 12, 93)
        : arc(24, 74, 8, 66, mood == CajitaMood.happy ? 9 : 4, mood == CajitaMood.happy ? 50 : 54), limb);
    canvas.save();
    canvas.translate(96, 74);
    canvas.rotate(wave);
    canvas.translate(-96, -74);
    canvas.drawPath(mood == CajitaMood.pointing ? arc(96, 76, 108, 82, 108, 93)
        : arc(96, 74, 112, mood == CajitaMood.happy ? 66 : 68, 111, 50), limb);
    canvas.restore();

    final body = RRect.fromLTRBR(24, 36, 96, 109, const Radius.circular(11));
    canvas.drawRRect(body, fill(Colors.white));
    canvas.drawRRect(body, limb);
    const cloth = [_ink, Colors.white, _ink, Colors.white, _ink];
    for (var i = 0; i < cloth.length; i++) {
      final strip = RRect.fromLTRBAndCorners(17.5 + i * 17, 20, 34.5 + i * 17, 50,
        bottomLeft: const Radius.circular(8.5), bottomRight: const Radius.circular(8.5));
      canvas.drawRRect(strip, fill(cloth[i]));
      canvas.drawRRect(strip, pen(3));
    }
    canvas.drawLine(const Offset(17, 20), const Offset(103, 20), limb);

    // El lazo, sobre el toldo.
    canvas.save();
    canvas.translate(91, 17);
    canvas.rotate(.17);
    canvas.scale(1.2);
    for (final side in [-1.0, 1.0]) {
      final loop = Path()..moveTo(0, 0)
        ..cubicTo(side * 8, -11, side * 18, -9, side * 16, 0)
        ..cubicTo(side * 14, 9, side * 6, 10, 0, 0)..close();
      canvas.drawPath(loop, fill(_coral));
      canvas.drawPath(loop, pen(3.2));
    }
    canvas.drawCircle(Offset.zero, 4.2, fill(_coral));
    canvas.drawCircle(Offset.zero, 4.2, pen(3.2));
    canvas.restore();

    canvas.translate(0, 7);
    // Las pestañas, hacia afuera de cada ojo.
    final eye = mood == CajitaMood.happy ? 62.0 : 58.0;
    for (final (x, side) in [(47.0, -1.0), (73.0, 1.0)]) {
      canvas.drawPath(arc(x + side * 3.5, eye + 1.5, x + side * 9, eye + 1.5, x + side * 11, eye - 3.5), pen(2.7));
      canvas.drawPath(arc(x + side * 4.5, eye + 5, x + side * 9, eye + 5.8, x + side * 12, eye + 3), pen(2.7));
      canvas.drawOval(Rect.fromCenter(center: Offset(x + side * 9.5, 75.5), width: 11, height: 7.2), fill(_cheek));
    }

    if (mood == CajitaMood.happy) {
      canvas.drawPath(arc(42, 64, 47, 57, 52, 64), pen(4));
      canvas.drawPath(arc(68, 64, 73, 57, 78, 64), pen(4));
      canvas.drawPath(Path()..moveTo(50, 71)..lineTo(70, 71)
        ..arcToPoint(const Offset(50, 71), radius: const Radius.circular(10))..close(), fill(_ink));
    } else {
      for (final x in [47.0, 73.0]) {
        canvas.drawOval(Rect.fromCenter(center: Offset(x, 62), width: 11, height: 14.6), fill(_ink));
        canvas.drawCircle(Offset(x + 1.6, 59), 1.9, fill(Colors.white));
      }
      // La boca abierta, con la lengua: la misma del ícono.
      final mouth = Path()..moveTo(49, 74)..lineTo(71, 74)
        ..arcToPoint(const Offset(49, 74), radius: const Radius.circular(11))..close();
      canvas.drawPath(mouth, fill(_ink));
      canvas.drawPath(mouth, pen(3));
      canvas.drawOval(Rect.fromCenter(center: const Offset(60, 81), width: 11, height: 5.6), fill(_coral));
    }
  }

  @override
  bool shouldRepaint(_CajitaPainter old) => old.mood != mood || old.wave != wave;
}

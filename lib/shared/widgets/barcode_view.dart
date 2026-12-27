// Código de barras dibujado en pantalla: siempre negro sobre blanco, para que
// un lector pueda leerlo también en modo oscuro.
import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';

class BarcodeView extends StatelessWidget {
  final String code;
  final double height;
  final bool large;
  const BarcodeView(this.code, {super.key, this.height = 48, this.large = false});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Código de barras $code',
    child: ExcludeSemantics(child: Container(
      padding: EdgeInsets.fromLTRB(large ? 20 : 12, large ? 20 : 10, large ? 20 : 12, large ? 12 : 6),
      decoration: BoxDecoration(color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(height: height, width: double.infinity,
          child: RepaintBoundary(child: CustomPaint(painter: _Bars(code)))),
        SizedBox(height: large ? 10 : 4),
        Text(code, maxLines: 1, overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center, style: TextStyle(color: Colors.black,
            fontSize: large ? 20 : 13, letterSpacing: large ? 2 : 1)),
      ]))));
}

class _Bars extends CustomPainter {
  final String code;
  const _Bars(this.code);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final ink = Paint()..color = Colors.black..isAntiAlias = false;
    try {
      // El mismo formato de las etiquetas impresas.
      for (final part in Barcode.code128().make(code, width: size.width, height: size.height)) {
        if (part is BarcodeBar && part.black) {
          canvas.drawRect(Rect.fromLTWH(part.left, part.top, part.width, part.height), ink);
        }
      }
    } on BarcodeException {
      // Un código con letras especiales no se puede dibujar; el texto queda visible.
    }
  }

  @override
  bool shouldRepaint(_Bars old) => old.code != code;
}

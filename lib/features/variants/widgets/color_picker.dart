// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
// Selector HSV ligero, sin librerías externas. Controlado desde el modal.
import 'package:flutter/material.dart';

class VariantColorPicker extends StatelessWidget {
  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;
  const VariantColorPicker({
    super.key,
    required this.hsv,
    required this.onChanged,
  });
  // Selector HSV: tocar o arrastrar sobre el plano de saturación y brillo.
  Widget _colorPlane() => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      const height = 160.0;
      void pick(Offset point) => onChanged(
        hsv
            .withSaturation((point.dx / width).clamp(0.0, 1.0).toDouble())
            .withValue((1 - point.dy / height).clamp(0.0, 1.0).toDouble()),
      );
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => pick(d.localPosition),
        onPanStart: (d) => pick(d.localPosition),
        onPanUpdate: (d) => pick(d.localPosition),
        child: SizedBox(
          height: height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white,
                          HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
                        ],
                      ),
                    ),
                  ),
                ),
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: (hsv.saturation * width - 9)
                      .clamp(0.0, width > 18 ? width - 18 : 0.0)
                      .toDouble(),
                  top: ((1 - hsv.value) * height - 9)
                      .clamp(0.0, height - 18)
                      .toDouble(),
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: hsv.toColor(),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: const [
                        BoxShadow(color: Colors.black38, blurRadius: 3),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _hueBar() => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      void pick(Offset point) => onChanged(
        hsv.withHue((point.dx / width * 359.99).clamp(0.0, 359.99).toDouble()),
      );
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => pick(d.localPosition),
        onHorizontalDragStart: (d) => pick(d.localPosition),
        onHorizontalDragUpdate: (d) => pick(d.localPosition),
        child: SizedBox(
          height: 32,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: 14,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFFFF0000),
                      Color(0xFFFFFF00),
                      Color(0xFF00FF00),
                      Color(0xFF00FFFF),
                      Color(0xFF0000FF),
                      Color(0xFFFF00FF),
                      Color(0xFFFF0000),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: (hsv.hue / 360 * width - 10)
                    .clamp(0.0, width > 20 ? width - 20 : 0.0)
                    .toDouble(),
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: const [
                      BoxShadow(color: Colors.black38, blurRadius: 4),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) =>
      Column(children: [_colorPlane(), const SizedBox(height: 8), _hueBar()]);
}

// Componentes de identidad Cajazo. Sin dependencias ni acceso a datos.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';

enum IconTone { primary, aqua, violet, amber, danger }

/// Colores semánticos adecuados al tema; los iconos conservan un mismo lenguaje.
class ToneIcon extends StatelessWidget {
  const ToneIcon(this.icon, {super.key, this.tone = IconTone.primary, this.size = 42,
    this.solid = false});
  final IconData icon;
  final IconTone tone;
  final double size;

  /// Relleno con el color completo: solo para lo más importante de la pantalla.
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = switch (tone) {
      // Un solo color de marca; ámbar y rojo quedan para avisos y peligro.
      IconTone.primary || IconTone.aqua || IconTone.violet => cs.primary,
      IconTone.amber => dark ? statusWarning.$2 : statusWarning.$1,
      IconTone.danger => cs.error,
    };
    final brand = tone != IconTone.amber && tone != IconTone.danger;
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(
        color: solid ? (brand ? cs.primaryFixed : ink) : ink.withValues(alpha: dark ? .20 : .11),
        borderRadius: BorderRadius.circular(size * .26),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size * .54,
        color: !solid ? ink : brand ? cs.onPrimaryFixed : dark ? cs.onPrimary : Colors.white),
    );
  }
}

/// Marca del producto: una caja bajo su toldo.
class CajazoMark extends StatelessWidget {
  const CajazoMark({super.key, this.size = 40, this.onBar = false});
  final double size;

  /// Versión oscura para usar sobre la barra de color.
  final bool onBar;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .28),
        color: onBar ? identityInk : identitySky,
      ),
      child: CustomPaint(painter: _MarkPainter(onBar ? identitySky : identityInk)),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  final Color ink;
  const _MarkPainter(this.ink);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 64, size.height / 64);
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.6
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(Path()..moveTo(16.5, 34)..lineTo(16.5, 47.5)
      ..arcToPoint(const Offset(19.5, 50.5), radius: const Radius.circular(3), clockwise: false)
      ..lineTo(44.5, 50.5)
      ..arcToPoint(const Offset(47.5, 47.5), radius: const Radius.circular(3), clockwise: false)
      ..lineTo(47.5, 34), stroke);
    canvas.drawLine(const Offset(27, 42.5), const Offset(37, 42.5), stroke);
    for (var i = 0; i < 5; i++) {
      canvas.drawRRect(RRect.fromRectAndCorners(Rect.fromLTWH(12 + i * 8, 15, 8, 16),
        bottomLeft: const Radius.circular(4), bottomRight: const Radius.circular(4)),
        Paint()..color = i.isEven ? ink : Colors.white);
    }
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _MarkPainter oldDelegate) => oldDelegate.ink != ink;
}

/// Encabezado con icono y texto, flexible incluso con tipografía ampliada.
class CajazoIntro extends StatelessWidget {
  const CajazoIntro({super.key, required this.icon, required this.title, required this.detail,
    this.tone = IconTone.primary});
  final IconData icon;
  final String title, detail;
  final IconTone tone;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      ToneIcon(icon, size: 46, tone: tone),
      const SizedBox(width: 12),
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(detail, style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      )),
    ],
  );
}

/// Estado vacío único: explica qué falta y, si corresponde, ofrece la acción.
class CajazoEmpty extends StatelessWidget {
  const CajazoEmpty({super.key, required this.icon, required this.title, this.detail, this.action});
  final IconData icon;
  final String title;
  final String? detail;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ToneIcon(icon, size: 56),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
          if (detail != null) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Text(detail!, textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      ),
    );
  }
}

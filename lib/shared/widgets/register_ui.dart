// Piezas propias de Cajazo: el visor de la caja, la boleta y la tecla de cobrar.
import 'dart:math';

import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';

/// Importe que corre hasta su nuevo valor, como el visor de una registradora.
class RunningMoney extends StatelessWidget {
  final num cents;
  final TextStyle style;
  const RunningMoney(this.cents, {super.key, required this.style});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(end: cents.toDouble()),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero : const Duration(milliseconds: 260),
    curve: Curves.easeOutCubic,
    builder: (_, value, _) => Text(money(value.round()), maxLines: 1,
      semanticsLabel: money(cents), style: style),
  );
}

/// Visor oscuro con el importe principal.
class RegisterDisplay extends StatelessWidget {
  final String label;
  final num cents;
  const RegisterDisplay({super.key, required this.label, required this.cents});

  @override
  Widget build(BuildContext context) {
    final c = RegisterColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(color: c.ink,
        borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Row(children: [
        Text(label, style: TextStyle(color: c.muted)),
        const SizedBox(width: 12),
        Expanded(child: FittedBox(
          fit: BoxFit.scaleDown, alignment: Alignment.centerRight,
          child: RunningMoney(cents, style: displayType(36, color: c.onInk, height: 1.2)),
        )),
      ]),
    );
  }
}

/// Se encoge apenas al tocar. Responde al dedo sin retrasar la acción.
class PressScale extends StatefulWidget {
  final Widget child;
  const PressScale({super.key, required this.child});
  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool down = false, over = false;
  void press(bool value) { if (mounted && down != value) setState(() => down = value); }
  void hover(bool value) { if (mounted && over != value) setState(() => over = value); }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => hover(true),
    onExit: (_) => hover(false),
    child: Listener(
      onPointerDown: (_) => press(true),
      onPointerUp: (_) => press(false),
      onPointerCancel: (_) => press(false),
      child: AnimatedScale(
        scale: MediaQuery.disableAnimationsOf(context) ? 1 : down ? .96 : over ? 1.02 : 1,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    ),
  );
}

/// Aparición escalonada de las primeras fichas de una lista. Las demás salen
/// directas: así deslizar mil productos no gasta de más.
class Appear extends StatelessWidget {
  final int index;
  final Widget child;
  const Appear({super.key, this.index = 0, required this.child});

  @override
  Widget build(BuildContext context) {
    if (index >= 10 || MediaQuery.disableAnimationsOf(context)) return child;
    final wait = index * 10, total = wait + 130;
    // Solo crece un poco: la ficha se ve y se puede tocar desde el primer instante.
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: .95, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(wait / total, 1, curve: Curves.easeOutCubic),
      builder: (_, t, child) => Transform.scale(scale: t, child: child),
      child: child,
    );
  }
}

/// Un latido cuando [value] sube: confirma que algo entró al carrito.
class Pulse extends StatefulWidget {
  final num value;
  final Widget child;
  final double strength;
  const Pulse({super.key, required this.value, required this.child, this.strength = .05});
  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final controller = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 320), value: 1);

  @override
  void didUpdateWidget(Pulse old) {
    super.didUpdateWidget(old);
    if (widget.value > old.value && !MediaQuery.disableAnimationsOf(context)) {
      controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (_, child) => Transform.scale(
      scale: 1 + widget.strength * sin(controller.value * pi), child: child),
    child: widget.child,
  );
}

/// La foto del producto vuela desde su ficha hasta el carrito.
void flyToCart(BuildContext context, {required Rect from, required GlobalKey target,
  required Widget child}) {
  if (MediaQuery.disableAnimationsOf(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  // Con el primer producto la barra del carrito recién existe tras este cuadro.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final box = target.currentContext?.findRenderObject();
    if (!overlay.mounted || box is! RenderBox || !box.hasSize) return;
    final area = box.localToGlobal(Offset.zero) & box.size;
    // Barra del celular: hacia la bolsa. Panel de escritorio: hacia la boleta.
    final end = area.height < 200
        ? Offset(area.left + 28, area.center.dy) : Offset(area.center.dx, area.top + 100);
    late final OverlayEntry entry;
    entry = OverlayEntry(builder: (_) => TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 460),
      curve: Curves.easeInOutCubic,
      onEnd: () { if (entry.mounted) entry.remove(); },
      builder: (_, t, child) {
        final size = 84 - 52 * t;
        final spot = Offset.lerp(from.center, end, t)! - Offset(0, 70 * sin(t * pi));
        return Positioned(
          left: spot.dx - size / 2, top: spot.dy - size / 2, width: size, height: size,
          child: IgnorePointer(child: Opacity(
            opacity: t < .8 ? 1 : ((1 - t) / .2).clamp(0.0, 1.0).toDouble(), child: child)),
        );
      },
      child: ClipRRect(borderRadius: BorderRadius.circular(AppRadius.md), child: child),
    ));
    overlay.insert(entry);
  });
  WidgetsBinding.instance.ensureVisualUpdate();
}

/// Entrada breve de cada pantalla: aparece y sube unos píxeles.
class PageEnter extends StatelessWidget {
  final Widget child;
  const PageEnter({super.key, required this.child});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0, end: 1),
    duration: const Duration(milliseconds: 130),
    curve: Curves.easeOutCubic,
    // Sin desvanecer: el contenido está a la vista desde el primer cuadro.
    builder: (_, t, child) =>
        Transform.translate(offset: Offset(0, (1 - t) * 8), child: child),
    child: RepaintBoundary(child: child),
  );
}

/// Tecla amarilla de la registradora: baja al presionarla. Solo para cobrar.
class ChargeButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  const ChargeButton({super.key, required this.label, this.icon, required this.onPressed});
  @override
  State<ChargeButton> createState() => _ChargeButtonState();
}

class _ChargeButtonState extends State<ChargeButton> {
  bool down = false;
  void press(bool value) { if (mounted && down != value) setState(() => down = value); }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final cs = Theme.of(context).colorScheme;
    final text = Text(widget.label, textAlign: TextAlign.center);
    final style = FilledButton.styleFrom(
      backgroundColor: keyYellow,
      foregroundColor: keyInk,
      disabledBackgroundColor: cs.surfaceContainerHighest,
      disabledForegroundColor: cs.onSurfaceVariant,
      minimumSize: const Size.fromHeight(52),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: displayType(18, height: 1.2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
    );
    final sunk = enabled && down;
    // El canto inferior le da cuerpo de tecla; la altura total no cambia.
    return Listener(
      onPointerDown: (_) => press(true),
      onPointerUp: (_) => press(false),
      onPointerCancel: (_) => press(false),
      child: AnimatedContainer(
        duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 80),
        margin: EdgeInsets.only(top: sunk ? 3 : 0),
        padding: EdgeInsets.only(bottom: !enabled ? 0 : sunk ? 1 : 4),
        decoration: BoxDecoration(
          color: enabled ? keyEdge : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.md + 1),
        ),
        child: widget.icon == null
            ? FilledButton(style: style, onPressed: widget.onPressed, child: text)
            : FilledButton.icon(style: style, onPressed: widget.onPressed,
                icon: Icon(widget.icon, size: 22), label: text),
      ),
    );
  }
}

/// Barra fija que abre el pedido en celular y en el catálogo público.
class CartBar extends StatelessWidget {
  final String label;
  final num cents;
  final VoidCallback onTap;
  const CartBar({super.key, required this.label, required this.cents, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = RegisterColors.of(context);
    return Material(
      color: c.ink,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(children: [
            Icon(Icons.shopping_bag_outlined, size: 22, color: c.onInk),
            const SizedBox(width: 10),
            Expanded(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.onInk, fontWeight: FontWeight.w700))),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              decoration: const ShapeDecoration(color: keyYellow,
                shape: KeyShape(edge: keyEdge)),
              child: RunningMoney(cents, style: displayType(17, color: keyInk, height: 1.2)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Boleta: papel con el borde inferior cortado.
class TicketCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const TicketCard({super.key, required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 24)});

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: const _TicketClipper(),
    child: Material(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class _TicketClipper extends CustomClipper<Path> {
  const _TicketClipper();
  @override
  Path getClip(Size size) {
    const depth = 7.0, radius = Radius.circular(AppRadius.md);
    final teeth = (size.width / 14).round().clamp(1, 400);
    final step = size.width / teeth;
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, AppRadius.md)
      ..arcToPoint(const Offset(AppRadius.md, 0), radius: radius)
      ..lineTo(size.width - AppRadius.md, 0)
      ..arcToPoint(Offset(size.width, AppRadius.md), radius: radius)
      ..lineTo(size.width, size.height);
    for (var i = teeth; i > 0; i--) {
      path
        ..lineTo(step * (i - .5), size.height - depth)
        ..lineTo(step * (i - 1), size.height);
    }
    return path..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Línea de corte de la boleta.
class TicketDivider extends StatelessWidget {
  const TicketDivider({super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 21,
    width: double.infinity,
    child: CustomPaint(painter: _DashPainter(Theme.of(context).colorScheme.outlineVariant)),
  );
}

class _DashPainter extends CustomPainter {
  final Color color;
  const _DashPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6;
    final y = size.height / 2;
    for (var x = 0.0; x < size.width; x += 10) {
      canvas.drawLine(Offset(x, y), Offset((x + 5).clamp(0.0, size.width).toDouble(), y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter oldDelegate) => oldDelegate.color != color;
}

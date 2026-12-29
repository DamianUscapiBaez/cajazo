// Recorrido de Cajita por la aplicación real: abre cada sección, ilumina el
// botón del que habla y lo explica en una frase. No toca ningún dato.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/widgets/cajito.dart';

/// Sale una vez por negocio, y nunca a quien ya venía trabajando.
bool needsTour(Shop shop) => shop.data['tutorialSeen'] != true &&
    shop.rows('sales').isEmpty && shop.rows('products').isEmpty;

class TourStop {
  /// Sección que se abre, según [menu].
  final int page;

  /// Texto o tooltip del botón que se ilumina. Si no está a la vista, se
  /// explica la pantalla completa.
  final String? target;
  final String title, text;
  const TourStop(this.page, this.title, this.text, {this.target});
}

const tourStops = [
  TourStop(1, 'Hola, soy Cajita', 'Te muestro cómo funciona. Es rápido.'),
  TourStop(1, 'Punto de venta', 'Aquí vendes. Toca un producto y luego Cobrar.'),
  TourStop(1, 'Escanear', 'Apunta al código de barras y se agrega solo.', target: 'Escanear'),
  TourStop(3, 'Inventario', 'Aquí agregas tus productos y ves cuánto te queda de cada uno.', target: 'Nuevo producto'),
  TourStop(8, 'Caja', 'Ábrela al empezar el día y ciérrala al terminar.', target: 'Abrir caja'),
  TourStop(22, 'Historial de ventas', 'Todo lo que vendiste queda guardado aquí.'),
  TourStop(16, 'Por cobrar', 'Si vendes fiado, aquí ves quién te debe y cuánto.'),
  TourStop(11, 'Reportes', 'Mira cuánto ganaste y qué se vende más.'),
  TourStop(12, 'Catálogo', 'Manda tus productos y precios por WhatsApp.'),
  TourStop(1, 'Menú', 'Aquí están las demás secciones, como Clientes y Categorías.', target: 'Menú'),
  TourStop(13, 'Ajustes', 'Tu negocio, Yape, la impresora y tu copia de seguridad.'),
  TourStop(13, 'Aprende más', 'Lotes, variantes, kardex y fiado: te los explico con ejemplos.', target: 'Aprende con Cajita'),
  TourStop(3, 'Listo', 'Empieza agregando tu primer producto.', target: 'Nuevo producto'),
];

class CajitoTour extends StatefulWidget {
  final int index;

  /// Donde se busca el botón que se ilumina.
  final GlobalKey app;

  /// Días de prueba que quedan, para la bienvenida.
  final int? trialDays;
  final ValueChanged<int> onMove;
  final VoidCallback onClose, onFirstProduct;
  const CajitoTour({super.key, required this.index, required this.app, this.trialDays,
    required this.onMove, required this.onClose, required this.onFirstProduct});
  @override
  State<CajitoTour> createState() => _CajitoTourState();
}

class _CajitoTourState extends State<CajitoTour> with SingleTickerProviderStateMixin {
  Rect? spot;
  // La pantalla nueva entra con una animación corta: se busca hasta que se asienta.
  late final AnimationController _look = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 500))..addListener(_find)..addStatusListener((_) => _find());

  TourStop get stop => tourStops[widget.index];

  @override
  void initState() {
    super.initState();
    _look.forward();
  }

  @override
  void didUpdateWidget(CajitoTour old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      spot = null;
      _look.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _look.dispose();
    super.dispose();
  }

  void _find() {
    final found = stop.target == null ? null : _locate(stop.target!);
    if (mounted && found != spot) setState(() => spot = found);
  }

  Rect? _locate(String name) {
    final root = widget.app.currentContext;
    final origin = context.findRenderObject();
    if (root == null || origin is! RenderBox || !origin.hasSize) return null;
    Element? button, loose;
    void visit(Element e) {
      if (button != null) return;
      final w = e.widget;
      if (w is Text && w.data == name || w is Tooltip && w.message == name) {
        loose ??= e;
        // Del texto se sube al botón que lo contiene. Un título suelto no cuenta.
        e.visitAncestorElements((up) {
          final w = up.widget;
          if (up == root || w is Scaffold) return false;
          if (w is! ButtonStyleButton && w is! FloatingActionButton && w is! InkResponse) return true;
          button = up;
          return w is InkResponse; // Un botón grande envuelve a su propio InkWell.
        });
        if (button != null) return;
      }
      e.debugVisitOnstageChildren(visit);
    }
    (root as Element).visitChildren(visit);
    final box = (button ?? loose)?.renderObject;
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final rect = box.localToGlobal(Offset.zero, ancestor: origin) & box.size;
    final screen = Offset.zero & origin.size;
    return screen.contains(rect.topLeft) && screen.contains(rect.bottomRight) ? rect.inflate(6) : null;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, ink = cs.onPrimaryFixed;
    final last = widget.index == tourStops.length - 1, first = widget.index == 0;
    final safe = MediaQuery.paddingOf(context);
    final size = MediaQuery.sizeOf(context);
    // La tarjeta se pega al botón señalado, por el lado con más espacio.
    final target = spot;
    final above = target != null && target.center.dy > size.height * .5;
    final still = MediaQuery.disableAnimationsOf(context);
    final words = Column(key: ValueKey(widget.index), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(stop.title, style: displayType(26, color: ink, height: 1.1)),
      const SizedBox(height: 8),
      Text(stop.text, style: TextStyle(fontSize: 17, height: 1.4, color: ink)),
      if (first && widget.trialDays != null) Padding(padding: const EdgeInsets.only(top: 14), child: Row(children: [
        Icon(Icons.event_available_outlined, size: 22, color: ink),
        const SizedBox(width: 10),
        Expanded(child: Text(widget.trialDays == 1 ? 'Te queda 1 día gratis' : 'Tienes ${widget.trialDays} días gratis',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ink))),
      ])),
    ]);
    final card = Material(color: Colors.white, elevation: 6, shadowColor: ink,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: Padding(padding: const EdgeInsets.fromLTRB(22, 12, 14, 14), child: Column(
        mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(first ? '' : '${widget.index} de ${tourStops.length - 1}',
            style: TextStyle(fontSize: 14, color: ink.withValues(alpha: .75)))),
          IconButton(tooltip: 'Cerrar recorrido', color: ink, onPressed: widget.onClose,
            icon: const Icon(Icons.close)),
        ]),
        Padding(padding: const EdgeInsets.only(right: 8), child: Semantics(liveRegion: true,
          child: AnimatedSize(duration: Duration(milliseconds: still ? 0 : 200), alignment: Alignment.topCenter,
            curve: Curves.easeOutCubic, child: AnimatedSwitcher(
              duration: Duration(milliseconds: still ? 0 : 200),
              layoutBuilder: (now, _) => now ?? const SizedBox(), child: words)))),
        const SizedBox(height: 18),
        Padding(padding: const EdgeInsets.only(right: 8), child: Row(children: [
          TextButton(style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(64, 50)),
            onPressed: first || last ? widget.onClose : () => widget.onMove(widget.index - 1),
            child: Text(first ? 'Ahora no' : last ? 'Cerrar' : 'Atrás')),
          const SizedBox(width: 10),
          Expanded(child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ink, foregroundColor: Colors.white,
              minimumSize: const Size(0, 52), textStyle: displayType(17, height: 1.2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md))),
            onPressed: last ? widget.onFirstProduct : () => widget.onMove(widget.index + 1),
            child: Text(first ? 'Empezar' : last ? 'Agregar producto' : 'Siguiente'))),
        ])),
      ])));
    return Material(type: MaterialType.transparency, child: Stack(children: [
      // Oscurece todo menos el botón señalado y evita toques a la pantalla de atrás.
      Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () {},
        child: TweenAnimationBuilder<double>(
          // El foco se cierra sobre el botón cada vez que cambia.
          key: ValueKey(spot), tween: Tween(begin: still ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic,
          builder: (_, focus, _) => CustomPaint(
            painter: Spotlight(spot, focus, whole: spot == null && !first))))),
      AnimatedPositioned(duration: Duration(milliseconds: still ? 0 : 260), curve: Curves.easeOutCubic,
        left: 16, right: 16,
        top: target != null && !above ? target.bottom + 12 : safe.top + 8,
        bottom: above ? size.height - target.top + 14 : safe.bottom + 16,
        child: AnimatedAlign(duration: Duration(milliseconds: still ? 0 : 260), curve: Curves.easeOutCubic,
          alignment: target != null && !above ? Alignment.topCenter
              : first ? Alignment.center : Alignment.bottomCenter,
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(child: Stack(children: [
              // Cajita se asoma por encima de la tarjeta.
              Positioned(left: 18, top: 0, child: Cajito(width: first ? 116 : 84,
                mood: first ? CajitoMood.hello : last ? CajitoMood.happy : CajitoMood.pointing)),
              Padding(padding: EdgeInsets.only(top: first ? 98 : 71), child: card),
            ]))))),
    ]));
  }
}

/// Oscurece la pantalla menos [spot]. Lo comparten el recorrido y las prácticas.
class Spotlight extends CustomPainter {
  final Rect? spot;

  /// Se explica toda la pantalla: queda visible, apenas atenuada.
  final bool whole;

  /// De 0 a 1: cuánto se cerró el foco sobre el botón.
  final double focus;
  const Spotlight(this.spot, this.focus, {required this.whole});

  @override
  void paint(Canvas canvas, Size size) {
    final shade = Paint()..color = const Color(0xff06263f).withValues(alpha: whole ? .28 : .68);
    final all = Path()..addRect(Offset.zero & size);
    final rect = spot;
    if (rect == null) {
      canvas.drawPath(all, shade);
      return;
    }
    final hole = RRect.fromRectAndRadius(rect.inflate(28 * (1 - focus)), const Radius.circular(18));
    canvas.drawPath(Path.combine(PathOperation.difference, all, Path()..addRRect(hole)), shade);
    canvas.drawRRect(hole, Paint()
      ..color = Colors.white.withValues(alpha: focus)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3);
  }

  @override
  bool shouldRepaint(covariant Spotlight old) => old.spot != spot || old.whole != whole || old.focus != focus;
}

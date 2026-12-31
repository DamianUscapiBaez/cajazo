// Práctica guiada: abre la aplicación real con un negocio inventado, ilumina el
// botón que toca y deja pasar el dedo solo ahí. Nada llega al negocio verdadero:
// los datos viven en memoria y se descartan al salir.
import 'package:pos_pro/app/app_features.dart';
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/app/widgets/cajita_tour.dart' show Spotlight;
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart' show Shop;
import 'package:pos_pro/features/learn/guides.dart';
import 'package:pos_pro/features/learn/lessons.dart';
import 'package:pos_pro/services/sounds/sounds.dart';
import 'package:pos_pro/shared/widgets/app_input.dart';
import 'package:pos_pro/shared/widgets/cajita.dart';

/// Construye la aplicación sobre el negocio de práctica.
typedef PracticeApp = Widget Function(Shop shop, VoidCallback redraw, Key key);

/// Va en el `builder` del MaterialApp, por encima del Navigator: así las hojas y
/// diálogos de la práctica quedan debajo de la guía y la app real no se toca.
class PracticeHost extends StatefulWidget {
  final Widget child;
  final PracticeApp app;
  const PracticeHost({super.key, required this.app, required this.child});

  static PracticeHostState? _open;

  /// Botón Atrás del celular: sale de la práctica, si hay una.
  static bool back() {
    final host = _open;
    host?._end(null);
    return host != null;
  }

  static PracticeHostState? of(BuildContext context) =>
      context.findAncestorStateOfType<PracticeHostState>();

  @override
  State<PracticeHost> createState() => PracticeHostState();
}

class PracticeHostState extends State<PracticeHost> {
  Lesson? _lesson;
  bool _canGo = true;
  Completer<int?>? _result;

  /// Devuelve la sección que la persona quiere abrir al terminar, o nulo.
  Future<int?> start(Lesson lesson, {bool canGo = true}) {
    _end(null);
    FocusManager.instance.primaryFocus?.unfocus();
    PracticeHost._open = this;
    setState(() { _lesson = lesson; _canGo = canGo; });
    return (_result = Completer<int?>()).future;
  }

  void _end(int? page) {
    if (_lesson == null) return;
    if (PracticeHost._open == this) PracticeHost._open = null;
    final result = _result;
    _result = null;
    if (mounted) setState(() => _lesson = null);
    result?.complete(page);
  }

  @override
  void dispose() {
    if (PracticeHost._open == this) PracticeHost._open = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lesson = _lesson;
    return Stack(fit: StackFit.expand, children: [
      // Oculta a los lectores de pantalla lo que queda detrás.
      ExcludeSemantics(excluding: lesson != null, child: widget.child),
      if (lesson != null) _Practice(key: ValueKey(lesson.id), lesson: lesson, canGo: _canGo, app: widget.app, onEnd: _end),
    ]);
  }
}

class _Practice extends StatefulWidget {
  final Lesson lesson;
  final bool canGo;
  final PracticeApp app;
  final ValueChanged<int?> onEnd;
  const _Practice({super.key, required this.lesson, required this.canGo,
    required this.app, required this.onEnd});
  @override
  State<_Practice> createState() => _PracticeState();
}

class _PracticeState extends State<_Practice> {
  late final Guide guide = guides[widget.lesson.id]!;
  late var shop = practiceShop(guide);
  var _app = GlobalKey();
  var _shell = GlobalKey<State<WorkspaceShell>>();
  var _messages = GlobalKey<ScaffoldMessengerState>();
  final _layer = GlobalKey();
  final bool _sounds = Sounds.enabled;
  late final Timer _clock;

  int index = 0;
  Rect? spot, _last;
  bool ready = false; // Se puede seguir: ya se escribió o ya se miró.
  bool lost = false, _busy = false, _placed = false;
  int _misses = 0, _turn = 0;
  Offset? _down;

  bool get done => index >= guide.steps.length;
  GuideStep get step => guide.steps[index];

  @override
  void initState() {
    super.initState();
    shop.data['soundsEnabled'] = _sounds;
    _clock = Timer.periodic(const Duration(milliseconds: 120), (_) => _look());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      (_shell.currentState as WorkspaceState?)?.go(guide.page);
      _enter(0);
    });
  }

  @override
  void dispose() {
    _turn++;
    _clock.cancel();
    Sounds.enabled = _sounds;
    super.dispose();
  }

  void _restart() {
    setState(() {
      shop = practiceShop(guide)..data['soundsEnabled'] = _sounds;
      _app = GlobalKey();
      _shell = GlobalKey();
      _messages = GlobalKey();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      (_shell.currentState as WorkspaceState?)?.go(guide.page);
      _enter(0);
    });
  }

  Future<void> _enter(int to) async {
    final turn = ++_turn;
    setState(() {
      index = to;
      spot = _last = null;
      ready = lost = _placed = false;
      _misses = 0;
      _busy = true;
    });
    if (done) return;
    // Un aviso flotante no debe tapar el botón que sigue.
    _messages.currentState?.clearSnackBars();
    final shell = _shell.currentState as WorkspaceState?;
    if (step.act case final act?) await shell?.save(() => act(shop));
    if (!mounted || turn != _turn) return;
    if (step.page case final page?) shell?.go(page);
    if (step.kind == GuideKind.fill) return _write(turn);
    setState(() {
      _busy = false;
      ready = step.kind == GuideKind.look;
    });
  }

  /// Sigue al botón mientras la pantalla se acomoda.
  void _look() {
    if (!mounted || done || _busy || lost) return;
    final target = step.target;
    if (target == null) return;
    final found = _find(target);
    if (found == null) {
      _last = null;
      if (spot != null) setState(() => spot = null);
      _misses++;
      if (_misses % 5 == 0 && _misses <= 40) _scrollOn();
      if (_misses > 45 && step.kind == GuideKind.tap) _missing();
      return;
    }
    if (!_placed) {
      _placed = true;
      unawaited(_reveal(found));
      return;
    }
    final rect = _rect(found);
    if (rect != null && rect == _last && rect != spot) setState(() => spot = rect);
    _last = rect;
  }

  /// El toque anterior no llegó: se repite. Si tampoco está, se empieza de nuevo.
  void _missing() {
    if (index > 0) {
      final before = guide.steps[index - 1];
      if (before.kind == GuideKind.tap && _find(before.target!) != null) {
        unawaited(_enter(index - 1));
        return;
      }
    }
    setState(() => lost = true);
  }

  Future<void> _reveal(Element e) async {
    if (Scrollable.maybeOf(e, axis: Axis.vertical) == null) return;
    await Scrollable.ensureVisible(e, alignment: .4,
      duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  /// Escribe el ejemplo letra por letra en los campos verdaderos.
  Future<void> _write(int turn) async {
    final still = MediaQuery.disableAnimationsOf(context);
    bool gone() => !mounted || turn != _turn;
    for (final entry in step.fill.entries) {
      Element? field;
      for (var i = 0; i < 40 && field == null; i++) {
        field = _find(entry.key, field: true);
        if (field != null) break;
        if (i % 5 == 4) _scrollOn();
        await Future<void>.delayed(const Duration(milliseconds: 120));
        if (gone()) return;
      }
      if (field == null) {
        setState(() => lost = true);
        return;
      }
      await _reveal(field);
      await Future<void>.delayed(const Duration(milliseconds: 160));
      if (gone()) return;
      final input = field.mounted ? _editable(field) : null;
      if (input == null) {
        setState(() => lost = true);
        return;
      }
      setState(() => spot = _rect(field!));
      final text = entry.value;
      for (var n = still ? text.length : 1; n <= text.length; n++) {
        if (!input.mounted) break;
        if (input.textEditingValue.text == text.substring(0, n)) continue;
        input.userUpdateTextEditingValue(TextEditingValue(text: text.substring(0, n),
          selection: TextSelection.collapsed(offset: n)), SelectionChangedCause.keyboard);
        await Future<void>.delayed(const Duration(milliseconds: 45));
        if (gone()) return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (gone()) return;
    }
    setState(() => ready = true);
  }

  // ── Búsqueda en la pantalla ────────────────────────────────────

  /// Botón, campo o texto con ese nombre, solo en la ventana de más arriba.
  Element? _find(String name, {bool field = false}) {
    final root = _app.currentContext;
    if (root == null) return null;
    final open = name.endsWith('*');
    final wanted = (open ? name.substring(0, name.length - 1) : name).toLowerCase();
    bool same(String? text) {
      final t = text?.toLowerCase();
      return t != null && (open ? t.startsWith(wanted) : t == wanted);
    }
    Element? found, loose;
    void visit(Element e) {
      if (found != null) return;
      final w = e.widget;
      final tip = w is Tooltip && same(w.message);
      if ((tip || w is Text && same(w.data)) && (ModalRoute.of(e)?.isCurrent ?? true)) {
        if (tip && !field) {
          found = e;
          return;
        }
        loose ??= e;
        e.visitAncestorElements((up) {
          final w = up.widget;
          if (up == root || w is Scaffold) return false;
          final match = field ? w is AppInput || w is TextField
              : w is ButtonStyleButton || w is FloatingActionButton || w is InkResponse;
          if (match) found = up;
          return !match;
        });
        if (found != null) return;
      }
      e.debugVisitOnstageChildren(visit);
    }
    (root as Element).visitChildren(visit);
    if (field || step.kind == GuideKind.tap) return found;
    return found ?? loose;
  }

  EditableTextState? _editable(Element field) {
    EditableTextState? input;
    void visit(Element e) {
      if (input != null) return;
      if (e is StatefulElement && e.state is EditableTextState) {
        input = e.state as EditableTextState;
        return;
      }
      e.visitChildren(visit);
    }
    visit(field);
    return input;
  }

  Rect? _rect(Element e) {
    final origin = _layer.currentContext?.findRenderObject();
    if (!e.mounted || origin is! RenderBox || !origin.hasSize) return null;
    RenderBox? box = e.renderObject is RenderBox ? e.renderObject as RenderBox : null;
    if (box == null || !box.attached || !box.hasSize) return null;
    // Un dato se muestra con su fila completa, no solo su etiqueta.
    if (e.widget is Text) {
      RenderObject? up = box.parent;
      while (up is RenderBox && up.hasSize && up.size.height <= 130) {
        if (up.size.width > box!.size.width) box = up;
        up = up.parent;
      }
    }
    final rect = box!.localToGlobal(Offset.zero, ancestor: origin) & box.size;
    final seen = rect.inflate(5).intersect(Offset.zero & origin.size);
    return seen.width > 12 && seen.height > 12 ? seen : null;
  }

  /// Baja la lista principal: lo que falta puede no estar dibujado todavía.
  void _scrollOn() {
    final root = _app.currentContext;
    if (root == null) return;
    ScrollPosition? main;
    void visit(Element e) {
      if (e is StatefulElement && e.state is ScrollableState) {
        final position = (e.state as ScrollableState).position;
        if (position.axis == Axis.vertical && position.hasContentDimensions &&
            position.maxScrollExtent > 0 && (ModalRoute.of(e)?.isCurrent ?? true) &&
            position.viewportDimension > (main?.viewportDimension ?? 0)) main = position;
      }
      e.debugVisitOnstageChildren(visit);
    }
    (root as Element).visitChildren(visit);
    final list = main;
    if (list == null) return;
    final end = list.pixels >= list.maxScrollExtent - 1;
    unawaited(list.animateTo(end ? 0 : (list.pixels + list.viewportDimension * .7).clamp(0, list.maxScrollExtent),
      duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic));
  }

  // ── Toques ─────────────────────────────────────────────────────

  Rect? get _hole => !done && !_busy && !lost && step.kind == GuideKind.tap ? spot : null;

  void _pressed(PointerDownEvent e) =>
      _down = _hole?.contains(e.localPosition) == true ? e.localPosition : null;

  Future<void> _released(PointerUpEvent e) async {
    final from = _down;
    _down = null;
    if (from == null || (e.localPosition - from).distance > kTouchSlop) return;
    final turn = _turn;
    setState(() => _busy = true); // Un segundo toque no debe repetir la acción.
    await Future<void>.delayed(const Duration(milliseconds: 380));
    if (mounted && turn == _turn) await _enter(index + 1);
  }

  /// Toca por la persona, con el mismo camino que un dedo.
  Future<void> _doIt() async {
    final hole = _hole, layer = _layer.currentContext?.findRenderObject();
    if (hole == null || layer is! RenderBox) return;
    final at = layer.localToGlobal(hole.center), view = View.of(context).viewId;
    const pointer = 90210;
    GestureBinding.instance.handlePointerEvent(PointerDownEvent(viewId: view, pointer: pointer, position: at));
    await Future<void>.delayed(const Duration(milliseconds: 90));
    GestureBinding.instance.handlePointerEvent(PointerUpEvent(viewId: view, pointer: pointer, position: at));
  }

  @override
  Widget build(BuildContext context) {
    final app = KeyedSubtree(key: _app, child: MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _messages,
      theme: Theme.of(context),
      builder: responsiveText,
      locale: Localizations.localeOf(context),
      supportedLocales: [Localizations.localeOf(context)],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // El botón Atrás sigue siendo de la aplicación real.
      onNavigationNotification: (_) => true,
      home: widget.app(shop, () { if (mounted) setState(() {}); }, _shell),
    ));
    final media = MediaQuery.of(context);
    // En la computadora se practica dentro de un celular.
    final framed = AppLayout.desk(context);
    final size = framed ? Size(420, (media.size.height - 48).clamp(480.0, 860.0)) : media.size;
    Widget body = Listener(onPointerDown: _pressed, onPointerUp: _released, onPointerCancel: (_) => _down = null,
      child: Stack(key: _layer, fit: StackFit.expand, children: [
        app,
        Positioned.fill(child: TweenAnimationBuilder<double>(
          key: ValueKey(spot), tween: Tween(begin: media.disableAnimations ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic,
          builder: (_, focus, _) => CustomPaint(painter: _GuideLayer(spot, focus,
            whole: !done && spot == null, open: _hole)))),
        _card(size, framed ? EdgeInsets.zero : media.padding),
      ]));
    if (framed) {
      body = MediaQuery(data: media.copyWith(size: size, padding: EdgeInsets.zero, viewPadding: EdgeInsets.zero),
        child: ColoredBox(color: identityInk, child: Center(child: SizedBox.fromSize(size: size,
          child: ClipRRect(borderRadius: BorderRadius.circular(28), child: body)))));
    }
    return Material(type: MaterialType.transparency, child: body);
  }

  Widget _card(Size size, EdgeInsets safe) {
    const ink = identityInk;
    final target = done || lost ? null : spot;
    final above = target != null && target.center.dy > size.height * .5;
    final steps = guide.steps.length;
    final (title, text) = done ? ('¡Muy bien!', guide.done)
        : lost ? ('Nos perdimos', 'Empecemos otra vez esta práctica.') : (step.title, step.text);
    final main = done ? (widget.canGo ? 'Hacerlo en mi negocio' : 'Volver a lo mío')
        : lost ? 'Empezar de nuevo' : step.kind == GuideKind.tap ? null : 'Siguiente';
    final style = FilledButton.styleFrom(backgroundColor: ink, foregroundColor: Colors.white,
      disabledBackgroundColor: const Color(0xffd5e3ec), disabledForegroundColor: const Color(0xff4a6374),
      minimumSize: const Size.fromHeight(50), textStyle: displayType(17, height: 1.2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)));
    final quiet = TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(48, 48));
    return Positioned(
      left: 12, right: 12,
      top: target != null && !above ? target.bottom + 12 : safe.top + 8,
      bottom: above ? size.height - target.top + 12 : safe.bottom + 14,
      child: Align(alignment: done ? Alignment.center : target != null && !above ? Alignment.topCenter : Alignment.bottomCenter,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: SingleChildScrollView(
          child: Material(color: Colors.white, elevation: 6, shadowColor: ink, clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              LinearProgressIndicator(value: index / steps, minHeight: 5, color: identitySky,
                backgroundColor: const Color(0xffe3f1fa), semanticsLabel: 'Avance de la práctica'),
              Padding(padding: const EdgeInsets.fromLTRB(16, 14, 12, 12), child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Cajita(width: done ? 84 : 54, mood: done ? CajitaMood.happy
                      : lost ? CajitaMood.hello : CajitaMood.pointing),
                  const SizedBox(width: 14),
                  Expanded(child: Semantics(liveRegion: true, child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: displayType(22, color: ink, height: 1.15)),
                    const SizedBox(height: 4),
                    Text(text, style: const TextStyle(fontSize: 16.5, height: 1.35, color: ink)),
                  ]))),
                ]),
                const SizedBox(height: 10),
                if (main != null) FilledButton(style: style,
                  onPressed: done ? () => widget.onEnd(widget.canGo ? widget.lesson.page : null)
                      : lost ? _restart : ready ? () => _enter(index + 1) : null,
                  child: Text(!done && !lost && !ready ? 'Escribiendo…' : main)),
                Row(children: [
                  TextButton(style: quiet, onPressed: () => widget.onEnd(null),
                    child: Text(done ? 'Otro tema' : 'Salir')),
                  const Spacer(),
                  if (done) TextButton(style: quiet, onPressed: _restart, child: const Text('Repetir'))
                  else if (!lost && step.kind == GuideKind.tap) TextButton(style: quiet,
                    onPressed: _hole == null ? null : _doIt, child: const Text('Hazlo por mí'))
                  else if (!lost) Text('Paso ${index + 1} de $steps',
                    style: const TextStyle(fontSize: 14, color: Color(0xff4a6374))),
                ]),
              ])),
            ]))))));
  }
}

/// Sombra con un hueco. El dedo solo pasa por [open].
class _GuideLayer extends Spotlight {
  final Rect? open;
  const _GuideLayer(super.spot, super.focus, {required super.whole, this.open});

  @override
  bool hitTest(Offset position) => open?.contains(position) != true;

  @override
  bool shouldRepaint(_GuideLayer old) => super.shouldRepaint(old) || old.open != open;
}

// Escáner de venta: cámara arriba, productos agregados abajo y total siempre a
// la vista. El carrito pertenece al workspace; aquí solo se muestra.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/services/sounds/sounds.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/register_ui.dart';

class SaleScannerScreen extends StatefulWidget {
  /// Resultados al cerrar que no son un número de pantalla.
  static const review = -1, openMenu = -2;

  final String business;
  final Future<String?> Function(String) onCode;
  final String Function(String) nameOf;
  final List<Widget> Function(VoidCallback) lines;
  final String Function() totalLabel, countLabel;
  final bool Function() hasCart;
  final Future<void> Function() onVariable;

  /// Barra inferior del celular; recibe cómo cerrar el escáner. Nula en la web.
  final Widget Function(ValueChanged<int?> close)? navigation;
  const SaleScannerScreen({super.key, required this.business, required this.onCode,
    required this.nameOf, required this.lines, required this.totalLabel,
    required this.countLabel, required this.hasCart, required this.onVariable,
    this.navigation});
  @override
  State<SaleScannerScreen> createState() => _SaleScannerScreenState();
}

class _SaleScannerScreenState extends State<SaleScannerScreen> {
  static const hint = 'Apunta al código de barras';
  final controller = MobileScannerController();
  final manual = TextEditingController();
  // Conserva la cámara encendida al girar el celular.
  final cameraKey = GlobalKey();
  final seen = <String, DateTime>{};
  Timer? reset;
  String status = hint, buffer = '';
  bool failed = false, added = false, processing = false;
  /// La cámara enciende cuando la pantalla ya terminó de abrir, para no trabarla.
  bool live = false;
  Animation<double>? opening;
  bool torch = false, zoomed = false, cameraOn = true, cameraBusy = false, typing = false;

  bool get supported => kIsWeb || const [TargetPlatform.android, TargetPlatform.iOS,
    TargetPlatform.macOS].contains(defaultTargetPlatform);
  bool get current => mounted && ModalRoute.of(context)?.isCurrent == true;
  void redraw() { if (mounted) setState(() {}); }

  void _say(String text, {bool error = false, bool ok = false}) {
    if (!mounted) return;
    setState(() { status = text; failed = error; added = ok; });
    reset?.cancel();
    reset = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() { status = hint; failed = added = false; });
    });
  }

  /// Un código a la vista cuenta una sola vez. Para sumar otra unidad basta con
  /// retirarlo un momento y volver a mostrarlo.
  void _detect(BarcodeCapture capture) {
    if (!cameraOn || cameraBusy) return;
    final now = DateTime.now();
    String? fresh;
    for (final barcode in capture.barcodes) {
      final code = barcode.rawValue?.trim() ?? '';
      if (code.isEmpty) continue;
      final before = seen[code];
      if (before != null && now.difference(before).inMilliseconds < 1200) {
        seen[code] = now;
      } else {
        fresh ??= code;
      }
    }
    if (fresh == null || processing || !current) return;
    if (seen.length > 60) seen.clear();
    seen[fresh] = now;
    accept(fresh);
  }

  Future<void> accept(String raw) async {
    final code = raw.trim();
    if (processing || code.isEmpty || !current) return;
    setState(() => processing = true);
    try {
      final error = await widget.onCode(code);
      if (!mounted) return;
      Sounds.play(error == null ? AppSound.scan : AppSound.error);
      if (error == null) HapticFeedback.mediumImpact();
      _say(error ?? '${widget.nameOf(code)} agregado', error: error != null, ok: error == null);
    } catch (_) {
      _say('No se pudo completar la operación', error: true);
    } finally {
      // El código sigue a la vista después de un aviso: no volver a contarlo.
      seen[code] = DateTime.now();
      if (mounted) setState(() => processing = false);
    }
  }

  void _submit() {
    final code = manual.text;
    manual.clear();
    accept(code);
  }

  Future<void> _camera(Future<void> Function() action, VoidCallback done) async {
    if (cameraBusy || processing) return;
    setState(() => cameraBusy = true);
    try {
      await action();
      if (mounted) setState(done);
    } catch (_) {
      _say('Esta cámara no permite esa opción', error: true);
    } finally {
      if (mounted) setState(() => cameraBusy = false);
    }
  }

  Future<void> _toggleCamera() => _camera(
    () => cameraOn ? controller.stop() : controller.start(),
    () { cameraOn = !cameraOn; torch = zoomed = false; });

  Future<void> _variable() async {
    if (processing) return;
    setState(() => processing = true);
    try { await widget.onVariable(); }
    finally { if (mounted) setState(() => processing = false); }
  }

  void _close(int? result) {
    if (!processing && current) Navigator.pop(context, result);
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    // Los lectores USB o Bluetooth escriben el código y terminan con Enter.
    if (event is! KeyDownEvent ||
        FocusManager.instance.primaryFocus?.context?.widget is EditableText) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter && buffer.isNotEmpty) {
      accept(buffer);
      buffer = '';
      return KeyEventResult.handled;
    }
    if (event.character?.trim().isNotEmpty == true) {
      buffer += event.character!;
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (live || opening != null) return;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.status == AnimationStatus.completed) {
      live = true;
    } else {
      opening = animation..addStatusListener(_opened);
    }
  }

  void _opened(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted && !live) setState(() => live = true);
  }

  @override
  void dispose() {
    opening?.removeStatusListener(_opened);
    reset?.cancel();
    controller.dispose();
    manual.dispose();
    super.dispose();
  }

  Widget _tool(Alignment place, IconData icon, String tip, VoidCallback? tap, {bool on = false}) {
    final cs = Theme.of(context).colorScheme;
    return Align(alignment: place, child: Padding(
      padding: const EdgeInsets.all(10),
      child: IconButton(
        tooltip: tip,
        onPressed: tap,
        style: IconButton.styleFrom(
          fixedSize: const Size(46, 46),
          backgroundColor: on ? cs.primaryFixed : cs.onPrimaryFixed.withValues(alpha: .78),
          disabledBackgroundColor: cs.onPrimaryFixed.withValues(alpha: .5),
          foregroundColor: on ? cs.onPrimaryFixed : Colors.white,
          disabledForegroundColor: Colors.white60,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md))),
        icon: Icon(icon, size: 22),
      ),
    ));
  }

  Widget _viewer() {
    final cs = Theme.of(context).colorScheme;
    final ready = live && !processing && !cameraBusy;
    final frame = failed ? const Color(0xffff8a80) : added ? statusSuccess.$2 : cs.primaryFixed;
    return ClipRRect(
      key: cameraKey,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: ColoredBox(color: cs.onPrimaryFixed, child: Stack(fit: StackFit.expand, children: [
        if (supported && live) MobileScanner(controller: controller, onDetect: _detect,
          errorBuilder: (_, _) => const Center(child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 72),
            child: Text('Cámara no disponible. Revisa el permiso o escribe el código.',
              textAlign: TextAlign.center, style: TextStyle(color: Colors.white))))),
        if (supported && cameraOn) IgnorePointer(child: Center(child: FractionallySizedBox(
          widthFactor: .62, heightFactor: .5,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              border: Border.all(color: frame, width: 3),
              borderRadius: BorderRadius.circular(AppRadius.lg))),
        ))),
        if (!supported || !cameraOn) ColoredBox(color: cs.onPrimaryFixed, child: Center(
          child: Icon(supported ? Icons.videocam_off_outlined : Icons.qr_code_scanner_rounded,
            size: 40, color: cs.primaryFixed))),
        Align(alignment: Alignment.bottomCenter, child: Padding(
          padding: const EdgeInsets.fromLTRB(64, 0, 64, 12),
          child: Text(
            status != hint ? status
                : !supported ? 'Usa tu lector o escribe el código'
                : cameraOn ? hint : 'Cámara apagada',
            maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w700, height: 1.3,
              color: failed || added ? frame : Colors.white,
              shadows: const [Shadow(blurRadius: 6, color: Colors.black87)])),
        )),
        _tool(Alignment.topLeft, Icons.keyboard_alt_outlined, 'Escribir código',
          () => setState(() => typing = !typing), on: typing),
        if (supported && cameraOn && !kIsWeb) ...[
          _tool(Alignment.topRight, torch ? Icons.flash_on_rounded : Icons.flash_off_rounded,
            'Linterna', !ready ? null : () => _camera(controller.toggleTorch, () => torch = !torch),
            on: torch),
          _tool(Alignment.bottomLeft, zoomed ? Icons.zoom_out_rounded : Icons.zoom_in_rounded,
            zoomed ? 'Alejar' : 'Acercar',
            !ready ? null : () => _camera(
              () => controller.setZoomScale(zoomed ? 0 : .4), () => zoomed = !zoomed), on: zoomed),
        ],
        if (supported) _tool(Alignment.bottomRight,
          cameraOn ? Icons.videocam_off_outlined : Icons.videocam_outlined,
          cameraOn ? 'Apagar cámara' : 'Encender cámara', !ready ? null : _toggleCamera),
      ])),
    );
  }

  Widget _manual() => Padding(
    padding: const EdgeInsets.only(top: AppSpace.md),
    child: TextField(
      controller: manual, autofocus: true,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submit(),
      decoration: InputDecoration(hintText: 'Escribe el código',
        prefixIcon: const Icon(Icons.keyboard_alt_outlined),
        suffixIcon: IconButton(tooltip: 'Agregar código', onPressed: _submit,
          icon: const Icon(Icons.add_rounded))),
    ),
  );

  Widget _order({required bool showTotal}) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final ink = RegisterColors.of(context);
    // Lo último escaneado queda arriba, sin tener que bajar.
    final lines = widget.lines(redraw).reversed.toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12, runSpacing: 8,
            children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Venta actual', style: theme.textTheme.titleLarge),
                Text(widget.countLabel(), style: theme.textTheme.bodySmall
                    ?.copyWith(color: cs.onSurfaceVariant)),
              ]),
              OutlinedButton.icon(onPressed: processing ? null : _variable,
                icon: const Icon(Icons.add_shopping_cart_rounded, size: 19),
                label: const Text('Venta variable')),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          if (lines.isEmpty)
            const CajitaEmpty(icon: Icons.shopping_cart_outlined,
              title: 'Aún no hay productos', detail: 'Lo que escanees aparecerá aquí.'),
          for (final (i, line) in lines.indexed) ...[
            if (i > 0) const Divider(height: 1),
            line,
          ],
        ],
      )),
      if (showTotal) Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: DecoratedBox(
          decoration: BoxDecoration(color: ink.ink, borderRadius: BorderRadius.circular(AppRadius.lg)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(children: [
              Expanded(flex: 4, child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Total', style: TextStyle(fontSize: 12, color: ink.muted)),
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                    child: Text(widget.totalLabel(),
                      style: displayType(23, color: ink.onInk, height: 1.15))),
                ])),
              const SizedBox(width: 12),
              Expanded(flex: 6, child: ChargeButton(label: 'Revisar venta',
                onPressed: processing || !widget.hasCart()
                    ? null : () => _close(SaleScannerScreen.review))),
            ]),
          ),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final navigation = widget.navigation;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: navigation == null,
        toolbarHeight: 60,
        titleSpacing: navigation == null ? 0 : 12,
        title: Row(children: [
          if (navigation != null) ...[
            const CajitaMark(size: 36, onBar: true),
            const SizedBox(width: 10),
          ],
          Expanded(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Escanear', maxLines: 1),
              if (widget.business.isNotEmpty && MediaQuery.textScalerOf(context).scale(12) < 17)
                Text(widget.business, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'Inter', fontSize: 12, letterSpacing: 0,
                    fontWeight: FontWeight.w700,
                    color: theme.appBarTheme.foregroundColor)),
            ])),
        ]),
      ),
      bottomNavigationBar: navigation?.call(_close),
      body: SafeArea(child: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: LayoutBuilder(builder: (context, box) {
          final height = box.maxHeight;
          // Web o celular echado: cámara a la izquierda y venta a la derecha.
          if (box.maxWidth >= 640 && (AppLayout.desk(context) || height < 520)) {
            return Center(child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1240),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: Column(children: [
                    Flexible(child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 460),
                      child: SizedBox.expand(child: _viewer()))),
                    if (typing) _manual(),
                  ])),
                  const SizedBox(width: 16),
                  Expanded(child: Card(child: _order(showTotal: height >= 190))),
                ]),
              ),
            ));
          }
          // La cámara cede espacio si se abre el teclado; la lista siempre se ve.
          final room = height - 190 - (typing ? 64 : 0);
          final wanted = (height * .34).clamp(170.0, 300.0).toDouble();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 22, 12, 12),
              child: Column(children: [
                SizedBox(width: double.infinity,
                  height: room < wanted ? (room < 0 ? 0 : room) : wanted, child: _viewer()),
                if (typing) _manual(),
              ]),
            ),
            Expanded(child: Material(
              color: cs.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                side: BorderSide(color: cs.outlineVariant),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xl))),
              child: _order(showTotal: height >= 260),
            )),
          ]);
        }),
      )),
    );
  }
}

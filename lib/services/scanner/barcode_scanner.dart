// GUÍA DE MANTENIMIENTO: Implementación del servicio barcode scanner. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/services/sounds/sounds.dart';

/// Abre el flujo de escaneo por cámara y devuelve el código leído.
Future<String?> camera(BuildContext context) {
  bool done = false;
  String buffer = '';
  // En escritorio sin soporte de cámara, se ofrece un lector HID dedicado.
  final supported =
      kIsWeb ||
      [
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.macOS,
      ].contains(defaultTargetPlatform);
  return Navigator.push<String>(
    context,
    MaterialPageRoute(
      builder: (ctx) => Scaffold(
        appBar: AppBar(title: const Text('Escanear producto')),
        body: SafeArea(
          child: Focus(
            autofocus: true,
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent || done) return KeyEventResult.ignored;
              if (event.logicalKey == LogicalKeyboardKey.enter &&
                  buffer.isNotEmpty) {
                done = true;
                Sounds.play(AppSound.scan);
                Navigator.pop(ctx, buffer.trim());
                return KeyEventResult.handled;
              }
              if (event.character != null &&
                  event.character!.trim().isNotEmpty) {
                buffer += event.character!;
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (supported)
                  MobileScanner(
                    errorBuilder: (_, error) => const Center(
                      child: Text(
                        'Cámara no disponible. Revisa el permiso o escribe el código.',
                      ),
                    ),
                    onDetect: (capture) {
                      if (done ||
                          !ctx.mounted ||
                          ModalRoute.of(ctx)?.isCurrent != true) {
                        return;
                      }
                      for (final b in capture.barcodes) {
                        final code = b.rawValue?.trim() ?? '';
                        if (code.isNotEmpty) {
                          done = true;
                          Sounds.play(AppSound.scan);
                          Navigator.pop(ctx, code);
                          break;
                        }
                      }
                    },
                  ),
                if (!supported)
                  const Center(
                    child: Text(
                      'Lector USB / Bluetooth: escanea y termina con Enter.',
                    ),
                  ),
                if (supported)
                  IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 260,
                        height: 142,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.xl),
                          border: Border.all(color: mint, width: 3),
                        ),
                      ),
                    ),
                  ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, ''),
                      child: const Text('Ingresar manualmente'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Escaneo de venta continuo; el carrito pertenece al workspace.
class SaleScannerScreen extends StatefulWidget {
  final Future<String?> Function(String) onCode;
  final List<Widget> Function(VoidCallback) lines;
  final String Function() totalLabel, countLabel;
  final bool Function() hasCart;
  final Future<void> Function() onVariable;
  const SaleScannerScreen({super.key, required this.onCode, required this.lines,
    required this.totalLabel, required this.countLabel, required this.hasCart, required this.onVariable});
  @override
  State<SaleScannerScreen> createState() => _SaleScannerScreenState();
}

class _SaleScannerScreenState extends State<SaleScannerScreen> {
  final controller = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
  final manual = TextEditingController();
  String status = 'Escanea un código de barras';
  String buffer = '';
  bool failed = false;
  bool torch = false, cameraOn = true, cameraBusy = false;
  bool get supported => kIsWeb || [TargetPlatform.android, TargetPlatform.iOS, TargetPlatform.macOS].contains(defaultTargetPlatform);
  void redraw() { if (mounted) setState(() {}); }
  bool processing = false;
  Future<void> accept(String raw) async {
    final code = raw.trim();
    if (processing || code.isEmpty || !mounted || ModalRoute.of(context)?.isCurrent != true) return;
    setState(() => processing = true);
    try {
      final error = await widget.onCode(code);
      if (!mounted) return;
      setState(() { failed = error != null; status = error ?? 'Producto agregado · $code'; });
      Sounds.play(error == null ? AppSound.scan : AppSound.error);
      if (error == null) HapticFeedback.selectionClick();
    } catch (_) {
      if (mounted) setState(() { failed = true; status = 'No se pudo completar la operación'; });
    } finally {
      if (mounted) setState(() => processing = false);
    }
  }
  Future<void> toggleCamera() async {
    if (cameraBusy || processing) return;
    setState(() => cameraBusy = true);
    try {
      if (cameraOn) { await controller.stop(); }
      else { await controller.start(); }
      if (mounted) setState(() { cameraOn = !cameraOn; torch = false; });
    } catch (_) {
      if (mounted) setState(() { failed = true; status = 'No se pudo cambiar el estado de la cámara'; });
    } finally {
      if (mounted) setState(() => cameraBusy = false);
    }
  }

  Future<void> variable() async {
    if (processing) return;
    setState(() => processing = true);
    try { await widget.onVariable(); }
    finally { if (mounted) setState(() => processing = false); }
  }

  @override
  void dispose() { controller.dispose(); manual.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Escanear productos'), actions: [
        if (supported && cameraOn) IconButton(tooltip: 'Linterna', icon: Icon(torch ? Icons.flash_on : Icons.flash_off), onPressed: processing || cameraBusy ? null : () async {
          try { await controller.toggleTorch(); if (mounted) setState(() => torch = !torch); } catch (_) { }
        }),
      ]),
      body: SafeArea(child: Focus(autofocus: true, onKeyEvent: (_, event) {
        if (event is! KeyDownEvent || FocusManager.instance.primaryFocus?.context?.widget is EditableText) return KeyEventResult.ignored;
        if (event.logicalKey == LogicalKeyboardKey.enter && buffer.isNotEmpty) { accept(buffer); buffer = ''; return KeyEventResult.handled; }
        if (event.character?.trim().isNotEmpty == true) { buffer += event.character!; return KeyEventResult.handled; }
        return KeyEventResult.ignored;
      }, child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: Column(children: [
        Expanded(child: ListView(padding: const EdgeInsets.all(16), children: [
          if (supported) ClipRRect(borderRadius: BorderRadius.circular(AppRadius.lg), child: SizedBox(height: 180, child: Stack(fit: StackFit.expand, children: [
            MobileScanner(controller: controller, errorBuilder: (_, error) => const Center(child: Text('Cámara no disponible. Usa el código manual.')), onDetect: (capture) {
              if (!cameraOn || cameraBusy) return;
              for (final b in capture.barcodes) { if (b.rawValue?.isNotEmpty == true) { accept(b.rawValue!); break; } }
            }),
            if (cameraOn) IgnorePointer(child: Center(child: Container(width: 240, height: 100, decoration: BoxDecoration(border: Border.all(color: cs.primary, width: 2), borderRadius: BorderRadius.circular(AppRadius.md))))),
            if (!cameraOn) Container(color: cs.inverseSurface, child: Center(child: Column(
              mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.videocam_off_outlined, color: cs.onInverseSurface, size: 32),
                const SizedBox(height: 8),
                Text('Cámara apagada', style: TextStyle(color: cs.onInverseSurface)),
              ],
            ))),
            Align(alignment: Alignment.bottomRight, child: Padding(
              padding: const EdgeInsets.all(8), child: OutlinedButton.icon(
                onPressed: processing || cameraBusy ? null : toggleCamera,
                icon: Icon(cameraOn ? Icons.videocam_off_outlined : Icons.videocam_outlined),
                label: Text(cameraOn ? 'Apagar' : 'Encender')))),
          ]))),
          const SizedBox(height: 12),
          Text(status, style: TextStyle(color: failed ? cs.error : cs.primary)),
          const SizedBox(height: 8),
          Row(children: [Expanded(child: TextField(controller: manual, decoration: const InputDecoration(labelText: 'Código manual', prefixIcon: Icon(Icons.qr_code_scanner)), onSubmitted: (v) { accept(v); manual.clear(); })),
            IconButton(tooltip: 'Agregar código', onPressed: () { accept(manual.text); manual.clear(); }, icon: const Icon(Icons.add_circle_outline))]),
          const SizedBox(height: 16),
          Row(children: [Expanded(child: Text('Venta actual', style: Theme.of(context).textTheme.titleMedium)), Text(widget.countLabel())]),
          TextButton.icon(onPressed: processing ? null : variable,
            icon: const Icon(Icons.add_shopping_cart), label: const Text('Venta variable')),
          const Divider(),
          if (!widget.hasCart()) const Padding(padding: EdgeInsets.all(32), child: Center(
            child: Text('Escanea un producto o añade una venta variable.'))),
          ...widget.lines(redraw),
        ])),
        Padding(padding: const EdgeInsets.all(16), child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [const Text('Total'), Text(widget.totalLabel(), style: Theme.of(context).textTheme.headlineSmall)])), FilledButton.icon(onPressed: processing || !widget.hasCart() ? null : () => Navigator.pop(context, true), icon: const Icon(Icons.arrow_forward), label: const Text('Revisar venta'))])),
      ]))))),
    );
  }
}

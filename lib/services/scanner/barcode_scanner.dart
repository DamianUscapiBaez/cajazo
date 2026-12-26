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

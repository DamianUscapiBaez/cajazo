// GUÍA DE MANTENIMIENTO: Implementación del servicio photo studio. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
// Cajazo | Controles de edición, vista previa y gestión de trabajos fotográficos.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/photos/screens/photo_editor_screen.dart';
import 'package:pos_pro/services/photos/photo_engine.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';

/// Controles de edición, vista previa y gestión de trabajos fotográficos.
mixin StudioModule on WorkspaceState {
  @override
  Future<void> enqueuePhoto(Data p, PhotoSpec spec) async {
    await run(() async {
      await photos.enqueue(
        p['sku'] as String,
        p['name'] as String,
        p['image'] as String,
        spec,
      );
      toast('Foto en cola. Abre Estudio, revisa y aplica el resultado.');
    });
  }

  @override
  Future<void> configurePhoto(Data p) async {
    final source = p['image'] as String? ?? '';
    if (source.isEmpty) {
      toast('Agrega una fotografía al producto.');
      return;
    }
    final spec = await photoStudio(
      context,
      source,
      performance: s.data['photoMode'] as String? ?? 'light',
    );
    if (spec != null && mounted && spec['preview'] is String) {
      await save(() {
        final current = s.product('${p['sku']}');
        if (current == null || current['image'] != source)
          throw StateError('La foto cambió');
        current.remove('originalImage');
        current['image'] = spec['preview'];
      });
    }
  }

  @override
  Future<void> reviewPhoto(Data job) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: stack([
              section('Compara el resultado'),
              LayoutBuilder(
                builder: (_, b) {
                  Widget preview(String label, String raw) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      AspectRatio(
                        aspectRatio: 1,
                        child: CustomPaint(
                          painter: _Checkerboard(),
                          child: StoredImage(raw, cacheWidth: 768),
                        ),
                      ),
                    ],
                  );
                  return b.maxWidth < 400
                      ? stack([
                          preview('Original', job['source']),
                          preview('Resultado', job['output']),
                        ])
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: preview('Original', job['source'])),
                            const SizedBox(width: 12),
                            Expanded(
                              child: preview('Resultado', job['output']),
                            ),
                          ],
                        );
                },
              ),
              const Text(
                'Verifica que el producto, sus colores y etiquetas se conserven.',
              ),
              action(
                'Aplicar edición',
                Icons.check,
                () => Navigator.pop(ctx, true),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Volver sin aplicar'),
              ),
            ]),
          ),
        ),
      ),
    );
    if (accepted != true || !mounted) return;
    final p = s.product(job['sku']);
    if (p == null || p['image'] != job['source']) {
      toast('La fotografía del producto cambió. Crea una tarea nueva.');
      return;
    }
    if (await save(() {
      p.remove('originalImage');
      p['image'] = job['output'];
    })) {
      await photos.remove(job);
      toast('Foto actualizada.');
    }
  }

  @override
  Widget studioPage() => ListenableBuilder(
    listenable: photos,
    builder: (_, _) => sheet('Gestión de fotografías', [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: colors.primaryContainer,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: stack([
          Row(
            children: [
              Icon(Icons.crop_rotate, color: colors.onPrimaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Recorte y edición de fotos',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
          Text(
            'Una fotografía a la vez, sin enviar imágenes a servidores. Compresión automática y edición básica.',
            style: TextStyle(color: colors.onPrimaryContainer),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => photos.setPaused(!photos.paused),
                icon: Icon(photos.paused ? Icons.play_arrow : Icons.pause),
                label: Text(photos.paused ? 'Reanudar' : 'Pausar'),
              ),
              OutlinedButton.icon(
                onPressed: () => run(photos.load),
                icon: const Icon(Icons.refresh),
                label: const Text('Actualizar'),
              ),
            ],
          ),
        ]),
      ),
      if (!photos.loaded) const LinearProgressIndicator(),
      if (photos.jobs.isEmpty)
        Card(child: CajazoEmpty(
          icon: Icons.photo_library_outlined,
          title: 'No tienes fotos en proceso',
          detail: 'Agrega una foto desde el formulario de un producto.',
          action: FilledButton(onPressed: () => go(3), child: const Text('Ir a inventario')),
        )),
      for (final job in photos.jobs.reversed)
        panel([
          Row(
            children: [
              photo({'image': job['output'] ?? job['source']}, size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job['name'],
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(switch (job['status']) {
                      'pending' => 'En espera',
                      'running' => 'Procesando',
                      'ready' => 'Lista para revisar',
                      'error' => 'No se pudo procesar',
                      _ => 'Pendiente',
                    }),
                  ],
                ),
              ),
              if (job['status'] == 'ready')
                Icon(Icons.check_circle, color: colors.primary),
              if (job['status'] == 'running')
                const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          if (job['status'] == 'error')
            Text(job['error'] ?? '', style: TextStyle(color: colors.error)),
          Wrap(
            spacing: 8,
            children: [
              if (job['status'] == 'ready')
                OutlinedButton.icon(
                  onPressed: () => reviewPhoto(job),
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text('Revisar'),
                ),
              if (job['status'] == 'error')
                TextButton(
                  onPressed: () => run(() => photos.retry(job)),
                  child: const Text('Reintentar'),
                ),
              if (job['status'] != 'running')
                IconButton(
                  tooltip: 'Eliminar tarea',
                  onPressed: () => run(() => photos.remove(job)),
                  icon: const Icon(Icons.delete_outline),
                ),
            ],
          ),
        ]),
    ]),
  );
}

class _Checkerboard extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final a = Paint()..color = checkerLight,
        b = Paint()..color = checkerDark;
    canvas.drawRect(Offset.zero & size, a);
    for (double y = 0; y < size.height; y += 16) {
      for (double x = 0; x < size.width; x += 16) {
        if (((x / 16).floor() + (y / 16).floor()).isOdd)
          canvas.drawRect(
            Rect.fromLTWH(x, y, 16, 16).intersect(Offset.zero & size),
            b,
          );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

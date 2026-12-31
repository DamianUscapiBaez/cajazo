// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
// Cajita | Canal de eventos y reintentos; no equivale a sincronización completa de registros.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';
import 'package:pos_pro/shared/components.dart';

/// Canal de eventos y reintentos; no equivale a sincronización completa de registros.
mixin RealtimeUIModule on WorkspaceState {
  @override
  Widget realtimeCard() => ListenableBuilder(
    listenable: live,
    builder: (_, _) => panel([
      Row(
        children: [
          Icon(
            live.enabled ? Icons.cloud_sync_outlined : Icons.cloud_off_outlined,
            color: colors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Notificaciones entre dispositivos',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text(live.status),
        ],
      ),
      const Text(
        'Notificaciones privadas entre sesiones de la cuenta. Los datos de ventas e inventario no se combinan automáticamente.',
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: live.enabled,
        onChanged: cloudUser == null
            ? null
            : (v) async {
                if (v &&
                    !await confirm(
                      '¿Activar notificaciones?',
                      detail: 'Se envían eventos de actividad a tu cuenta en la nube, sin datos comerciales.',
                      action: 'Activar',
                    ))
                  return;
                if (await save(() => s.data['realtimeEnabled'] = v)) {
                  if (v) {
                    live.start();
                  } else {
                    live.stop();
                  }
                }
              },
        title: const Text('Activar notificaciones'),
      ),
      for (final event in live.recent.take(5))
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.bolt_outlined),
          title: Text(switch (event['kind']) {
            'sale.changed' => 'Actividad de venta',
            'stock.changed' => 'Movimiento de inventario',
            'photo.changed' => 'Fotografía actualizada',
            'cash.changed' => 'Actividad de caja',
            _ => 'Cambios en el negocio',
          }),
          subtitle: Text((event['created_local'] ?? '').toString()),
        ),
    ]),
  );
}

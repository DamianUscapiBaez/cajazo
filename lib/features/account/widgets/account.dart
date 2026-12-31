// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
// Cajita | Configuración de nube, cuentas y copias de seguridad.
import 'dart:convert';

import 'package:flutter/material.dart';

import 'package:pos_pro/features/security/owner_pin_ui.dart';
import 'package:pos_pro/services/backup/restore_point.dart';
import 'package:pos_pro/features/subscriptions/screens/license_sheet.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/account/screens/welcome.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';
import 'package:pos_pro/services/sync/cloud_copy.dart';
import 'package:pos_pro/features/settings/screens/privacy_screen.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';

/// Configuración de nube, cuentas y copias de seguridad.
mixin AccountsModule on WorkspaceState {
  @override
  Widget accountCard() => panel([
    Row(
      children: [
        ToneIcon(cloudUser == null
            ? Icons.person_outline : Icons.verified_user_outlined),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                cloudUser?.email ?? 'Invitado · espacio local',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                cloudUser == null
                    ? 'Sin cuenta · disponible sin internet'
                    : 'Cuenta registrada · espacio separado',
              ),
            ],
          ),
        ),
      ],
    ),
    if (cloudError != null) Text(cloudError!),
    if (cloud == null)
      const InfoNote('Las cuentas en la nube no están disponibles en esta versión. '
          'Exporta una copia de tus datos con frecuencia.')
    else if (cloudUser == null) ...[
      GoogleButton(
        onPressed: () => run(() async {
          if (!await confirm(
            '¿Continuar con Google?',
            detail: 'Podrás pasar los datos de este celular a tu cuenta.',
            action: 'Continuar',
          ))
            return;
          await googleLogin();
        }),
      ),
      OutlinedButton.icon(
        onPressed: () => emailLogin(context),
        icon: const Icon(Icons.mail_outline),
        label: const Text('Entrar o registrarme con correo'),
      ),
    ] else ...[
      if (s.data['revision'] == 0)
        OutlinedButton.icon(
          onPressed: () => run(importGuest),
          icon: const Icon(Icons.move_to_inbox_outlined),
          label: const Text('Traer datos de invitado'),
        ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: s.data['cloudCopy'] == true,
        title: const Text('Copia automática en mi cuenta'),
        subtitle: Text(_copyStatus()),
        onChanged: (on) async {
          if (await save(() => s.data['cloudCopy'] = on) && on) {
            await run(() => saveCloudCopy(s));
            refresh();
          }
        },
      ),
      OutlinedButton.icon(
        onPressed: () => run(cloudBackup),
        icon: const Icon(Icons.cloud_upload_outlined),
        label: const Text('Guardar copia ahora'),
      ),
      OutlinedButton.icon(
        onPressed: () => run(cloudRestore),
        icon: const Icon(Icons.cloud_download_outlined),
        label: const Text('Recuperar copia de la nube'),
      ),
      OutlinedButton.icon(
        onPressed: () => openAccountDeletion(context, s),
        icon: const Icon(Icons.person_remove_outlined),
        label: const Text('Eliminar mi cuenta'),
      ),
      TextButton.icon(
        onPressed: () => run(() async {
          if (await confirm(
            '¿Cerrar sesión? Los datos quedan en el espacio de esta cuenta.',
            action: 'Salir',
            icon: Icons.logout,
          ))
            await cloudSignOut();
        }),
        icon: const Icon(Icons.logout),
        label: const Text('Cerrar sesión'),
      ),
    ],
  ]);

  String _copyStatus() {
    if (s.data['cloudCopy'] != true) return 'Apagada. Si pierdes el celular, pierdes tus datos.';
    final last = DateTime.tryParse('${s.data['cloudCopyAt'] ?? ''}');
    return last == null ? 'Se guardará cuando haya Internet.'
        : 'Última copia: ${cloudCopyDate(last)}.'
            '${cloudCopyPending(s.data) ? ' Hay cambios por guardar.' : ' Todo guardado.'}';
  }

  /// Permite trasladar datos del espacio invitado a la cuenta.
  @override
  Future<void> importGuest() async {
    if (s.data['revision'] != 0) return;
    final guest = Shop();
    await guest.load();
    if (!mounted) return;
    if (!await confirm(
      '¿Copiar los datos del espacio invitado a esta cuenta nueva? El original queda intacto.',
      action: 'Copiar',
    ))
      return;
    final data = decodeBackup(jsonEncode(guest.data));
    data['realtimeEnabled'] = false;
    data['revision'] = s.data['revision'];
    if (await save(() => s.data = data)) {
      cart.clear();
      variableProducts.clear();
      activeQuote = null;
      go(1);
      widget.redraw();
      toast('Datos de invitado copiados.');
    }
  }

  /// Guarda una copia del espacio de trabajo en la nube.
  @override
  Future<void> cloudBackup() async {
    try {
      await saveCloudCopy(s);
    } on CloudCopyConflict {
      if (!mounted || !await confirm(
        '¿Reemplazar la copia de tu cuenta?',
        detail: 'Otro equipo guardó una copia después. Se perderá esa versión.',
        action: 'Reemplazar', danger: true, icon: Icons.cloud_upload_outlined)) return;
      await saveCloudCopy(s, replace: true);
    }
    refresh();
    toast('Copia guardada en la nube');
  }

  /// Recupera una copia remota mediante el flujo de restauración.
  @override
  Future<void> cloudRestore() =>
      oncePerDay(context, s, 'restaurar', 'Ya restauraste una copia hoy. Mañana puedes hacerlo otra vez.', _cloudRestore);

  Future<bool> _cloudRestore() async {
    if (!await ownerAccess(context, detail: 'Para restaurar una copia', always: true) || !mounted) return false;
    final copy = await findCloudCopy();
    if (!mounted) return false;
    if (copy == null) {
      toast('Aún no hay una copia');
      return false;
    }
    if (await confirm(
      '¿Restaurar la copia del ${cloudCopyDate(copy.updatedAt)}? Reemplaza el espacio actual. Podrás deshacerlo en Ajustes, Copia de seguridad.',
      action: 'Restaurar',
      danger: true,
      icon: Icons.restore,
    )) {
      final data = await readCloudCopy(s.data['revision'] as int);
      await keepRestorePoint(s);
      if (await save(() => s.data = data)) {
        cart.clear();
        variableProducts.clear();
        activeQuote = null;
        go(1);
        widget.redraw();
        return true;
      }
    }
    return false;
  }
}

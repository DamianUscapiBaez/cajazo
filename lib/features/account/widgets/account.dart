// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
// Cajazo | Configuración de nube, cuentas y copias de seguridad.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/account/screens/welcome.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';
import 'package:pos_pro/features/settings/screens/privacy_screen.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';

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
      OutlinedButton.icon(
        icon: const Text(
          'G',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: googleBlue,
            fontSize: 20,
          ),
        ),
        label: const Text('Continuar con Google'),
        onPressed: () => run(() async {
          if (cloud == null) {
            toast(
              'Configura SUPABASE_URL y SUPABASE_ANON_KEY. Consulta la guía del proyecto.',
            );
            return;
          }
          if (!await confirm(
            '¿Continuar con Google?',
            detail: 'Se abrirá un espacio de trabajo separado.',
            action: 'Continuar',
          ))
            return;
          await cloud!.auth.signInWithOAuth(
            OAuthProvider.google,
            redirectTo: kIsWeb ? null : 'com.runia.cajazo://auth',
            authScreenLaunchMode: kIsWeb
                ? LaunchMode.platformDefault
                : LaunchMode.externalApplication,
          );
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
      const Text(
        'Puedes guardar o recuperar una copia en tu cuenta. No combina ventas de diferentes dispositivos.',
      ),
      OutlinedButton.icon(
        onPressed: () => run(cloudBackup),
        icon: const Icon(Icons.cloud_upload_outlined),
        label: const Text('Copia en la nube'),
      ),
      OutlinedButton.icon(
        onPressed: () => run(cloudRestore),
        icon: const Icon(Icons.cloud_download_outlined),
        label: const Text('Recuperar copia de la nube'),
      ),
      OutlinedButton.icon(
        onPressed: () => openAccountDeletion(context),
        icon: const Icon(Icons.person_remove_outlined),
        label: const Text('Solicitar eliminación de cuenta'),
      ),
      TextButton.icon(
        onPressed: () => run(() async {
          if (await confirm(
            '¿Cerrar sesión? Los datos quedan en el espacio de esta cuenta.',
            action: 'Salir',
            icon: Icons.logout,
          ))
            await cloud!.auth.signOut(scope: SignOutScope.local);
        }),
        icon: const Icon(Icons.logout),
        label: const Text('Cerrar sesión'),
      ),
    ],
  ]);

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
    final client = cloud!, user = cloudUser!;
    final existing = await client
        .from('pos_backups')
        .select('updated_at,version')
        .eq('owner', user.id)
        .maybeSingle();
    if (!mounted) return;
    if (!await confirm(
      existing == null
          ? '¿Subir una copia privada a tu cuenta Google?'
          : '¿Reemplazar la copia de la nube del ${existing["updated_at"]}?',
      action: existing == null ? 'Subir' : 'Reemplazar',
      icon: Icons.cloud_upload_outlined,
    ))
      return;
    final result = await client.rpc(
      'save_pos_backup',
      params: {'p_expected': existing?['version'] ?? 0, 'p_payload': s.data},
    );
    if (result != true)
      throw StateError(
        'La copia cambió desde otra sesión. Descárgala o inténtalo nuevamente.',
      );
    toast('Copia guardada en la nube');
  }

  /// Recupera una copia remota mediante el flujo de restauración.
  @override
  Future<void> cloudRestore() async {
    final c = cloud!, user = cloudUser!;
    final row = await c
        .from('pos_backups')
        .select('payload,updated_at')
        .eq('owner', user.id)
        .maybeSingle();
    if (!mounted) return;
    if (row == null) {
      toast('Aún no hay una copia');
      return;
    }
    final data = decodeBackup(jsonEncode(row['payload']));
    if (await confirm(
      '¿Restaurar copia del ${row["updated_at"]}? Reemplaza el espacio actual. Exporta primero una copia si tienes cambios.',
      action: 'Restaurar',
      danger: true,
      icon: Icons.restore,
    )) {
      if (await save(() {
        data['revision'] = s.data['revision'];
        s.data = data;
      })) {
        cart.clear();
        variableProducts.clear();
        activeQuote = null;
        go(1);
        widget.redraw();
      }
    }
  }
}

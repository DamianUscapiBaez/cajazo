import 'package:pos_pro/app/app_features.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pos_pro/services/payments/payment_notices.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';

/// Activa la lectura de pagos y su envío a la web o a otros celulares.
class PaymentNoticesCard extends StatefulWidget {
  const PaymentNoticesCard({super.key});
  @override
  State<PaymentNoticesCard> createState() => _PaymentNoticesCardState();
}

class _PaymentNoticesCardState extends State<PaymentNoticesCard> with WidgetsBindingObserver {
  PaymentStatus status = (available: false, granted: false, sharing: false, unread: '');
  bool busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Vuelve de los ajustes de Android con el permiso ya cambiado.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    final next = await PaymentNotices.status();
    if (mounted) setState(() => status = next);
  }

  Future<void> toggle(bool on) async {
    if (on) {
      final ok = await confirmDialog(context,
        title: '¿Leer los avisos de Yape y Plin?',
        message: '$appName leerá solo los avisos de Yape, Interbank, BBVA y Scotiabank para '
            'mostrarte quién pagó y cuánto. Los demás avisos se ignoran. $appName no es de Yape '
            'ni de los bancos. En la pantalla que sigue, busca $appName y actívalo.',
        action: 'Continuar', cancel: 'Ahora no', icon: Icons.notifications_active_outlined);
      if (!ok) return;
    }
    await PaymentNotices.openSettings();
  }

  Future<void> share(bool on) async {
    if (on) {
      final ok = await confirmDialog(context,
        title: '¿Avisar en tus otros equipos?',
        message: 'El monto, el nombre de quien paga y el código se enviarán a tu cuenta de '
            '$appName para verlos en la web y en tus otros celulares. Se borran a los dos días.',
        action: 'Activar', icon: Icons.devices_outlined);
      if (!ok || !mounted) return;
    }
    setState(() => busy = true);
    try {
      on ? await PaymentNotices.share() : await PaymentNotices.stopSharing();
    } catch (e) {
      // PGRST202: la función todavía no existe en Supabase.
      if (mounted) showNotice(context, '$e'.contains('PGRST202')
          ? 'Esta función aún no está disponible en el servidor.'
          : 'No se pudo activar. Revisa tu Internet.');
    }
    await load();
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Avisos de pago', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      if (!status.available)
        Text(cloudUser == null
            ? 'Entra con tu cuenta para recibir aquí los pagos que lleguen al celular con Yape o Plin.'
            : 'Aquí verás los pagos que lleguen al celular con Yape o Plin. En ese celular '
              'instala $appName, entra con esta misma cuenta y activa los avisos en Métodos de pago.',
          style: muted)
      else ...[
        Text('Al cobrar, $appName te muestra el pago cuando llega de verdad a tu Yape o Plin.',
          style: muted),
        const SizedBox(height: 12),
        Card(margin: EdgeInsets.zero, child: Column(children: [
          SwitchListTile(
            secondary: const ToneIcon(Icons.notifications_active_outlined),
            title: const Text('Leer avisos de Yape y Plin'),
            subtitle: Text(status.granted ? 'Activado en este celular' : 'Desactivado'),
            value: status.granted, onChanged: toggle),
          if (!status.granted) ListTile(
            title: const Text('¿Android no te deja activarlo?'),
            subtitle: const Text('Toca aquí, abre los tres puntos de arriba y elige '
                '"Permitir ajustes restringidos". Luego vuelve a intentarlo.'),
            onTap: PaymentNotices.openAppDetails),
          // Sin cuenta todo se queda en este celular: no hay a quién avisar.
          if (status.granted && cloudUser != null) ...[
            const Divider(height: 1, indent: 16, endIndent: 16),
            SwitchListTile(
              secondary: const ToneIcon(Icons.devices_outlined),
              title: const Text('Avisar en mis otros equipos'),
              subtitle: const Text('Para cobrar desde la web u otro celular'),
              value: status.sharing,
              onChanged: busy ? null : share),
          ],
          if (status.unread.isNotEmpty) ...[
            const Divider(height: 1, indent: 16, endIndent: 16),
            ListTile(
              title: const Text('Llegó un aviso que no se pudo leer'),
              subtitle: Text(status.unread, maxLines: 3, overflow: TextOverflow.ellipsis),
              trailing: IconButton(tooltip: 'Copiar', icon: const Icon(Icons.copy),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: status.unread));
                  if (context.mounted) showNotice(context, 'Texto copiado');
                })),
          ],
        ])),
      ],
    ]);
  }
}

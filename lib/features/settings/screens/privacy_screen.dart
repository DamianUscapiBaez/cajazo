// Cajita | Información de privacidad disponible incluso sin Internet.
import 'package:pos_pro/app/app_features.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/license/license_service.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';
import 'package:pos_pro/services/sync/cloud_copy.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:url_launcher/url_launcher.dart';

const privacyUrl = String.fromEnvironment('CAJITA_PRIVACY_URL',
    defaultValue: 'https://cajita.runia-software.workers.dev/privacidad');
const supportEmail = String.fromEnvironment('CAJITA_SUPPORT_EMAIL',
    defaultValue: 'runia.software@gmail.com');
const deletionUrl = String.fromEnvironment('CAJITA_DELETION_URL',
    defaultValue: 'https://cajita.runia-software.workers.dev/eliminar-cuenta');

Future<void> openPrivacy(BuildContext context) => Navigator.of(context).push<void>(
  MaterialPageRoute(builder: (_) => const PrivacyScreen()),
);

Future<void> openAccountDeletion(BuildContext context, [Shop? shop]) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => AccountDeletionScreen(shop: shop)),
    );

Future<void> _openExternal(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) { /* El enlace se conserva para copiarlo manualmente. */ }
  if (!context.mounted) return;
  await Clipboard.setData(ClipboardData(text: url));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No se pudo abrir. Enlace copiado.')),
    );
  }
}

Widget _paragraph(BuildContext context, String title, String body) => Padding(
  padding: const EdgeInsets.only(bottom: 20),
  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(title, style: Theme.of(context).textTheme.titleMedium),
    const SizedBox(height: 6),
    Text(body),
  ]),
);

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Política de privacidad')),
    body: SafeArea(
      child: ListView(padding: const EdgeInsets.all(20), children: [
        Text('$appName · Runia', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 18),
        _paragraph(context, 'Datos de tu negocio',
          'Los productos, ventas, clientes, proveedores, caja, usuarios y fotografías '
          'se guardan en el dispositivo. La copia de seguridad que exportes va cifrada con tu '
          'contraseña. Los documentos, hojas de cálculo y mensajes de WhatsApp que envíes '
          'pueden contener datos personales; revisa a quién los mandas.'),
        _paragraph(context, 'Permisos y servicios',
          'La cámara permite leer códigos y fotografiar productos. Bluetooth permite '
          'imprimir recibos; Android 11 y anteriores pueden solicitar ubicación para '
          'buscar impresoras. $appName no usa la ubicación para seguir tus movimientos. '
          'El lector de códigos usa ML Kit, cuyo SDK puede comunicar a Google '
          'información técnica y de diagnóstico. '
          'Si activas los avisos de pago, $appName lee solo las notificaciones de Yape, '
          'Interbank, BBVA y Scotiabank para mostrar monto, nombre y código del pago '
          'recibido. Si eliges verlos en otros equipos, esos datos pasan por tu cuenta '
          'y se borran a los dos días.'),
        _paragraph(context, 'Compartir y conservar',
          'Al enviar documentos o abrir aplicaciones externas, se aplican sus propias '
          'políticas. Android puede realizar copias de seguridad según la configuración '
          'del equipo. Puedes borrar los datos locales desde Ajustes de Android; '
          'exporta primero una copia si necesitas conservarlos.'),
        if (cloudConfigured) _paragraph(context, 'Cuenta y nube',
          'Si eliges registrarte con Google o correo, Supabase procesa tu cuenta. '
          'Las copias de seguridad que subas, eventos de actividad habilitados y '
          'catálogos que publiques se envían a servicios en la nube. Las copias '
          'son privadas; los catálogos publicados pueden ser vistos por sus visitantes. '
          'Puedes eliminar tu cuenta y sus datos desde Ajustes.'),
        if (!cloudConfigured) _paragraph(context, 'Modo local',
          'Esta compilación no habilita cuentas ni copias en Supabase. '
          'Puedes trabajar sin registrarte y sin conexión a Internet.'),
        if (licensingEnabled) _paragraph(context, 'Tu licencia',
          'Para darte la prueba gratis y activar tu plan, Runia recibe el nombre de tu negocio, '
          'tu correo si usas una cuenta, el modelo del equipo y una huella que lo identifica. '
          'No recibe tus ventas, productos ni clientes. Si eliminas tu cuenta, se conserva el '
          'registro de tu licencia para no repetir la prueba y atender tu plan.'),
        _paragraph(context, 'Público',
          '$appName está dirigido a comerciantes y negocios, no a niños.'),
        if (supportEmail.isNotEmpty) _paragraph(context, 'Contacto', supportEmail),
        if (privacyUrl.isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => _openExternal(context, privacyUrl),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Ver política en la web'),
          ),
        if (cloudConfigured)
          TextButton(
            onPressed: () => openAccountDeletion(context),
            child: const Text('Cómo eliminar mi cuenta'),
          ),
      ]),
    ),
  );
}

/// Elimina la cuenta desde la app. Sin sesión, explica cómo hacerlo.
class AccountDeletionScreen extends StatefulWidget {
  final Shop? shop;
  const AccountDeletionScreen({super.key, this.shop});
  @override
  State<AccountDeletionScreen> createState() => _AccountDeletionScreenState();
}

class _AccountDeletionScreenState extends State<AccountDeletionScreen> {
  static const word = 'ELIMINAR';
  final typed = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    typed.dispose();
    super.dispose();
  }

  Future<void> remove() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() { busy = true; error = null; });
    try {
      await deleteCloudAccount(widget.shop!);
    } catch (e) {
      debugPrint('Eliminar cuenta: $e');
      if (mounted) {
        setState(() {
          busy = false;
          error = accountDeletionIssue(e, supportEmail);
        });
      }
      return;
    }
    if (mounted) {
      showNotice(context, 'Tu cuenta se eliminó');
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    await cloudSignOut();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mine = widget.shop != null && cloudUser != null;
    return PopScope(canPop: !busy, child: Scaffold(
      appBar: AppBar(title: const Text('Eliminar mi cuenta')),
      body: SafeArea(minimum: const EdgeInsets.only(top: 8), child: Align(
        alignment: Alignment.topCenter, child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: ListView(padding: const EdgeInsets.all(20), children: [
          if (mine) ...[
            _paragraph(context, cloudUser!.email ?? 'Tu cuenta',
              'Se borran para siempre tu cuenta, la copia de tu negocio, tus fotos y los '
              'datos de esta cuenta en este equipo: productos, ventas, clientes y caja. '
              'No se puede deshacer.'),
            _paragraph(context, 'Antes de seguir',
              'Si quieres conservar tus datos, vuelve a Ajustes y exporta una copia. '
              'Los archivos que ya exportaste y los datos en otros equipos no se borran.'),
            TextField(controller: typed, enabled: !busy,
              textCapitalization: TextCapitalization.characters, autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Escribe $word para confirmar')),
            if (error != null) Padding(padding: const EdgeInsets.only(top: 12),
              child: Text(error!, style: TextStyle(color: cs.error))),
            const SizedBox(height: 20),
            FilledButton.icon(
              style: dangerButton(context),
              onPressed: busy || typed.text.trim().toUpperCase() != word ? null : remove,
              icon: const Icon(Icons.delete_forever_outlined),
              label: Text(busy ? 'Eliminando…' : 'Eliminar mi cuenta')),
          ] else ...[
            _paragraph(context, 'Desde la app',
              'Entra con tu cuenta, abre Ajustes y toca "Eliminar mi cuenta".'),
            _paragraph(context, 'Si no puedes entrar',
              'Escríbenos a $supportEmail desde el correo de tu cuenta. '
              'No envíes contraseñas ni códigos de acceso.'),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(const ClipboardData(text: supportEmail));
                if (context.mounted) showNotice(context, 'Correo copiado');
              },
              icon: const Icon(Icons.copy), label: const Text('Copiar correo')),
            if (deletionUrl.isNotEmpty) TextButton(
              onPressed: () => _openExternal(context, deletionUrl),
              child: const Text('Abrir página de solicitud')),
          ],
        ]))))));
  }
}

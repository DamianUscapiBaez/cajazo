// Cajazo | Información de privacidad disponible incluso sin Internet.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pos_pro/services/sync/cloud_connection.dart';
import 'package:url_launcher/url_launcher.dart';

const privacyUrl = String.fromEnvironment('CAJAZO_PRIVACY_URL');
const supportEmail = String.fromEnvironment('CAJAZO_SUPPORT_EMAIL');
const deletionUrl = String.fromEnvironment('CAJAZO_DELETION_URL');

Future<void> openPrivacy(BuildContext context) => Navigator.of(context).push<void>(
  MaterialPageRoute(builder: (_) => const PrivacyScreen()),
);

Future<void> openAccountDeletion(BuildContext context) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const AccountDeletionScreen()),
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
        Text('Cajazo · Runia', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 18),
        _paragraph(context, 'Datos de tu negocio',
          'Los productos, ventas, clientes, proveedores, caja, usuarios y fotografías '
          'se guardan en el dispositivo. Las copias y documentos que exportes '
          'pueden contener datos personales; consérvalos en un lugar privado.'),
        _paragraph(context, 'Permisos y servicios',
          'La cámara permite leer códigos y fotografiar productos. Bluetooth permite '
          'imprimir recibos; Android 11 y anteriores pueden solicitar ubicación para '
          'buscar impresoras. Cajazo no usa la ubicación para seguir tus movimientos. '
          'El lector de códigos usa ML Kit, cuyo SDK puede comunicar a Google '
          'información técnica y de diagnóstico.'),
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
          'Puedes solicitar la eliminación de tu cuenta y datos asociados.'),
        if (!cloudConfigured) _paragraph(context, 'Modo local',
          'Esta compilación no habilita cuentas ni copias en Supabase. '
          'Puedes trabajar sin registrarte y sin conexión a Internet.'),
        _paragraph(context, 'Público',
          'Cajazo está dirigido a comerciantes y negocios, no a niños.'),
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
            child: const Text('Solicitar eliminación de cuenta'),
          ),
      ]),
    ),
  );
}

class AccountDeletionScreen extends StatelessWidget {
  const AccountDeletionScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Eliminar mi cuenta')),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: [
      _paragraph(context, 'Solicitud de eliminación',
        'Puedes pedir a Runia la eliminación de tu cuenta Cajazo y sus datos asociados. '
        'Se verificará tu identidad antes de eliminar la cuenta. La solicitud '
        'no elimina datos de forma inmediata; el equipo de soporte debe tramitarla. '
        'No envíes contraseñas ni códigos de acceso.'),
      _paragraph(context, 'Antes de solicitarlo',
        'Si quieres conservar ventas, inventario o clientes, exporta una copia privada. '
        'Las copias que guardaste fuera de Cajazo y los datos locales de este equipo '
        'deben eliminarse también desde el lugar donde los guardaste.'),
      if (supportEmail.isNotEmpty) ...[
        _paragraph(context, 'Correo de soporte', supportEmail),
        OutlinedButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: supportEmail));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Correo copiado')),
              );
            }
          },
          icon: const Icon(Icons.copy),
          label: const Text('Copiar correo'),
        ),
      ],
      if (deletionUrl.isNotEmpty)
        FilledButton.icon(
          onPressed: () => _openExternal(context, deletionUrl),
          icon: const Icon(Icons.open_in_new),
          label: const Text('Abrir página de solicitud'),
        ),
      if (supportEmail.isEmpty && deletionUrl.isEmpty)
        const Text('El contacto de soporte aún no se ha configurado en esta compilación.'),
    ])),
  );
}

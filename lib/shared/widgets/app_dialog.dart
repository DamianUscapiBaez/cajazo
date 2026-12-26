// Único diseño de confirmación de la app. No crees AlertDialog sueltos: usa
// confirmDialog() para preguntar y AppDialog cuando haya contenido propio.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';

import 'app_ui.dart';
import 'cajazo_identity.dart';

/// Pregunta de sí o no. Usa [danger] solo si se borra o anula algo.
Future<bool> confirmDialog(BuildContext context, {
  required String title,
  String? message,
  String action = 'Confirmar',
  String cancel = 'Cancelar',
  bool danger = false,
  IconData? icon,
}) async => await showDialog<bool>(
  context: context,
  builder: (ctx) => AppDialog(
    title: title,
    message: message,
    icon: icon ?? (danger ? Icons.delete_outline : Icons.help_outline),
    danger: danger,
    // Con textos cortos caben lado a lado incluso en celulares angostos.
    buttonsWidth: action.length <= 11 && cancel.length <= 11 ? 230 : 340,
    secondary: OutlinedButton(
      onPressed: () => Navigator.pop(ctx, false), child: Text(cancel)),
    primary: FilledButton(
      style: danger ? dangerButton(ctx) : null,
      onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
  ),
) ?? false;

/// Botón rojo de las acciones que borran o anulan.
ButtonStyle dangerButton(BuildContext context) => FilledButton.styleFrom(
  backgroundColor: Theme.of(context).colorScheme.error,
  foregroundColor: Theme.of(context).colorScheme.onError,
  shape: const KeyShape(edge: Color(0x59000000)),
);

/// Marco común: mismo ancho, icono, márgenes y botones en todas las pantallas.
class AppDialog extends StatelessWidget {
  final String title;
  final String? message;
  final IconData icon;
  final bool danger;
  final Widget? child, secondary;
  final Widget primary;
  final double buttonsWidth, maxWidth;
  const AppDialog({super.key, required this.title, required this.icon,
    required this.primary, this.message, this.danger = false, this.child,
    this.secondary, this.buttonsWidth = 230, this.maxWidth = 420});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: EdgeInsets.symmetric(horizontal: 20,
        vertical: MediaQuery.sizeOf(context).height < 500 ? 8 : 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                ToneIcon(icon, tone: danger ? IconTone.danger : IconTone.primary),
                const SizedBox(width: AppSpace.md),
                Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
              ]),
              if (message != null) ...[
                const SizedBox(height: AppSpace.md),
                Text(message!, style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant)),
              ],
              if (child != null) ...[const SizedBox(height: AppSpace.lg), child!],
              const SizedBox(height: 20),
              if (secondary == null) primary
              else ButtonPair(primary: primary, secondary: secondary!, minWidth: buttonsWidth),
            ],
          ),
        ),
      ),
    );
  }
}

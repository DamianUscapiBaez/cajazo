// GUÍA DE MANTENIMIENTO: Selector común. Recibe texto y callbacks onTap/onAdd; no consulta la base de datos por sí mismo.
// Selector sin borde permanente. El modal recibe las opciones del módulo.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';

import 'app_input.dart';

export 'option_picker.dart' show selectOption;

class AppSelect extends StatelessWidget {
  final String label, value;
  final VoidCallback? onTap, onAdd;
  final Widget? leading;
  final String? addTooltip;
  const AppSelect({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.onAdd,
    this.leading,
    this.addTooltip,
  });
  @override
  Widget build(BuildContext context) {
    final decoration = cleanInputDecoration(context);
    final fill = decoration.fillColor;
    final border = decoration.border;
    final radius = border is OutlineInputBorder
        ? border.borderRadius.resolve(Directionality.of(context))
        : BorderRadius.circular(AppRadius.md);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(label),
        Row(
          children: [
            Expanded(
              child: Material(
                color: fill,
                shape: RoundedRectangleBorder(borderRadius: radius,
                  side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                child: InkWell(
                  borderRadius: radius,
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        if (leading != null) ...[
                          leading!,
                          const SizedBox(width: 9),
                        ],
                        Expanded(
                          child: Text(
                            value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (onAdd != null) ...[
              const SizedBox(width: 8),
              IconButton.filledTonal(
                onPressed: onAdd,
                tooltip: addTooltip ?? 'Agregar',
                icon: const Icon(Icons.add),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

// El selector de opciones vive en option_picker.dart.

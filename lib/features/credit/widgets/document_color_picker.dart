import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';

/// Colores de los documentos PDF: los mismos para cotizaciones y catálogo.
class DocumentColorPicker extends StatelessWidget {
  final int selected;
  final ValueChanged<int>? onChanged;

  /// Si se indica, añade una opción para escribir un color propio.
  final VoidCallback? onCustom;
  const DocumentColorPicker({super.key, required this.selected, this.onChanged, this.onCustom});

  static const _names = ['Índigo', 'Verde', 'Morado', 'Grafito'];

  Widget _dot(BuildContext context, String name, Color? color, bool active, VoidCallback onTap) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(message: name, child: Semantics(
      label: name, selected: active, button: true,
      child: InkResponse(
        onTap: onChanged == null ? null : onTap,
        radius: 26,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 44, height: 44, padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(shape: BoxShape.circle,
            border: Border.all(width: 2, color: active ? cs.primary : Colors.transparent)),
          child: DecoratedBox(
            decoration: BoxDecoration(shape: BoxShape.circle,
              color: color ?? cs.surfaceContainerHigh,
              border: Border.all(color: cs.outlineVariant)),
            child: Icon(active ? Icons.check_rounded : color == null ? Icons.colorize_outlined : null,
              size: 20, color: color == null ? cs.onSurface : Colors.white),
          ),
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final own = !quoteColors.contains(selected);
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final (i, color) in quoteColors.indexed)
        _dot(context, _names[i], Color(color), selected == color, () => onChanged!(color)),
      if (onCustom != null)
        _dot(context, 'Color propio', own ? Color(selected) : null, own, onCustom!),
    ]);
  }
}

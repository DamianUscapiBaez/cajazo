import 'package:flutter/material.dart';

import 'app_select.dart' show AppSelect;
import 'option_picker.dart' show selectOption;

/// Selector común con búsqueda en modal adaptable; escribir no altera el valor
/// seleccionado hasta que se elige una opción válida.
class CompactDropdown extends StatelessWidget {
  final String label, value;
  final List<String> options;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onAdd;
  final String? addTooltip;
  const CompactDropdown({super.key, required this.label, required this.value,
    required this.options, this.onChanged, this.onAdd, this.addTooltip});
  @override
  Widget build(BuildContext context) => AppSelect(
    label: label, value: value.isEmpty ? 'Seleccionar' : value,
    onTap: onChanged == null ? null : () async {
      final result = await selectOption(context, label, options, selected: value);
      if (context.mounted && result != null) onChanged!(result);
    },
    onAdd: onAdd, addTooltip: addTooltip,
  );
}

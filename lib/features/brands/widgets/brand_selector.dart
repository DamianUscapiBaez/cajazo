// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
// Selector de marca: personaliza aquí su estilo, acciones o etiquetas.
import 'package:flutter/material.dart';

import 'package:pos_pro/data/classification_repository.dart';
import 'package:pos_pro/features/classification/widgets/category_modal.dart';
import 'package:pos_pro/shared/widgets/app_select.dart';

class BrandSelector extends StatelessWidget {
  final ClassificationRepository repo;
  final String value;
  final ValueChanged<String> onChanged;
  const BrandSelector({
    super.key,
    required this.repo,
    required this.value,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) => AppSelect(
    label: 'Marca',
    value: value.isEmpty ? 'Sin marca' : value,
    onTap: () async {
      final selected = await selectOption(context, 'Marcas', [
        'Sin marca',
        ...repo.names(ClassificationKind.brand),
        if (value.isNotEmpty) value,
      ], selected: value);
      if (context.mounted && selected != null) onChanged(selected);
    },
    addTooltip: 'Crear marca',
    onAdd: () async {
      final added = await showClassificationEditor(
        context,
        repo,
        ClassificationKind.brand,
      );
      if (context.mounted && added != null) onChanged(added);
    },
  );
}

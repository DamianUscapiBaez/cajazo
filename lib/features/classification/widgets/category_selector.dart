// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
// Selector de clasificación para el formulario de productos.
import 'package:flutter/material.dart';

import 'package:pos_pro/data/classification_repository.dart';
import 'package:pos_pro/shared/widgets/app_select.dart';

import 'category_modal.dart';

class CategorySelector extends StatelessWidget {
  final ClassificationRepository repo;
  final ClassificationKind kind;
  final String value;
  final String? parent;
  final ValueChanged<String> onChanged;

  const CategorySelector({
    super.key,
    required this.repo,
    required this.kind,
    required this.value,
    required this.onChanged,
    this.parent,
  });

  @override
  Widget build(BuildContext context) {
    final isSub = kind == ClassificationKind.subcategory;
    final disabled =
        isSub && !repo.names(ClassificationKind.category).contains(parent);
    final names = disabled
        ? const <String>[]
        : repo.names(kind, parent: parent);
    final fallback = switch (kind) {
      ClassificationKind.category => 'Sin categoría',
      ClassificationKind.subcategory => 'Sin subcategoría',
      ClassificationKind.brand => 'Sin marca',
      ClassificationKind.unit =>
        names.contains('Unidad') ? 'Unidad' : (names.firstOrNull ?? 'Unidad'),
    };
    final options = <String>{fallback, ...names}.toList();
    final current = value.isEmpty ? fallback : value;
    final available = options.contains(current);
    final icon = switch (kind) {
      ClassificationKind.category => Icons.folder_outlined,
      ClassificationKind.subcategory => Icons.account_tree_outlined,
      ClassificationKind.brand => Icons.sell_outlined,
      ClassificationKind.unit => Icons.straighten_outlined,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSelect(
          label: switch (kind) {
            ClassificationKind.category => 'Categoría',
            ClassificationKind.subcategory => 'Subcategoría',
            ClassificationKind.brand => 'Marca',
            ClassificationKind.unit => 'Unidad de medida',
          },
          leading: Icon(
            icon,
            size: 19,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          value: disabled
              ? 'Selecciona una categoría'
              : available
              ? current
              : 'Seleccionar de nuevo',
          onTap: disabled
              ? null
              : () async {
                  final picked = await selectOption(
                    context,
                    kind.title,
                    options,
                    selected: available ? current : null,
                  );
                  if (context.mounted && picked != null) onChanged(picked);
                },
          addTooltip: 'Crear ${kind.singular}',
          onAdd: disabled
              ? null
              : () async {
                  final created = await showClassificationEditor(
                    context,
                    repo,
                    kind,
                    parent: parent,
                  );
                  if (context.mounted && created != null) onChanged(created);
                },
        ),
      ],
    );
  }
}

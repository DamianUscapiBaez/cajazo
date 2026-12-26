// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
// Presentación de una rama. No accede al almacenamiento.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';

enum CategoryAction { addChild, edit, delete }

class CategoryTreeCard extends StatelessWidget {
  final Data category;
  final List<Data> children;
  final int totalChildren, productCount;
  final Map<String, int> childProductCounts;
  final bool expanded, selected, busy;
  final bool showChildren;
  final Set<String> selectedChildren;
  final VoidCallback onToggle, onAdd;
  final ValueChanged<bool> onSelect;
  final void Function(String, bool) onSelectChild;
  final ValueChanged<CategoryAction> onAction;
  final void Function(Data, CategoryAction) onChildAction;

  const CategoryTreeCard({
    super.key,
    required this.category,
    this.showChildren = true,
    required this.children,
    required this.totalChildren,
    required this.productCount,
    required this.childProductCounts,
    required this.expanded,
    required this.selected,
    required this.busy,
    required this.selectedChildren,
    required this.onToggle,
    required this.onAdd,
    required this.onSelect,
    required this.onSelectChild,
    required this.onAction,
    required this.onChildAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final edge = colors.outlineVariant.withValues(alpha: .55);
    final name = category['name'].toString();
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: showChildren ? onToggle : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              child: Row(
                children: [
                  Checkbox(
                    visualDensity: VisualDensity.compact,
                    value: selected,
                    onChanged: busy ? null : (v) => onSelect(v == true),
                  ),
                  if (MediaQuery.sizeOf(context).width >= 360) ...[
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: .09),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Icon(
                        showChildren && expanded
                            ? Icons.folder_open_outlined
                            : Icons.folder_outlined,
                        color: colors.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: theme.textTheme.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          showChildren
                              ? '$productCount productos · $totalChildren subcategorías'
                              : '$productCount productos',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // En celular la acción sigue en el menú y al abrir la categoría.
                  if (showChildren && MediaQuery.sizeOf(context).width >= 420)
                    IconButton(
                      tooltip: 'Agregar subcategoría',
                      onPressed: busy ? null : onAdd,
                      color: colors.primary,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  CategoryActions(
                    enabled: !busy,
                    onSelected: onAction,
                    includeAdd: showChildren,
                  ),
                  if (showChildren)
                    Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                      size: 20,
                      color: colors.onSurfaceVariant,
                    ),
                  const SizedBox(width: 3),
                ],
              ),
            ),
          ),
          if (showChildren && expanded) ...[
            Divider(height: 1, color: edge),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 10, 8, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final child in children)
                    _BranchLine(
                      child: Row(
                        children: [
                          Checkbox(
                            visualDensity: VisualDensity.compact,
                            value: selectedChildren.contains(
                              child['name'].toString(),
                            ),
                            onChanged: busy
                                ? null
                                : (v) => onSelectChild(
                                    child['name'].toString(),
                                    v == true,
                                  ),
                          ),
                          Icon(
                            Icons.subdirectory_arrow_right,
                            color: colors.onSurfaceVariant,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    child['name'].toString(),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '${childProductCounts[child['name'].toString()] ?? 0} productos',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          CategoryActions(
                            enabled: !busy,
                            onSelected: (action) =>
                                onChildAction(child, action),
                          ),
                        ],
                      ),
                    ),
                  if (children.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        totalChildren == 0
                            ? 'Sin subcategorías todavía'
                            : 'No hay subcategorías coincidentes',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: busy ? null : onAdd,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Agregar subcategoría'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BranchLine extends StatelessWidget {
  final Widget child;
  const _BranchLine({required this.child});
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border(
        left: BorderSide(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 1.5,
        ),
      ),
    ),
    child: child,
  );
}

/// Menú de una categoría o subcategoría; igual en ficha y en tabla.
class CategoryActions extends StatelessWidget {
  final bool enabled, includeAdd;
  final ValueChanged<CategoryAction> onSelected;
  const CategoryActions({
    super.key,
    required this.enabled,
    required this.onSelected,
    this.includeAdd = false,
  });
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopupMenuButton<CategoryAction>(
      enabled: enabled,
      tooltip: 'Más opciones',
      onSelected: onSelected,
      itemBuilder: (_) => [
        if (includeAdd)
          const PopupMenuItem(
            value: CategoryAction.addChild,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.add),
              title: Text('Agregar subcategoría'),
            ),
          ),
        const PopupMenuItem(
          value: CategoryAction.edit,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.edit_outlined),
            title: Text('Editar'),
          ),
        ),
        PopupMenuItem(
          value: CategoryAction.delete,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.delete_outline, color: colors.error),
            title: Text('Eliminar', style: TextStyle(color: colors.error)),
          ),
        ),
      ],
    );
  }
}

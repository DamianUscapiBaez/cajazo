// GUÍA DE MANTENIMIENTO: Interfaz del módulo categories. Busca build() o el método que devuelve Widget para cambiar la presentación; revisa los callbacks antes de modificar acciones.
// Coordinador del árbol: búsqueda, expansión, selección y acciones.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/classification_repository.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/crud_scaffold.dart';

import '../../classification/widgets/category_modal.dart';
import '../widgets/category_tree_card.dart';

class CategoriesScreen extends StatefulWidget {
  final ClassificationRepository repo;
  const CategoriesScreen({super.key, required this.repo});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  final search = TextEditingController();
  final expanded = <String>{};
  final selectedCategories = <String>{};
  final selectedChildren = <String>{};
  bool saving = false;
  String filter = '';
  ClassificationRepository get repo => widget.repo;
  bool get showChildren => repo.shop.subcategoriesEnabled;

  @override
  void initState() {
    super.initState();
    // Al entrar, muestra las primeras ramas con contenido.
    final parents = repo
        .rows(ClassificationKind.subcategory)
        .map((row) => row['parent'].toString())
        .toSet();
    expanded.addAll(
      repo
          .rows(ClassificationKind.category)
          .map((row) => row['name'].toString())
          .where(parents.contains)
          .take(2),
    );
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void message(String value) =>
      showNotice(context, value);

  Future<void> editCategory([Data? old]) async {
    final previous = old?['name']?.toString();
    final result = await showClassificationEditor(
      context,
      repo,
      ClassificationKind.category,
      old: old,
    );
    if (!mounted || result == null) return;
    setState(() {
      if (previous != null) expanded.remove(previous);
      expanded.add(result);
      selectedCategories.clear();
      selectedChildren.clear();
    });
    message('${previous == null ? 'Se creó' : 'Se actualizó'} $result');
  }

  Future<void> editChild(String parent, [Data? old]) async {
    if (!repo.shop.subcategoriesEnabled) return;
    final result = await showClassificationEditor(
      context,
      repo,
      ClassificationKind.subcategory,
      old: old,
      parent: parent,
    );
    if (!mounted || result == null) return;
    setState(() {
      expanded.add(parent);
      selectedChildren.clear();
      selectedCategories.clear();
    });
    message('${old == null ? 'Se creó' : 'Se actualizó'} $result');
  }

  Future<void> remove(Set<String> parents, Set<String> children) async {
    final confirmed = await confirmDialog(
      context,
      title: parents.isEmpty
          ? '¿Eliminar ${plural(children.length, 'subcategoría')}?'
          : '¿Eliminar ${plural(parents.length, 'categoría')}'
              '${children.isEmpty ? '' : ' y ${plural(children.length, 'subcategoría')}'}?',
      message: '${parents.isEmpty ? '' : 'También se eliminan sus subcategorías. '}'
          'Los productos, existencias y el Kardex se conservan.',
      action: 'Eliminar',
      danger: true,
    );
    if (!mounted || confirmed != true) return;
    setState(() => saving = true);
    try {
      final ok = await repo.removeTreeSelection(parents, children);
      if (!mounted) return;
      if (ok) {
        setState(() {
          expanded.removeAll(parents);
          selectedCategories.clear();
          selectedChildren.clear();
        });
        message(parents.length + children.length == 1
            ? 'Se eliminó ${[...parents, ...children].first}' : 'Registros eliminados');
      } else {
        message('No se pudo eliminar. Inténtalo de nuevo.');
      }
    } catch (_) {
      if (mounted) message('No se pudo eliminar. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void toggle(Set<String> set, String name, bool value) {
    setState(() {
      if (value) {
        set.add(name);
      } else {
        set.remove(name);
      }
    });
  }

  /// Fila de una categoría; al abrirla muestra sus subcategorías debajo.
  RecordRow _categoryRow(Data row, List<Data> children, int total,
      Map<String, int> counts, Map<String, int> childCounts) {
    final name = '${row['name']}';
    final open = showChildren && (filter.isNotEmpty || expanded.contains(name));
    final products = repo.shop.rows('products').length;
    return RecordRow(
      onTap: !showChildren ? (saving ? null : () => editCategory(row))
          : filter.isNotEmpty ? null : () => toggle(expanded, name, !expanded.contains(name)),
      compact: () => const SizedBox.shrink(),
      cells: () => [
        Checkbox(value: selectedCategories.contains(name),
          onChanged: saving ? null : (v) => toggle(selectedCategories, name, v == true)),
        Row(children: [
          ToneIcon(open ? Icons.folder_open_outlined : Icons.folder_outlined, size: 36),
          const SizedBox(width: 12),
          Expanded(child: CellText(name, strong: true)),
        ]),
        if (showChildren) Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: CellText(total == 0 ? 'Ninguna' : '$total', muted: true)),
          const SizedBox(width: 4),
          Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20),
        ]),
        CellText('${counts[name] ?? 0}', strong: true),
        ShareBar(counts[name] ?? 0, products),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          if (showChildren) IconButton(tooltip: 'Agregar subcategoría',
            onPressed: saving ? null : () => editChild(name),
            icon: const Icon(Icons.add_circle_outline_rounded, size: 22)),
          CategoryActions(enabled: !saving, includeAdd: showChildren, onSelected: (action) {
            switch (action) {
              case CategoryAction.addChild: editChild(name);
              case CategoryAction.edit: editCategory(row);
              case CategoryAction.delete: remove({name}, {});
            }
          }),
        ]),
      ],
      children: !open ? null : () => [for (final child in children) RecordRow(
        onTap: saving ? null : () => editChild(name, child),
        compact: () => const SizedBox.shrink(),
        cells: () => [
          const SizedBox.shrink(),
          Row(children: [
            Checkbox(value: selectedChildren.contains('${child['name']}'),
              onChanged: saving ? null : (v) => toggle(selectedChildren, '${child['name']}', v == true)),
            const SizedBox(width: 8),
            Expanded(child: CellText('${child['name']}')),
          ]),
          const SizedBox.shrink(),
          CellText('${childCounts[child['name']] ?? 0}'),
          ShareBar(childCounts[child['name']] ?? 0, products),
          CategoryActions(enabled: !saving, onSelected: (action) {
            if (action == CategoryAction.edit) editChild(name, child);
            if (action == CategoryAction.delete) remove({}, {'${child['name']}'});
          }),
        ],
      )],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    // Índices calculados una vez por actualización; no se recorre el inventario
    // por cada tarjeta.
    final all = repo.rows(ClassificationKind.category);
    final allChildren = showChildren
        ? repo.rows(ClassificationKind.subcategory)
        : <Data>[];
    final grouped = <String, List<Data>>{};
    final categoryCounts = <String, int>{};
    final childCounts = <String, int>{};
    for (final row in allChildren) {
      grouped.putIfAbsent(row['parent'].toString(), () => []).add(row);
    }
    for (final product in repo.shop.rows('products')) {
      final category = product['category'].toString();
      final child = product['subcategory'].toString();
      categoryCounts.update(category, (n) => n + 1, ifAbsent: () => 1);
      childCounts.update(child, (n) => n + 1, ifAbsent: () => 1);
    }

    bool matches(Data row) =>
        row['name'].toString().toLowerCase().contains(filter);
    List<Data> matchingChildren(Data row) {
      final children = grouped[row['name'].toString()] ?? const <Data>[];
      return matches(row) ? children : children.where(matches).toList();
    }

    final visible = all
        .where((row) => matches(row) || matchingChildren(row).isNotEmpty)
        .toList();
    final visibleParents = visible.map((row) => row['name'].toString()).toSet();
    final visibleChildren = {
      for (final row in visible)
        if (filter.isNotEmpty || expanded.contains(row['name'].toString()))
          ...matchingChildren(row).map((child) => child['name'].toString()),
    };
    final allSelected =
        visibleParents.isNotEmpty &&
        selectedCategories.containsAll(visibleParents) &&
        selectedChildren.containsAll(visibleChildren);
    final selectionCount = selectedCategories.length + selectedChildren.length;
    final allExpanded =
        visibleParents.isNotEmpty && expanded.containsAll(visibleParents);

    return LayoutBuilder(
      builder: (_, bounds) {
        final margins = AppSpace.margins(bounds.maxWidth);
        final wide = AppLayout.fits(bounds.maxWidth - margins.horizontal, RecordTable.minWidth);
        final tools = Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                FilterChip(
                                  label: const Text('Seleccionar visibles'),
                                  selected: allSelected,
                                  onSelected: saving || visible.isEmpty
                                      ? null
                                      : (value) => setState(() {
                                          if (value) {
                                            selectedCategories.addAll(
                                              visibleParents,
                                            );
                                            selectedChildren.addAll(
                                              visibleChildren,
                                            );
                                          } else {
                                            selectedCategories.removeAll(
                                              visibleParents,
                                            );
                                            selectedChildren.removeAll(
                                              visibleChildren,
                                            );
                                          }
                                        }),
                                ),
                                if (showChildren && filter.isEmpty)
                                  TextButton.icon(
                                    onPressed: visible.isEmpty
                                        ? null
                                        : () => setState(() {
                                            if (allExpanded) {
                                              expanded.removeAll(
                                                visibleParents,
                                              );
                                            } else {
                                              expanded.addAll(visibleParents);
                                            }
                                          }),
                                    icon: Icon(
                                      allExpanded
                                          ? Icons.unfold_less
                                          : Icons.unfold_more,
                                      size: 18,
                                    ),
                                    label: Text(
                                      allExpanded
                                          ? 'Contraer todo'
                                          : 'Expandir todo',
                                    ),
                                  ),
                                if (selectionCount > 0) ...[
                                  TextButton.icon(
                                    onPressed: saving
                                        ? null
                                        : () => remove(
                                            Set.of(selectedCategories),
                                            Set.of(selectedChildren),
                                          ),
                                    style: TextButton.styleFrom(
                                      foregroundColor: colors.error,
                                    ),
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                    ),
                                    label: Text('Eliminar ($selectionCount)'),
                                  ),
                                  TextButton(
                                    onPressed: saving
                                        ? null
                                        : () => setState(() {
                                            selectedCategories.clear();
                                            selectedChildren.clear();
                                          }),
                                    child: const Text('Deseleccionar'),
                                  ),
                                ],
                              ],
                            );
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: margins.copyWith(bottom: 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CrudHeader(title: 'Categorías', icon: Icons.folder_outlined,
                      hint: showChildren ? 'Buscar en el árbol' : 'Buscar categoría',
                      createLabel: 'Nueva categoría', count: all.length, controller: search,
                      onCreate: saving ? null : () => editCategory(),
                      onSearch: (value) => setState(() => filter = value.trim().toLowerCase()),
                      filters: wide ? tools : null,
                      note: showChildren ? '${plural(all.length, 'categoría')} y ${plural(allChildren.length, 'subcategoría')}'
                          : plural(all.length, 'categoría')),
                    if (!wide) ...[
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: _Summary(
                            label: 'Categorías',
                            count: all.length,
                            icon: Icons.folder_outlined,
                          ),
                        ),
                        if (showChildren) const SizedBox(width: 10),
                        if (showChildren)
                          Expanded(
                            child: _Summary(
                              label: 'Subcategorías',
                              count: allChildren.length,
                              icon: Icons.account_tree_outlined,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Card(child: Padding(padding: const EdgeInsets.all(14), child: tools)),
                    ],
                    if (saving) const LinearProgressIndicator(),
                    const SizedBox(height: 14),
                    if (visible.isEmpty)
                      Card(child: CajitaEmpty(
                        icon: Icons.folder_off_outlined,
                        title: filter.isEmpty
                            ? 'Crea tu primera categoría'
                            : 'No encontramos coincidencias',
                        action: filter.isEmpty ? FilledButton.icon(
                          onPressed: () => editCategory(),
                          icon: const Icon(Icons.add),
                          label: const Text('Crear categoría')) : null,
                      )),
                  ],
                ),
              ),
            ),
            if (wide) SliverPadding(
              padding: margins.copyWith(top: 0, bottom: 24),
              sliver: SliverToBoxAdapter(child: visible.isEmpty ? const SizedBox.shrink() : RecordTable(
                resetKey: filter,
                columns: [
                  const RecordColumn('', width: 40),
                  const RecordColumn('Categoría', flex: 6),
                  if (showChildren) const RecordColumn('Subcategorías', flex: 3),
                  const RecordColumn('Productos', width: 100, end: true),
                  const RecordColumn('Del inventario', flex: 4),
                  RecordColumn('', width: showChildren ? 100 : 48, end: true),
                ],
                count: visible.length,
                row: (index) => _categoryRow(visible[index], matchingChildren(visible[index]),
                  grouped['${visible[index]['name']}']?.length ?? 0, categoryCounts, childCounts),
              )),
            ) else SliverPadding(
              padding: margins.copyWith(top: 0, bottom: 24),
              sliver: SliverList.builder(
                itemCount: visible.length,
                itemBuilder: (_, index) {
                  final row = visible[index];
                  final name = row['name'].toString();
                  return Padding(
                    key: ValueKey(name),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: CategoryTreeCard(
                      category: row,
                      showChildren: showChildren,
                      children: matchingChildren(row),
                      totalChildren: grouped[name]?.length ?? 0,
                      productCount: categoryCounts[name] ?? 0,
                      childProductCounts: childCounts,
                      // La búsqueda mantiene abiertas las ramas coincidentes.
                      expanded: filter.isNotEmpty || expanded.contains(name),
                      busy: saving,
                      selected: selectedCategories.contains(name),
                      selectedChildren: selectedChildren,
                      onToggle: () {
                        if (filter.isEmpty)
                          toggle(expanded, name, !expanded.contains(name));
                      },
                      onAdd: () => editChild(name),
                      onSelect: (v) => toggle(selectedCategories, name, v),
                      onSelectChild: (child, value) =>
                          toggle(selectedChildren, child, value),
                      onAction: (action) {
                        switch (action) {
                          case CategoryAction.addChild:
                            editChild(name);
                            break;
                          case CategoryAction.edit:
                            editCategory(row);
                            break;
                          case CategoryAction.delete:
                            remove({name}, {});
                            break;
                        }
                      },
                      onChildAction: (child, action) {
                        switch (action) {
                          case CategoryAction.addChild:
                            break;
                          case CategoryAction.edit:
                            editChild(name, child);
                            break;
                          case CategoryAction.delete:
                            remove({}, {child['name'].toString()});
                            break;
                        }
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Summary extends StatelessWidget {
  final String label;
  final int count;
  final IconData icon;
  const _Summary({
    required this.label,
    required this.count,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: theme.colorScheme.primary, size: 20),
            const SizedBox(height: 8),
            Text('$count', style: theme.textTheme.headlineSmall),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

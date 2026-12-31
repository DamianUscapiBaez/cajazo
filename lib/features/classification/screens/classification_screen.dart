// GUÍA DE MANTENIMIENTO: Interfaz del módulo classification. Busca build() o el método que devuelve Widget para cambiar la presentación; revisa los callbacks antes de modificar acciones.
// Lista reusable para los catálogos de clasificación; cada pantalla elige sus acciones.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/classification_repository.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/crud_scaffold.dart';

import '../widgets/category_modal.dart';

class ClassificationScreen extends StatefulWidget {
  final ClassificationRepository repo;
  final ClassificationKind kind;
  final IconData icon;
  final Widget? navigation;
  const ClassificationScreen({
    super.key,
    required this.repo,
    required this.kind,
    required this.icon,
    this.navigation,
  });
  @override
  State<ClassificationScreen> createState() => _ClassificationScreenState();
}

class _ClassificationScreenState extends State<ClassificationScreen> {
  String query = '';
  final selected = <String>{};
  bool busy = false;
  void message(String text) =>
      showNotice(context, text);
  Future<void> edit([Data? old]) async {
    if (widget.kind == ClassificationKind.brand &&
        old?['name'] == 'Sin marca') {
      message('Sin marca es una opción reservada');
      return;
    }
    if (widget.kind == ClassificationKind.subcategory &&
        widget.repo.names(ClassificationKind.category).isEmpty) {
      message('Crea primero una categoría');
      return;
    }
    final value = await showClassificationEditor(
      context,
      widget.repo,
      widget.kind,
      old: old,
    );
    if (mounted && value != null) {
      setState(() => selected.clear());
      message('${old == null ? 'Se creó' : 'Se actualizó'} $value');
    }
  }

  Future<void> remove(Set<String> chosen) async {
    final issue = widget.repo.deletionIssue(widget.kind, chosen);
    if (issue != null) {
      message(issue);
      return;
    }
    final confirmed = await confirmDialog(
      context,
      title: '¿Eliminar ${chosen.length == 1 ? chosen.first : '${chosen.length} registros'}?',
      message: 'Los productos y movimientos se conservan.',
      action: 'Eliminar',
      danger: true,
    );
    if (confirmed != true || !mounted) return;
    setState(() => busy = true);
    try {
      final ok = await widget.repo.remove(widget.kind, chosen);
      if (mounted && ok) {
        setState(() => selected.clear());
        message(chosen.length == 1 ? 'Se eliminó ${chosen.first}' : 'Registros eliminados');
      }
      if (mounted && !ok) message('No se pudo eliminar');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool get allowsBatch =>
      widget.kind == ClassificationKind.category ||
      widget.kind == ClassificationKind.subcategory;
  Widget _check(Data row) => Checkbox(
                              value: selected.contains(row['name']),
                              onChanged: busy
                                  ? null
                                  : (v) => setState(() {
                                      final n = row['name'].toString();
                                      if (v == true) {
                                        selected.add(n);
                                      } else {
                                        selected.remove(n);
                                      }
                                    }),
                            );

  Widget _menu(Data row) => PopupMenuButton<String>(
                        enabled: !busy,
                        tooltip: 'Opciones',
                        onSelected: (action) {
                          if (action == 'edit') {
                            edit(row);
                          } else {
                            remove({row['name'].toString()});
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Editar')),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Eliminar'),
                          ),
                        ],
                      );

  @override
  Widget build(BuildContext context) {
    final rows = widget.repo
        .rows(widget.kind)
        .where(
          (r) =>
              '${r['name']} ${r['parent'] ?? ''}'.toLowerCase().contains(query),
        )
        .toList();
    final counts = <String, int>{};
    final products = widget.repo.shop.rows('products');
    for (final product in products) {
      final name = product[widget.kind.field]?.toString() ?? '';
      counts.update(name, (count) => count + 1, ifAbsent: () => 1);
    }
    final visible = rows.map((r) => r['name'].toString()).toSet();
    return LayoutBuilder(
      builder: (_, box) {
        final margins = AppSpace.margins(box.maxWidth);
        return ListView(
        padding: margins,
        children: [
          CrudHeader(title: widget.kind.title,
            hint: 'Buscar ${widget.kind.title.toLowerCase()}',
            createLabel: 'Nueva ${widget.kind.singular}', icon: widget.icon,
            count: widget.repo.rows(widget.kind).length,
            onCreate: busy ? null : () => edit(),
            onSearch: (v) => setState(() => query = v.trim().toLowerCase()),
            filters: !allowsBatch ? null : Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                    label: const Text('Seleccionar visibles'),
                    selected:
                        visible.isNotEmpty && selected.containsAll(visible),
                    onSelected: busy || visible.isEmpty
                        ? null
                        : (v) => setState(() {
                            if (v) {
                              selected.addAll(visible);
                            } else {
                              selected.removeAll(visible);
                            }
                          }),
                  ),
                  if (selected.isNotEmpty)
                    TextButton.icon(
                      onPressed: busy ? null : () => remove(Set.of(selected)),
                      icon: const Icon(Icons.delete_outline),
                      label: Text('Eliminar (${selected.length})'),
                    ),
                ],
              )),
          const SizedBox(height: 12),
          if (widget.navigation != null) ...[widget.navigation!, const SizedBox(height: 12)],
          const SizedBox(height: 12),
          if (rows.isEmpty)
            Card(child: CajitaEmpty(
              icon: widget.icon,
              title: 'No hay registros para mostrar',
              detail: query.isEmpty ? 'Crea el primero con el botón de arriba.'
                  : 'Prueba con otra búsqueda.',
            )),
          if (rows.isNotEmpty) RecordTable(
            resetKey: query,
            columns: [
              if (allowsBatch) const RecordColumn('', width: 44),
              const RecordColumn('Nombre', flex: 5),
              if (widget.kind == ClassificationKind.subcategory)
                const RecordColumn('Categoría', flex: 3),
              const RecordColumn('Productos', width: 100, end: true),
              const RecordColumn('Del inventario', flex: 4),
              const RecordColumn('', width: 48, end: true),
            ],
            compactLayout: (items) => tiles(items, max: 2, min: 340),
            count: rows.length,
            row: (i) {
              final row = rows[i];
              final count = counts[row['name']] ?? 0;
              return RecordRow(
                onTap: busy ? null : () => edit(row),
                cells: () => [
                  if (allowsBatch) _check(row),
                  Row(children: [
                    ToneIcon(widget.icon, size: 36), const SizedBox(width: 12),
                    Expanded(child: CellText('${row['name']}', strong: true)),
                  ]),
                  if (widget.kind == ClassificationKind.subcategory) CellText('${row['parent']}', muted: true),
                  CellText('$count', strong: true),
                  ShareBar(count, products.length),
                  _menu(row),
                ],
                compact: () => Card(
                    child: ListTile(
                      leading: allowsBatch
                          ? _check(row)
                          : ToneIcon(widget.icon),
                      title: Text(
                        row['name'].toString(),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        widget.kind == ClassificationKind.subcategory
                            ? row['parent'].toString()
                            : plural(counts[row['name']] ?? 0, 'producto'),
                      ),
                      onTap: busy ? null : () => edit(row),
                      trailing: _menu(row),
                    ),
                  ),
              );
            },
          ),
        ],
      );
      },
    );
  }
}

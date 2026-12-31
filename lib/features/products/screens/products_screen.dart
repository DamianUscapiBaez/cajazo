// GUÍA DE MANTENIMIENTO: Listado compartido por Productos, Inventario y Alertas. query y category filtran; los callbacks delegan las acciones al coordinador.
// Pantalla independiente: estado local de filtros y paginación; recibe operaciones.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/products/widgets/product_card.dart';
import 'package:pos_pro/features/products/widgets/product_table.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/register_ui.dart';

class ProductsScreen extends StatefulWidget {
  final Shop shop;
  final bool inventory, alert;
  final Future<bool> Function(Set<String>, bool) onBulk;
  final ValueChanged<Data> onEntry, onExit;
  final Future<void> Function(Data, Data)? onLotEdit;
  final VoidCallback onNew, onReceive, onImport, onExport;
  final VoidCallback? onKardex;
  final ValueChanged<Data> onEdit,
      onStock,
      onHistory,
      onPhoto,
      onRestore,
      onRetire,
      onReactivate;
  const ProductsScreen({
    super.key,
    required this.shop,
    this.inventory = false,
    this.alert = false,
    this.onKardex,
    this.onLotEdit,
    required this.onNew,
    required this.onReceive,
    required this.onImport,
    required this.onExport,
    required this.onEdit,
    required this.onStock,
    required this.onHistory,
    required this.onPhoto,
    required this.onRestore,
    required this.onRetire,
    required this.onReactivate,
    required this.onBulk,
    required this.onEntry,
    required this.onExit,
  });
  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  String query = '', category = '';
  int limit = 12;
  String filter = 'Todos', order = 'Nombre';
  final selected = <String>{};
  bool selecting = false;
  static const _states = ['Todos', 'Stock bajo', 'Con vencimiento', 'Sin vencimiento'];
  static const _tones = {'Stock bajo': StatusTone.warning, 'Con vencimiento': StatusTone.info};
  @override
  Widget build(BuildContext context) {
    final shop = widget.shop;
    final pool = (widget.alert ? shop.alerts : shop.rows('products')).where((p) => query.isEmpty ||
      "${productDisplayName(p)} ${p['sku']} ${productCodes(p).join(' ')} ${p['brand']} ${p['description']}"
          .toLowerCase().contains(query)).toList();
    bool inState(Data p, String state) => switch (state) {
      'Stock bajo' => number(p['stock']) <= number(p['min']),
      'Con vencimiento' => hasExpiry(p),
      'Sin vencimiento' => !hasExpiry(p),
      _ => true,
    };
    bool inCategory(Data p) => category.isEmpty || p['category'] == category;
    final list = pool.where((p) => inCategory(p) && inState(p, filter)).toList();
    // Se cuentan productos, no variantes: igual que en la lista.
    int distinct(Iterable<Data> items) => {for (final p in items)
      widget.inventory && !widget.alert ? productGroup(p) : '${p['sku']}'}.length;
    final stateCounts = {for (final state in _states)
      state: distinct(pool.where((p) => inCategory(p) && inState(p, state)))};
    final byCategory = <String, List<Data>>{};
    for (final p in pool) {
      if (!inState(p, filter)) continue;
      byCategory.putIfAbsent('', () => []).add(p);
      byCategory.putIfAbsent('${p['category'] ?? 'Sin categoría'}', () => []).add(p);
    }
    final categoryCounts = {for (final e in byCategory.entries) e.key: distinct(e.value)};
    final categoryNames = [for (final name in {'', 'Sin categoría', ...shop.names('categories')})
      if (name.isEmpty || name == category || categoryCounts.containsKey(name)) name];
    // El nombre en minúsculas se calcula una vez por producto, no en cada comparación.
    final names = Map<Data, String>.identity();
    if (order == 'Nombre') {
      for (final p in list) { names[p] = '${p['name']}'.toLowerCase(); }
    }
    list.sort(
      (a, b) => switch (order) {
        'Stock' => number(a['stock']).compareTo(number(b['stock'])),
        'Precio' => number(a['price']).compareTo(number(b['price'])),
        _ => names[a]!.compareTo(names[b]!),
      },
    );
    String groupKey(Data p) {
      return productGroup(p);
    }
    final grouped = <String, List<Data>>{};
    final familyCounts = <String, int>{};
    for (final p in shop.rows('products')) {
      if (p['archived'] == true) continue;
      final key = groupKey(p);
      familyCounts[key] = (familyCounts[key] ?? 0) + 1;
    }
    final familyKeys = widget.inventory && !widget.alert
        ? familyCounts.keys.where((k) => familyCounts[k]! > 1).toSet()
        : <String>{};
    for (final p in list) {
      final key = widget.inventory && !widget.alert ? groupKey(p) : '${p['sku']}';
      grouped.putIfAbsent(key, () => <Data>[]).add(p);
    }
    final groups = grouped.values.toList();
    ProductCard productCard(Data p, {bool child = false}) => ProductCard(
                        child: child,
                        key: ValueKey(p['sku']),
                        shop: shop,
                        product: p,
                        inventory: widget.inventory,
                        alert: widget.alert,
                        selecting: selecting,
                        selected: selected.contains(p['sku']),
                        onSelect: (v) => setState(() {
                          if (v) {
                            selected.add('${p['sku']}');
                          } else {
                            selected.remove(p['sku']);
                          }
                        }),
                        onLotEdit: widget.onLotEdit == null ? null : (lot) async { await widget.onLotEdit!(p, lot); if (mounted) setState(() {}); },
                        onEntry: () => widget.onEntry(p),
                        onExit: () => widget.onExit(p),
                        onEdit: () => widget.onEdit(p),
                        onStock: () => widget.onStock(p),
                        onHistory: () => widget.onHistory(p),
                        onPhoto: () => widget.onPhoto(p),
                        onRestore: () => widget.onRestore(p),
                        onRetire: () => widget.onRetire(p),
                        onReactivate: () => widget.onReactivate(p),
                      );
    return LayoutBuilder(
      builder: (_, box) {
        final margins = AppSpace.margins(box.maxWidth);
        final contentWidth = box.maxWidth - margins.horizontal;
        final table = AppLayout.fits(contentWidth, 940);
        final count = box.maxWidth < 640 ? 1 : ((contentWidth + 14) / 430).floor().clamp(1, 3);
        final width = (contentWidth - (count - 1) * 14) / count;
        final mobile = !AppLayout.fits(box.maxWidth, 600);
        final receive = widget.alert;
        final finder = TextField(
                decoration: const InputDecoration(
                  hintText: 'Nombre, marca o código de barras',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) => setState(() {
                  query = v.trim().toLowerCase();
                  limit = 12;
                }),
              );
        final categories = FilterBar(
                options: categoryNames,
                counts: categoryCounts,
                selected: category,
                labelOf: (name) => name.isEmpty ? 'Todas' : name,
                onSelected: (name) => setState(() {
                  category = name;
                  limit = 12;
                }),
              );
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: mobile && !selecting
              ? FloatingActionButton.extended(
                  heroTag: 'products-action',
                  onPressed: receive ? widget.onReceive : widget.onNew,
                  icon: Icon(receive ? Icons.qr_code_scanner : Icons.add),
                  label: Text(receive ? 'Ingresar stock' : 'Nuevo producto'),
                )
              : null,
          body: ListView(
            padding: mobile ? margins.copyWith(bottom: 100) : margins,
            children: [
              if (mobile) ...[
                CajitaIntro(icon: widget.alert ? Icons.notifications_active_outlined : Icons.inventory_2_outlined,
                  title: widget.alert ? 'Revisar existencias' : 'Control de productos',
                  detail: plural(groups.length, 'resultado'),
                  tone: widget.alert ? IconTone.amber : IconTone.aqua),
                const SizedBox(height: 16),
              ],
              if (mobile && !widget.inventory && !widget.alert)
                Align(
                  alignment: Alignment.centerRight,
                  child: PopupMenuButton<int>(
                    tooltip: 'Herramientas',
                    icon: const Icon(Icons.more_horiz),
                    onSelected: (v) {
                      if (v == 0)
                        widget.onImport();
                      else if (v == 1)
                        widget.onExport();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 0, child: Text('Importar CSV')),
                      PopupMenuItem(value: 1, child: Text('Excel / CSV')),
                    ],
                  ),
                ),
              if (mobile) ...[
              finder,
              if (widget.inventory) ...[
                const SizedBox(height: 12),
                ButtonGrid(children: [
                  StackedButton(icon: Icons.qr_code_scanner, label: 'Escanear', onPressed: widget.onReceive),
                  StackedButton(icon: Icons.upload_file, label: 'Importar', onPressed: widget.onImport),
                  if (widget.onKardex != null)
                    StackedButton(icon: Icons.swap_vert_rounded, label: 'Kardex', onPressed: widget.onKardex),
                ]),
              ],
              const SizedBox(height: 12),
              categories,
              const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        plural(groups.length, 'producto'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Filtros y orden',
                      icon: const Icon(Icons.tune),
                      onPressed: () => _showFilters(context, stateCounts),
                    ),
                    if (!widget.alert)
                      PopupMenuButton<String>(
                        tooltip: 'Opciones',
                        onSelected: (v) async {
                          if (v == 'new') widget.onNew();
                          if (v == 'export') widget.onExport();
                          if (v == 'select')
                            setState(() {
                              selecting = true;
                              selected.clear();
                            });
                          if (v == 'delete' &&
                              await widget.onBulk(
                                shop
                                    .rows('products')
                                    .map((p) => '${p['sku']}')
                                    .toSet(),
                                true,
                              ) &&
                              mounted)
                            setState(() {
                              selected.clear();
                              selecting = false;
                            });
                        },
                        itemBuilder: (_) => [
                          if (widget.inventory)
                            const PopupMenuItem(
                              value: 'export',
                              child: Text('Exportar inventario'),
                            ),
                          if (list.isNotEmpty)
                            const PopupMenuItem(
                              value: 'select',
                              child: Text('Seleccionar productos'),
                            ),
                          if (shop.rows('products').isNotEmpty)
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('Eliminar todos'),
                            ),
                        ],
                      ),
                  ],
                )
              ] else ...[
                // Escritorio: buscador y acciones en una línea; filtros debajo.
                PageTools(search: finder, note: plural(groups.length, 'producto'), actions: [
                  if (widget.inventory && widget.onKardex != null)
                    OutlinedButton.icon(onPressed: widget.onKardex,
                      icon: const Icon(Icons.swap_vert_rounded, size: 19), label: const Text('Kardex')),
                  if (!widget.alert) OutlinedButton.icon(onPressed: widget.onReceive,
                    icon: const Icon(Icons.qr_code_scanner, size: 19), label: const Text('Ingresar stock')),
                  widget.alert
                      ? FilledButton.icon(onPressed: widget.onReceive,
                          icon: const Icon(Icons.qr_code_scanner), label: const Text('Ingresar stock'))
                      : FilledButton.icon(onPressed: widget.onNew,
                          icon: const Icon(Icons.add), label: const Text('Nuevo producto')),
                  if (!widget.alert) PopupMenuButton<String>(
                    tooltip: 'Más opciones',
                    onSelected: (v) async {
                      if (v == 'import') widget.onImport();
                      if (v == 'export') widget.onExport();
                      if (v == 'select') setState(() { selecting = !selecting; selected.clear(); });
                      if (v == 'delete' && await widget.onBulk(
                          shop.rows('products').map((p) => '${p['sku']}').toSet(), true) && mounted) {
                        setState(() { selected.clear(); selecting = false; });
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'import', child: Text('Importar CSV')),
                      const PopupMenuItem(value: 'export', child: Text('Exportar Excel / CSV')),
                      if (list.isNotEmpty)
                        const PopupMenuItem(value: 'select', child: Text('Seleccionar productos')),
                      if (shop.rows('products').isNotEmpty)
                        const PopupMenuItem(value: 'delete', child: Text('Eliminar todos')),
                    ],
                  ),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  FilterMenu(
                    icon: Icons.category_outlined, label: 'Categoría',
                    value: category, neutral: '', options: categoryNames, counts: categoryCounts,
                    labelOf: (name) => name.isEmpty ? 'Todas' : name,
                    onSelected: (name) => setState(() { category = name; limit = 12; }),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: FilterBar(
                    options: _states, selected: filter, counts: stateCounts, tones: _tones,
                    onSelected: (v) => setState(() { filter = v; limit = 12; }),
                  )),
                  const SizedBox(width: 12),
                  if (category.isNotEmpty || filter != 'Todos') IconButton(
                    tooltip: 'Quitar filtros',
                    onPressed: () => setState(() { category = ''; filter = 'Todos'; limit = 12; }),
                    icon: const Icon(Icons.filter_alt_off_outlined)),
                  FilterMenu(
                    icon: Icons.sort_rounded, label: 'Orden',
                    value: order, neutral: 'Nombre', options: const ['Nombre', 'Stock', 'Precio'],
                    onSelected: (v) => setState(() { order = v; limit = 12; }),
                  ),
                ]),
              ],
              if (selecting)
                Card(
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Cancelar selección',
                        onPressed: () => setState(() {
                          selecting = false;
                          selected.clear();
                        }),
                        icon: const Icon(Icons.close),
                      ),
                      Expanded(child: Text('${selected.length} seleccionados')),
                      IconButton(
                        tooltip: 'Seleccionar filtrados',
                        onPressed: () => setState(
                          () => selected.addAll(list.map((p) => '${p['sku']}')),
                        ),
                        icon: const Icon(Icons.select_all),
                      ),
                      IconButton(
                        tooltip: 'Eliminar seleccionados',
                        onPressed: selected.isEmpty
                            ? null
                            : () async {
                                if (await widget.onBulk(
                                      Set.of(selected),
                                      false,
                                    ) &&
                                    mounted)
                                  setState(() {
                                    selected.clear();
                                    selecting = false;
                                  });
                              },
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              if (list.isEmpty)
                Card(child: CajitaEmpty(
                  icon: widget.alert
                      ? Icons.notifications_none : Icons.inventory_2_outlined,
                  title: widget.alert
                      ? 'Sin alertas'
                      : shop.rows('products').isEmpty
                      ? 'Tu inventario empieza aquí'
                      : 'No encontramos productos',
                  detail: widget.alert
                      ? 'Todas tus existencias están en orden.'
                      : shop.rows('products').isEmpty
                      ? 'Registra tu primer producto para gestionar sus existencias.'
                      : 'Prueba otra búsqueda o cambia los filtros.',
                  action: !widget.alert && shop.rows('products').isEmpty
                      ? FilledButton.icon(
                          onPressed: widget.onNew,
                          icon: const Icon(Icons.add),
                          label: const Text('Crear producto'),
                        )
                      : category.isNotEmpty || filter != 'Todos'
                      ? OutlinedButton(
                          onPressed: () => setState(() {
                            category = '';
                            filter = 'Todos';
                            limit = 12;
                          }),
                          child: const Text('Limpiar filtros'),
                        )
                      : null,
                )),
              if (table && groups.isNotEmpty)
                ProductTable(
                  groups: groups,
                  resetKey: '$query|$category|$filter|$order',
                  isFamily: (group) => group.length > 1 || familyKeys.contains(groupKey(group.first)),
                  cardOf: (p) => productCard(p),
                  openAll: query.isNotEmpty || selecting,
                )
              else Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  for (final (i, group) in groups.take(limit).indexed)
                    SizedBox(width: width, child: Appear(key: ValueKey('$category#$i'), index: i, child: group.length == 1 && !familyKeys.contains(groupKey(group.first))
                      ? productCard(group.first)
                      : Card(
                          clipBehavior: Clip.antiAlias,
                          child: ExpansionTile(
                            key: PageStorageKey('family-${groupKey(group.first)}'),
                            initiallyExpanded: query.isNotEmpty || selecting,
                            leading: const ToneIcon(Icons.layers_outlined, tone: IconTone.aqua),
                            title: Text('${group.first['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text(plural(group.length, 'variante')),
                            childrenPadding: EdgeInsets.zero,
                            children: [for (final p in group) ...[
                              const Divider(height: 1), productCard(p, child: true),
                            ]],
                          ),
                        ))),
                ],
              ),
              if (!table && groups.length > limit)
                Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: OutlinedButton(
                    onPressed: () => setState(() => limit += 24),
                    child: Text('Ver más · ${groups.length - limit} restantes'),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  // El filtro se edita localmente y se aplica solo al confirmar.
  Future<void> _showFilters(BuildContext context, Map<String, int> counts) async {
    var nextFilter = filter;
    var nextOrder = order;
    final applied = await showModalBottomSheet<bool>(
      context: context,
      sheetAnimationStyle: quickSheet,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (_, update) => SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Filtros y orden',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 20),
                  _options('Existencias', _states, nextFilter,
                    (v) => update(() => nextFilter = v), counts),
                  const SizedBox(height: 12),
                  _options('Ordenar por', const ['Nombre', 'Stock', 'Precio'], nextOrder,
                    (v) => update(() => nextOrder = v)),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(sheetContext, true),
                      child: const Text('Aplicar filtros'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (applied == true && mounted)
      setState(() {
        filter = nextFilter;
        order = nextOrder;
        limit = 12;
      });
  }

  /// Opciones de la hoja de filtros en celular: una por fila, con su marca.
  Widget _options(String title, List<String> options, String value,
      ValueChanged<String> onPick, [Map<String, int>? counts]) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
      for (final option in options) ListTile(
        dense: true,
        selected: option == value,
        leading: Icon(option == value
            ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded),
        title: Text(option, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        trailing: counts == null ? null : Text('${counts[option] ?? 0}'),
        onTap: () => onPick(option)),
    ]),
  );
}

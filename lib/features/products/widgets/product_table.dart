// Inventario en escritorio: una fila por producto y variantes desplegables.
// Usa los mismos callbacks que ProductCard; no modifica datos por sí misma.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/variants/screens/variants_screen.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajita_identity.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';

import 'product_card.dart';

class ProductTable extends StatefulWidget {
  /// Cada grupo es un producto suelto o las variantes de un mismo producto.
  final List<List<Data>> groups;
  final bool Function(List<Data>) isFamily;
  final ProductCard Function(Data) cardOf;

  /// Muestra las variantes abiertas al buscar o seleccionar.
  final bool openAll;
  final Object? resetKey;
  const ProductTable({super.key, required this.groups, required this.isFamily,
    required this.cardOf, this.openAll = false, this.resetKey});

  @override
  State<ProductTable> createState() => _ProductTableState();
}

class _ProductTableState extends State<ProductTable> {
  final families = <String>{}, lots = <String>{};
  void flip(Set<String> set, String key) =>
      setState(() => set.contains(key) ? set.remove(key) : set.add(key));

  @override
  Widget build(BuildContext context) => RecordTable(
    columns: const [
      RecordColumn('Producto', flex: 6),
      RecordColumn('Categoría', flex: 3),
      RecordColumn('Precio', width: 120, end: true),
      RecordColumn('Stock', width: 112, end: true),
      RecordColumn('Estado', flex: 3),
      RecordColumn('Lotes', width: 84),
      RecordColumn('', width: 148, end: true),
    ],
    resetKey: widget.resetKey,
    count: widget.groups.length,
    row: (i) => widget.isFamily(widget.groups[i])
        ? _family(widget.groups[i]) : _product(widget.groups[i].first),
  );

  RecordRow _family(List<Data> group) {
    final key = productGroup(group.first);
    final open = widget.openAll || families.contains(key);
    final prices = [for (final p in group) cents(p['price'])]..sort();
    final alerts = group.where((p) => widget.cardOf(p).shop.warning(p).isNotEmpty).length;
    return RecordRow(
      onTap: widget.openAll ? null : () => flip(families, key),
      children: !open ? null : () => [for (final p in group) _product(p, child: true)],
      compact: () => const SizedBox.shrink(),
      cells: () => [
        _title(
          const ToneIcon(Icons.layers_outlined, size: 40),
          '${group.first['name']}', plural(group.length, 'variante')),
        CellText('${group.first['category'] ?? 'Sin categoría'}', muted: true),
        CellText(prices.first == prices.last ? money(prices.first)
            : 'Desde ${money(prices.first)}', strong: true),
        CellText(qty(group.fold<num>(0, (sum, p) => sum + number(p['stock'])))),
        alerts == 0 ? const SizedBox.shrink()
            : StatusPill('$alerts por revisar', tone: StatusTone.warning),
        const SizedBox.shrink(),
        Padding(padding: const EdgeInsets.all(12),
          child: Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded)),
      ],
    );
  }

  Widget _title(Widget leading, String name, String detail, {double indent = 0}) => Padding(
    padding: EdgeInsets.only(left: indent),
    child: Row(children: [
      leading,
      const SizedBox(width: AppSpace.md),
      Expanded(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CellText(name, strong: true),
          if (detail.isNotEmpty) CellText(detail, muted: true),
        ],
      )),
    ]),
  );

  RecordRow _product(Data p, {bool child = false}) {
    final card = widget.cardOf(p);
    final code = '${p['sku']}';
    final archived = p['archived'] == true;
    final warning = card.shop.warning(p);
    final active = productLots(p).where((l) => number(l['cantidad']) > 0).length;
    final hasLots = card.inventory && tracksLots(p);
    final variant = variantSummary(card.shop, p);
    return RecordRow(
      onTap: card.selecting ? () => card.onSelect?.call(!card.selected) : card.onEdit,
      compact: () => card,
      cells: () => [
        _title(
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (card.selecting) Checkbox(value: card.selected,
              onChanged: (v) => card.onSelect?.call(v == true)),
            photo(p, size: 40),
          ]),
          '${p['name']}',
          child && variant.isNotEmpty ? variant : commercialCodes(p).join(' · '),
          indent: child ? 24 : 0),
        CellText('${p['category'] ?? 'Sin categoría'}', muted: true),
        CellText(money(cents(p['price'])), strong: true),
        CellText('${p['stock']} ${p['unit']}'),
        archived || warning.isNotEmpty ? StatusPill(archived ? 'Archivado' : warning,
          tone: archived ? StatusTone.neutral
              : number(p['stock']) <= 0 ? StatusTone.danger : StatusTone.warning)
          : const SizedBox.shrink(),
        !hasLots ? const SizedBox.shrink() : TextButton(
          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
          onPressed: () => flip(lots, code),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('$active'),
            Icon(lots.contains(code) ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20),
          ])),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          if (card.inventory || card.alert) ...[
            IconButton(tooltip: 'Entrada de stock', onPressed: archived ? null : card.onEntry,
              icon: const Icon(Icons.add_circle_outline_rounded, size: 22)),
            IconButton(tooltip: 'Salida de stock', onPressed: archived ? null : card.onExit,
              icon: const Icon(Icons.remove_circle_outline_rounded, size: 22)),
          ],
          ProductMenu(card),
        ]),
      ],
      expanded: !hasLots || !lots.contains(code) ? null : () => Padding(
        padding: const EdgeInsets.fromLTRB(68, 0, 16, 12),
        child: Align(alignment: Alignment.centerLeft, child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640), child: ProductLots(card)))),
    );
  }
}

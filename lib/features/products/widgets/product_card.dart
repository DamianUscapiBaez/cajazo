// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
// Tarjeta visual de producto. No modifica la base de datos por sí misma.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/variants/screens/variants_screen.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';

class ProductCard extends StatelessWidget {
  final Shop shop;
  final Data product;
  final bool inventory, alert;
  final bool selecting, selected;

  /// Variante dentro de su producto: sin marco propio ni datos repetidos.
  final bool child;
  final ValueChanged<bool>? onSelect;
  final VoidCallback? onEntry, onExit;
  final ValueChanged<Data>? onLotEdit;
  final VoidCallback onEdit,
      onStock,
      onHistory,
      onPhoto,
      onRestore,
      onRetire,
      onReactivate;
  const ProductCard({
    super.key,
    required this.shop,
    required this.product,
    required this.inventory,
    required this.alert,
    required this.onEdit,
    required this.onStock,
    required this.onHistory,
    required this.onPhoto,
    required this.onRestore,
    required this.onRetire,
    required this.onReactivate,
    this.selecting = false,
    this.child = false,
    this.selected = false,
    this.onSelect,
    this.onLotEdit,
    this.onEntry,
    this.onExit,
  });
  @override
  Widget build(BuildContext context) {
    final p = product;
    final scheme = Theme.of(context).colorScheme;
    final archived = p['archived'] == true;
    final warning = shop.warning(p);
    final variant = variantSummary(shop, p);
    final stock = number(p['stock']);
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final detail = [
      if (!child) '${p['category'] ?? 'Sin categoría'}',
      if (!child && variant.isNotEmpty) variant,
      ...commercialCodes(p),
    ].join(', ');
    final body = InkWell(
        onTap: selecting ? () => onSelect?.call(!selected) : onEdit,
        child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (selecting)
                  Checkbox(value: selected, onChanged: (v) => onSelect?.call(v == true)),
                Expanded(
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        photo(p, size: 56),
                        const SizedBox(width: 10),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(child && variant.isNotEmpty ? variant : '${p['name']}',
                              maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium),
                            if (detail.isNotEmpty)
                              Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: muted),
                            const SizedBox(height: 4),
                            // Precio y stock bajan de línea si no caben juntos.
                            Wrap(spacing: 10, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                              Text(money(cents(p['price'])),
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700)),
                              Text('${p['stock']} ${p['unit'] == 'Unidad' && stock != 1 ? 'unidades' : '${p['unit']}'.toLowerCase()}',
                                style: warning.isEmpty ? muted : muted?.copyWith(color: scheme.error)),
                            ]),
                          ],
                        )),
                      ],
                    ),
                ),
                ProductMenu(this),
              ],
            ),
            if (archived || warning.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: StatusPill(
                    archived ? 'Archivado' : warning,
                    tone: archived ? StatusTone.neutral
                        : number(p['stock']) <= 0 ? StatusTone.danger : StatusTone.warning,
                  ),
                ),
              ),
            if (inventory && tracksLots(p)) ...[
              ExpansionTile(
                key: PageStorageKey('lots-${p['sku']}'),
                initiallyExpanded: false,
                dense: true,
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 4),
                title: Text('Lotes (${productLots(p).where((l) => number(l['cantidad']) > 0).length})', style: Theme.of(context).textTheme.titleSmall),
                children: [
                  ProductLots(this),
                ],
              ),
            ],
            if (inventory || alert) const SizedBox(height: 12),
            if (inventory || alert)
              // Kardex y Eliminar están en el menú de tres puntos.
              Row(children: [
                Expanded(child: OutlinedButton.icon(onPressed: archived ? null : onExit,
                  icon: const Icon(Icons.remove, size: 19), label: const Text('Salida'))),
                const SizedBox(width: AppSpace.sm),
                Expanded(child: OutlinedButton.icon(onPressed: archived ? null : onEntry,
                  icon: const Icon(Icons.add, size: 19), label: const Text('Entrada'))),
              ]),
            if (!inventory && !alert)
              OutlinedButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Editar'),
              ),
          ],
        ),
      ),
    );
    return child ? body : Card(clipBehavior: Clip.antiAlias, child: body);
  }
}

/// Lotes con existencias. Tocar uno permite corregirlo.
class ProductLots extends StatelessWidget {
  final ProductCard card;
  const ProductLots(this.card, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = card.product;
    final scheme = Theme.of(context).colorScheme;
    final onLotEdit = card.onLotEdit;
    final selecting = card.selecting;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final l in productLots(p).where((l) => number(l['cantidad']) > 0))
          Padding(padding: const EdgeInsets.only(bottom: 6), child: Material(
            color: scheme.surfaceContainerHighest.withValues(alpha: .5),
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: ListTile(dense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              onTap: onLotEdit == null || selecting ? null : () => onLotEdit(l),
              title: Text('#${l['numeroLote']} · ${l['cantidad']} ${p['unit']}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Vence: ${lotDisplayDate(l['fechaVencimiento'])}', style: TextStyle(color: lotExpired(l) || lotExpiringSoon(l) ? scheme.error : scheme.onSurfaceVariant)),
                if (lotExpired(l) || lotExpiringSoon(l)) Text(lotExpired(l) ? 'Vencido' : 'Próximo a vencer', style: TextStyle(color: scheme.error)),
                Text('${money(number(l['costoUnitario']))} · Ingreso: ${lotDisplayDate(l['fechaIngreso'])}'),
              ]), trailing: Icon(Icons.edit_outlined, size: 18, color: scheme.primary),
            ),
          )),
        if (lotUnits(p['stock']) > trackedUnits(p)) Text('Stock sin lote: ${qty((lotUnits(p['stock']) - trackedUnits(p)) / 1000)}'),
    ]);
  }
}

/// Menú de tres puntos de un producto; igual en tarjeta y en tabla.
class ProductMenu extends StatelessWidget {
  final ProductCard card;
  const ProductMenu(this.card, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = card.product;
    final archived = p['archived'] == true;
    final inventory = card.inventory, alert = card.alert;
    return PopupMenuButton<String>(
                  tooltip: 'Opciones de producto',
                  onSelected: (value) {
                    switch (value) {
                      case 'edit':
                        card.onEdit();
                        break;
                      case 'stock':
                        card.onStock();
                        break;
                      case 'history':
                        card.onHistory();
                        break;
                      case 'photo':
                        card.onPhoto();
                        break;
                      case 'restore':
                        card.onRestore();
                        break;
                      case 'retire':
                        card.onRetire();
                        break;
                      case 'active':
                        card.onReactivate();
                        break;
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('Editar')),
                    if (inventory || alert)
                      const PopupMenuItem(
                        value: 'stock',
                        child: Text('Control de existencias'),
                      ),
                    const PopupMenuItem(
                      value: 'history',
                      child: Text('Ver Kardex'),
                    ),
                    if ((p['image'] ?? '') != '')
                      const PopupMenuItem(
                        value: 'photo',
                        child: Text('Editar fotografía'),
                      ),
                    if ((p['originalImage'] ?? '') != '' &&
                        p['image'] != p['originalImage'])
                      const PopupMenuItem(
                        value: 'restore',
                        child: Text('Restaurar foto'),
                      ),
                    if (archived)
                      const PopupMenuItem(
                        value: 'active',
                        child: Text('Reactivar'),
                      )
                    else if (!alert)
                      const PopupMenuItem(
                        value: 'retire',
                        child: Text('Eliminar / archivar'),
                      ),
                  ],
                );
  }
}

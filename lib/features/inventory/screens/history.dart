// GUÍA DE MANTENIMIENTO: Interfaz de historial de inventario y compras. Consulta los movimientos registrados; no es el origen del stock.
// Cajazo | Kardex y compras.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';

mixin InventoryHistoryModule on WorkspaceState {
  /// El Kardex guarda el nombre; la talla, color u otra variante se añade al
  /// mostrarlo para distinguir referencias con el mismo nombre.
  String _movementName(Data m, [String? variant]) {
    final product = variant == null ? s.product('${m['sku']}') : null;
    final detail = variant ?? (product == null ? '' : productPresentation(product));
    final name = '${m['name'] ?? ''}';
    return detail.isEmpty ? name : '$name · $detail';
  }

  @override
  Widget history(bool purchases) {
    final variants = <String, String>{
      for (final p in s.rows('products')) '${p['sku']}': productPresentation(p),
    };
    final list = s
        .rows('log')
        .where(
          (m) =>
              (!purchases || m['type'] == 'Compra') &&
              (sku == '' || m['sku'] == sku) &&
              "${m['sku']} ${_movementName(m, variants[m['sku']] ?? '')} ${m['supplier']} ${m['doc']}"
                  .toLowerCase()
                  .contains(query),
        )
        .toList();

    final totalIn = list.fold<num>(0, (acc, m) {
      final d = number(m['delta']);
      return d > 0 ? acc + d : acc;
    });
    final totalOut = list.fold<num>(0, (acc, m) {
      final d = number(m['delta']);
      return d < 0 ? acc + d.abs() : acc;
    });
    final totalValue = list.fold<int>(0, (acc, m) {
      final d = number(m['delta']);
      final c = (m['cost'] as num?) ?? 0;
      return acc + (d.abs() * c).round();
    });

    final visible = list.take(productLimit).toList();
    final cs = Theme.of(context).colorScheme;

    // Agrupar por fecha (solo la parte de la fecha si viene con hora)
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final m in visible) {
      final raw = "${m['at'] ?? ''}".trim();
      final day = raw.contains(' ')
          ? raw.split(' ').first
          : (raw.isEmpty ? 'Sin fecha' : raw);
      grouped.putIfAbsent(day, () => []).add(m);
    }

    return Stack(
      children: [
        sheet('Kardex', [
          () {
            final types = FilterBar(
              options: const ['Todos', 'Compras'],
              selected: purchases ? 'Compras' : 'Todos',
              icons: const {'Todos': Icons.swap_vert_rounded, 'Compras': Icons.local_shipping_outlined},
              onSelected: (v) => _filterHistory(v == 'Compras' ? 7 : 6),
            );
            final finder = search('Buscar producto o doc...');
            return WideOr(
              wide: () => PageTools(search: finder, filters: types,
                note: plural(list.length, 'movimiento')),
              narrow: () => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                types, const SizedBox(height: 12), finder,
              ]),
            );
          }(),

          // Filtro SKU activo (compacto)
          if (sku != '')
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: InputChip(
                  label: Text(s.product(sku) == null ? sku : productDisplayName(s.product(sku)!)),
                  visualDensity: VisualDensity.compact,
                  side: BorderSide.none,
                  backgroundColor: cs.primaryContainer.withValues(alpha: 0.6),
                  onDeleted: () {
                    sku = '';
                    refresh();
                  },
                ),
              ),
            ),

          // Resumen minimalista (sin caja pesada)
          if (list.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.end,
                alignment: AppLayout.desk(context, 900)
                    ? WrapAlignment.start : WrapAlignment.spaceBetween,
                spacing: 24,
                runSpacing: 8,
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        purchases ? 'Total en compras' : 'Valor movido',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        money(totalValue),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                  if (!purchases)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        StatusPill('+${qty(totalIn)}', tone: StatusTone.success),
                        StatusPill('-${qty(totalOut)}', tone: StatusTone.danger),
                      ],
                    )
                  else
                    StatusPill(plural(list.length, 'compra'), tone: StatusTone.info),
                ],
              ),
            ),

          // Estado vacío limpio
          if (list.isEmpty)
            Card(child: CajazoEmpty(
              icon: purchases ? Icons.shopping_bag_outlined : Icons.receipt_long_outlined,
              title: purchases ? 'Sin compras registradas' : 'Sin movimientos',
              detail: sku != '' || query.isNotEmpty
                  ? 'Prueba con otra búsqueda.'
                  : purchases
                  ? 'Registra una entrada con motivo Compra de mercancía desde Inventario.'
                  : 'Tus entradas, salidas y ventas aparecerán aquí.',
            )),

          // Lista agrupada por fecha estilo app nativa
          if (visible.isNotEmpty) WideOr(
            wide: () => RecordTable(
              columns: const [
                RecordColumn('Fecha', flex: 3), RecordColumn('Producto', flex: 6),
                RecordColumn('Movimiento', flex: 3), RecordColumn('Proveedor', flex: 3),
                RecordColumn('Cantidad', end: true, flex: 2), RecordColumn('Saldo', end: true),
              ],
              resetKey: '$purchases|$sku|$query',
              count: list.length,
              row: (i) => _movementRow(list[i]),
            ),
            narrow: () => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final entry in grouped.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
              child: Text(
                displayStamp(entry.key),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurfaceVariant,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < entry.value.length; i++) ...[
                    _movementTile(entry.value[i]),
                    if (i < entry.value.length - 1)
                      Divider(
                        height: 1,
                        indent: 68,
                        endIndent: 16,
                        color: cs.outlineVariant.withValues(alpha: 0.35),
                      ),
                  ],
                ],
              ),
            ),
          ],
            ]),
          ),

          if (list.length > productLimit)
            WideOr(wide: () => const SizedBox.shrink(), narrow: () => Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: TextButton.icon(
                  onPressed: () {
                    productLimit += 24;
                    refresh();
                  },
                  icon: const Icon(Icons.expand_more_rounded),
                  label: Text('Ver más (${list.length - productLimit})'),
                ),
              ),
            )),

          // Espacio inferior para que el FAB no tape el último elemento
          const SizedBox(height: 88),
        ], button: null),

      ],
    );
  }

  void _filterHistory(int destination) {
    final previousSku = sku;
    final previousQuery = query;
    go(destination);
    sku = previousSku;
    query = previousQuery;
    refresh();
  }

  RecordRow _movementRow(Map<String, dynamic> m) {
    final cs = Theme.of(context).colorScheme;
    final delta = number(m['delta']);
    final color = delta < 0 ? cs.error : cs.primary;
    final icon = delta < 0 ? Icons.north_east_rounded : Icons.south_west_rounded;
    return RecordRow(
      onTap: () => _showMovementDetail(m, color, icon),
      compact: () => _movementTile(m),
      cells: () => [
        CellText(displayStamp(m['at']), muted: true),
        CellText(_movementName(m), strong: true),
        CellText('${m['type']}', muted: true),
        CellText('${m['supplier'] ?? ''}'.isEmpty ? '—' : '${m['supplier']}', muted: true),
        Text('${delta > 0 ? '+' : ''}${qty(delta)} ${m['unit'] ?? ''}'.trim(),
          maxLines: 1, overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(color: color)),
        CellText('${m['balance']}', muted: true),
      ],
    );
  }

  /// Fila minimalista estilo app bancaria / feed móvil
  Widget _movementTile(Map<String, dynamic> m) {
    final cs = Theme.of(context).colorScheme;
    final delta = number(m['delta']);
    final isEntry = delta >= 0;
    final isPurchase = m['type'] == 'Compra';

    final color = isPurchase
        ? cs.primary
        : isEntry
        ? cs.primary
        : cs.error;

    final icon = isPurchase
        ? Icons.local_shipping_outlined
        : isEntry
        ? Icons.south_west_rounded
        : Icons.north_east_rounded;

    final deltaLabel = '${delta > 0 ? '+' : ''}${qty(delta)} ${m['unit'] ?? ''}'
        .trim();
    final rawAt = "${m['at'] ?? ''}".trim();
    final timeOnly = rawAt.contains(' ')
        ? rawAt.split(' ').sublist(1).join(' ')
        : '';

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      onTap: () => _showMovementDetail(m, color, icon),
      leading: ToneIcon(icon, tone: isEntry ? IconTone.aqua : IconTone.danger),
      title: Text(
        _movementName(m),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(
          timeOnly.isNotEmpty ? "${m['type']} · $timeOnly" : "${m['type']}",
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            deltaLabel,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            "Saldo ${m['balance']}",
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  /// BottomSheet nativo con el detalle completo al tocar una fila
  void _showMovementDetail(Map<String, dynamic> m, Color color, IconData icon) {
    final delta = number(m['delta']);
    final cost = (m['cost'] as num?) ?? 0;
    final total = (delta.abs() * cost).round();
    final cs = Theme.of(context).colorScheme;

    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: quickSheet,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: color.withValues(alpha: 0.12),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _movementName(m),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          "${m['type']} · ${m['sku']}",
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    "${delta > 0 ? '+' : ''}${qty(delta)}",
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Column(
                  children: [
                    _detailRow('Fecha', displayStamp(m['at'])),
                    _detailRow('Saldo resultante', "${m['balance'] ?? '-'}"),
                    _detailRow('Costo unitario', money(cost)),
                    _detailRow('Valor total', money(total)),
                    if ((m['supplier'] ?? '').toString().trim().isNotEmpty)
                      _detailRow('Proveedor', "${m['supplier']}"),
                    if ((m['doc'] ?? '').toString().trim().isNotEmpty)
                      _detailRow('Comprobante', "${m['doc']}"),
                    if ((m['note'] ?? '').toString().trim().isNotEmpty)
                      _detailRow('Nota', "${m['note']}"),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        )),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

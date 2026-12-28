// Gestión de existencias: el producto comercial no edita lotes ni stock.
import 'package:flutter/material.dart';

import 'package:pos_pro/shared/number_input.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/app_card.dart';
import 'package:pos_pro/shared/widgets/app_input.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';

class InventoryDetailScreen extends StatefulWidget {
  final Shop shop;
  final String sku;
  final Future<bool> Function(void Function()) save;
  final Future<void> Function() onEntry, onExit;
  const InventoryDetailScreen({
    super.key,
    required this.shop,
    required this.sku,
    required this.save,
    required this.onEntry,
    required this.onExit,
  });

  @override
  State<InventoryDetailScreen> createState() => _InventoryDetailScreenState();
}

class _InventoryDetailScreenState extends State<InventoryDetailScreen> {
  bool busy = false;

  Future<void> apply(void Function() edit) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.save(edit);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.shop.product(widget.sku);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    if (p == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Existencias')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.inventory_2_outlined,
                size: 48,
                color: cs.outlineVariant,
              ),
              const SizedBox(height: 12),
              const Text(
                'Producto no disponible',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ],
          ),
        ),
      );
    }

    final mode = stockMode(p);
    final lots = productLots(p);
    final lotsEnabled = widget.shop.data['lotsEnabled'] == true;
    final availableQty = qty(availableLotUnits(p) / 1000);
    final untrackedUnits = lotUnits(p['stock']) - trackedUnits(p);

    return Scaffold(
      appBar: AppBar(title: const Text('Existencias')),
      body: SafeArea(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          // Encabezado compacto del producto
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: cs.primaryContainer.withValues(alpha: 0.7),
                child: Icon(
                  Icons.inventory_2_rounded,
                  color: cs.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      productDisplayName(p),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tt.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      widget.sku,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Balance principal estilo app financiera
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Stock físico',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    _modePill(mode),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    Text(
                      '${p['stock']}',
                      style: tt.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.6,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${p['unit'] ?? ''}',
                      style: TextStyle(
                        fontSize: 14,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Disponible para venta: $availableQty',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                ButtonPair(
                    primary: FilledButton.icon(
                        onPressed: busy
                            ? null
                            : () async {
                                await widget.onEntry();
                                if (mounted) setState(() {});
                              },
                        icon: const Icon(Icons.south_west_rounded, size: 18),
                        label: const Text('Entrada'),
                      ),
                    secondary: OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () async {
                                await widget.onExit();
                                if (mounted) setState(() {});
                              },
                        icon: const Icon(Icons.north_east_rounded, size: 18),
                        label: const Text('Salida'),
                      ),
                ),
              ],
            ),
          ),

          // Método de control (lista agrupada)
          _sectionLabel('Método de control', cs),
          Card(
            child: Column(
              children: [
                for (final item in const [
                  ('simple', 'Stock simple', 'Conteo directo sin lotes'),
                  (
                    'lots',
                    'Lotes · FIFO',
                    'Primero en entrar, primero en salir',
                  ),
                  (
                    'expiry',
                    'Vencimientos · FEFO',
                    'Primero en vencer, primero en salir',
                  ),
                ]) ...[
                  _modeTile(
                    item: item,
                    selected: mode == item.$1,
                    enabled: !busy && (item.$1 == 'simple' || lotsEnabled),
                    cs: cs,
                    onTap: () =>
                        apply(() => widget.shop.setStockMode(p, item.$1)),
                  ),
                  if (item.$1 != 'expiry')
                    Divider(
                      height: 1,
                      indent: 56,
                      endIndent: 16,
                      color: cs.outlineVariant.withValues(alpha: 0.35),
                    ),
                ],
                if (!lotsEnabled) ...[
                  Divider(
                    height: 1,
                    color: cs.outlineVariant.withValues(alpha: 0.35),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Activa el módulo de lotes en Ajustes para usar FIFO o FEFO.',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Límites de stock
          _sectionLabel('Alertas y límites', cs),
          Card(
            child: ListTile(
              enabled: !busy,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 6,
              ),
              leading: CircleAvatar(
                radius: 20,
                backgroundColor: cs.secondaryContainer.withValues(alpha: 0.65),
                child: Icon(
                  Icons.tune_rounded,
                  size: 20,
                  color: cs.onSecondaryContainer,
                ),
              ),
              title: const Text(
                'Límites de stock',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              subtitle: Text(
                'Mínimo ${p['min'] ?? '0'} · Máximo ${p['max'] ?? '0'}',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _openLimitsSheet(p),
            ),
          ),

          // Lotes
          if (tracksLots(p) || lots.isNotEmpty) ...[
            _sectionLabel('Lotes (${lots.length})', cs),
            if (untrackedUnits > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
            child: ListTile(
                    leading: CircleAvatar(
                      radius: 19,
                      backgroundColor: cs.surfaceContainerHighest,
                      child: Icon(
                        Icons.history_rounded,
                        size: 19,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    title: Text(
                      'Saldo sin lote: ${qty(untrackedUnits / 1000)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      'Existencias anteriores conservadas.',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            Card(
            child: Column(
                children: [
                  for (var i = 0; i < lots.length; i++) ...[
                    _lotTile(lots[i], cs),
                    if (i < lots.length - 1)
                      Divider(
                        height: 1,
                        indent: 64,
                        endIndent: 16,
                        color: cs.outlineVariant.withValues(alpha: 0.35),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ],
      )))),
    );
  }

  Widget _sectionLabel(String text, ColorScheme cs) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: cs.onSurfaceVariant,
        letterSpacing: 0.2,
      ),
    ),
  );

  Widget _modePill(String mode) {
    final label = switch (mode) {
      'lots' => 'FIFO',
      'expiry' => 'FEFO',
      _ => 'Simple',
    };
    return StatusPill(label, tone: StatusTone.info);
  }

  Widget _modeTile({
    required (String, String, String) item,
    required bool selected,
    required bool enabled,
    required ColorScheme cs,
    required VoidCallback onTap,
  }) {
    return ListTile(
      enabled: enabled,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      onTap: onTap,
      leading: Icon(
        selected
            ? Icons.radio_button_checked_rounded
            : Icons.radio_button_unchecked_rounded,
        color: enabled ? cs.primary : cs.outlineVariant,
      ),
      title: Text(
        item.$2,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
      subtitle: Text(
        item.$3,
        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
      ),
    );
  }

  Widget _lotTile(Map<String, dynamic> l, ColorScheme cs) {
    final expired = lotExpired(l);
    final expiryRaw = '${l['fechaVencimiento'] ?? ''}'.trim();
    final expiryText = expiryRaw.isEmpty
        ? 'Sin vencimiento'
        : 'Vence ${lotDisplayDate(expiryRaw)}';
    final color = expired ? cs.error : cs.primary;

    return ListTile(
      onTap: busy ? null : () => _editLot(l),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      leading: CircleAvatar(
        radius: 20,
        backgroundColor: color.withValues(alpha: 0.12),
        child: Icon(
          expired ? Icons.warning_amber_rounded : Icons.layers_outlined,
          size: 20,
          color: color,
        ),
      ),
      title: Text(
        '${l['numeroLote'] ?? 'Lote'}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
      subtitle: Text(
        '$expiryText · Ingreso ${lotDisplayDate(l['fechaIngreso'])}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          color: expired ? cs.error : cs.onSurfaceVariant,
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${l['cantidad']}',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15,
              color: expired ? cs.error : cs.onSurface,
            ),
          ),
          Text(
            money(number(l['costoUnitario'])),
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Future<void> _editLot(Data lot) async {
    await editProductLot(context, widget.shop, widget.sku, lot, widget.save);
    if (mounted) setState(() {});
  }

  Future<void> _openLimitsSheet(Map<String, dynamic> p) async {
    final minCtrl = TextEditingController(text: '${p['min'] ?? '0'}');
    final maxCtrl = TextEditingController(text: '${p['max'] ?? '0'}');
    final cs = Theme.of(context).colorScheme;

    final result = await showModalBottomSheet<List<String>>(
      context: context,
      sheetAnimationStyle: quickSheet,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Límites de stock',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Usa 0 en máximo si no quieres límite superior.',
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: minCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: quantityInput,
                decoration: cleanInputDecoration(ctx, hint: 'Stock mínimo'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: maxCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: quantityInput,
                decoration: cleanInputDecoration(ctx, hint: 'Stock máximo'),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () =>
                          Navigator.pop(ctx, [minCtrl.text, maxCtrl.text]),
                      child: const Text('Guardar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    minCtrl.dispose();
    maxCtrl.dispose();

    if (result != null && mounted) {
      await apply(() {
        final a = double.tryParse(result[0].replaceAll(',', '.'));
        final b = double.tryParse(result[1].replaceAll(',', '.'));
        if (a == null ||
            b == null ||
            !a.isFinite ||
            !b.isFinite ||
            a < 0 ||
            b < 0 ||
            (b > 0 && b < a)) {
          throw StateError('Límites inválidos');
        }
        p['min'] = qty(a);
        p['max'] = qty(b);
      });
    }
  }
}

Future<void> editProductLot(BuildContext context, Shop shop, String sku, Data lot, Future<bool> Function(void Function()) save) async {
    final p = shop.product(sku);
    if (p == null) return;
    final index = productLots(p).indexOf(lot);
    final snapshot = lotSnapshot(lot);
    final code = TextEditingController(text: '${lot['numeroLote']}');
    final reason = TextEditingController();
    String expiry = '${lot['fechaVencimiento'] ?? ''}';
    final formKey = GlobalKey<FormState>();
    try {
      final ok = await adaptiveModal<bool>(context, StatefulBuilder(builder: (ctx, update) {
        final cs = Theme.of(ctx).colorScheme;
        return SingleChildScrollView(padding: const EdgeInsets.all(20), child: Form(key: formKey, child: Column(
          mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Editar lote', style: Theme.of(ctx).textTheme.titleLarge),
          Text(productDisplayName(p), style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 16),
          TextFormField(controller: code, decoration: const InputDecoration(labelText: 'Número de lote'), validator: (v) => (v ?? '').trim().isEmpty ? 'Ingresa el número' : null),
          const SizedBox(height: 12),
          OutlinedButton.icon(icon: const Icon(Icons.calendar_today_outlined), onPressed: () async {
            final d = await showDatePicker(context: ctx, initialDate: DateTime.tryParse(expiry) ?? DateTime.now(), firstDate: DateTime(1900), lastDate: DateTime(2200));
            if (d != null && ctx.mounted) update(() => expiry = d.toIso8601String().substring(0,10));
          }, label: Text('Vencimiento: ${lotDisplayDate(expiry)}')),
          const SizedBox(height: 12),
          TextFormField(controller: reason, maxLines: 2, decoration: const InputDecoration(labelText: 'Motivo de corrección'), validator: (v) => (v ?? '').trim().isEmpty ? 'Indica el motivo' : null),
          const SizedBox(height: 12),
          Text('Ingreso: ${lotDisplayDate(lot['fechaIngreso'])} · ${lot['cantidad']} ${p['unit']}', style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 4),
          Text('Las cantidades y costos históricos no cambian.', style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: 16),
          FilledButton(onPressed: () {
            if (!formKey.currentState!.validate()) return;
            if (stockMode(p) == 'expiry' && DateTime.tryParse(expiry) == null) {
              showNotice(context, 'Selecciona el vencimiento'); return;
            }
            Navigator.pop(ctx, true);
          }, child: const Text('Guardar cambios')),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        ])));
      }));
      if (ok != true || !context.mounted) return;
      final saved = await save(() {
        final current = shop.product(sku)!;
        final lots = productLots(current);
        if (index < 0 || index >= lots.length || lotSnapshot(lots[index]) != snapshot) throw StateError('El lote cambió');
        final l = lots[index];
        final before = Map<String,dynamic>.of(l);
        l.addAll({'numeroLote': code.text.trim(), 'fechaVencimiento': expiry});
        shop.rows('log').insert(0, {'syncId': newOperationId(), 'at': stamp(), 'sku': current['sku'], 'name': current['name'], 'type': 'Corrección de lote', 'delta': 0, 'balance': current['stock'], 'cost': 0, 'totalCost': 0, 'unit': current['unit'], 'note': '${reason.text.trim()} · ${before['numeroLote']} → ${l['numeroLote']} · ${before['fechaVencimiento']} → $expiry', 'lotBefore': before, 'lots': [Map<String,dynamic>.of(l)]});
      });
      if (saved && context.mounted) showNotice(context, 'Se actualizó el lote ${code.text.trim()}');
    } finally { code.dispose(); reason.dispose(); }
  }


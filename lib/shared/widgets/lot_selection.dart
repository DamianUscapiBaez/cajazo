import 'package:flutter/material.dart';

import 'package:pos_pro/shared/number_input.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';

// Null means cancelled. Quantities are allocated explicitly, never guessed.
Future<List<Data>?> selectLots(BuildContext context, Data product, num quantity,
    {bool sale = false}) async {
  final lots = productLots(product);
  final selected = <int, int>{};
  final requiredUnits = lotUnits(quantity);
  final indices = [for (var i = 0; i < lots.length; i++)
    if (lotUnits(lots[i]['cantidad']) > 0 && (!sale || !lotExpired(lots[i]))) i];
  indices.sort((a,b) {
    final x = lots[a], y = lots[b];
    if (stockMode(product) == 'expiry') {
      final c = '${x['fechaVencimiento']}'.compareTo('${y['fechaVencimiento']}');
      if (c != 0) return c;
    }
    return '${x['fechaIngreso']}'.compareTo('${y['fechaIngreso']}');
  });
  final snapshots = {for (final i in indices) i: lotSnapshot(lots[i])};
  final controllers = {for (final i in indices) i: TextEditingController()};
  try {
    return await showDialog<List<Data>>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) {
        final sum = selected.values.fold<int>(0, (a,b) => a+b);
        final valid = sum == requiredUnits && selected.entries.every((e) => e.value >= 0 && e.value <= lotUnits(lots[e.key]['cantidad']));
        return AppDialog(title: 'Lotes de ${productDisplayName(product)}', icon: Icons.layers_outlined, maxWidth: 480,
          secondary: OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          primary: FilledButton(onPressed: valid ? () => Navigator.pop(ctx, <Data>[for (final e in selected.entries) if (e.value > 0) {'index': e.key, 'snapshot': snapshots[e.key], 'cantidad': qty(e.value / 1000)}]) : null, child: const Text('Confirmar')),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Indica los lotes físicos que entregarás. Cantidad: $quantity. El primero es el recomendado.'),
            for (final i in indices) Padding(padding: const EdgeInsets.only(top: 12), child: TextField(
              controller: controllers[i], keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: quantityInput,
              decoration: InputDecoration(labelText: '${lots[i]['numeroLote']} · ${lots[i]['fechaVencimiento'] ?? ''}', helperText: 'Disponible: ${lots[i]['cantidad']} · ingreso ${lots[i]['fechaIngreso']}'),
              onChanged: (v) => update(() { selected[i] = v.trim().isEmpty ? 0 : (double.tryParse(v.replaceAll(',', '.')) == null ? -1 : lotUnits(v.replaceAll(',', '.'))); }),
            )),
            Text('Asignado: ${qty(sum / 1000)} / $quantity'),
          ]));
      }));
  } finally { for (final c in controllers.values) { c.dispose(); } }
}

// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
import 'package:flutter/material.dart';

import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/app_input.dart';

/// Lista de opciones con búsqueda; diálogo en escritorio, hoja en celular.
Future<String?> selectOption(
  BuildContext context,
  String title,
  List<String> options, {
  String? selected,
}) {
  final values = options.toSet().toList();
  String query = '';
  final body = StatefulBuilder(
    builder: (ctx, update) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(ctx).height * .65,
        maxWidth: 480,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(title, style: Theme.of(ctx).textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          if (values.length > 5)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                decoration: cleanInputDecoration(
                  ctx,
                  hint: 'Buscar',
                  suffix: const Icon(Icons.search),
                ),
                onChanged: (v) => update(() => query = v.toLowerCase().trim()),
              ),
            ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(12),
              children: [
                if (!values.any((v) => v.toLowerCase().contains(query)))
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No hay opciones'),
                  ),
                for (final value in values)
                  if (value.toLowerCase().contains(query))
                    ListTile(
                      title: Text(value),
                      trailing: value == selected
                          ? const Icon(Icons.check_circle_outline)
                          : null,
                      onTap: () => Navigator.pop(ctx, value),
                    ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
  return adaptiveModal<String>(context, body);
}

/// Adaptador para formularios heredados.
Future<String?> choose(
  BuildContext context,
  String label,
  List<String> items,
) => selectOption(context, label, items);

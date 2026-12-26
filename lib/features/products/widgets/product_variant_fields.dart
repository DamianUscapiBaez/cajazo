// Selectores de producto: los valores se guardan en las colecciones existentes.
// El peso de una presentación no es la unidad de venta.
import 'package:flutter/material.dart';

import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/variants/models/variant_options.dart';
import 'package:pos_pro/features/variants/screens/variants_screen.dart';
import 'package:pos_pro/shared/widgets/app_select.dart';
import 'package:pos_pro/shared/widgets/form_card.dart';

class ProductVariantFields extends StatelessWidget {
  final Shop shop;
  final Data product;
  final SaveVariant onSaveOption;
  final ValueChanged<Data> onChanged;
  final VoidCallback onConfigure;
  final bool enabled;
  const ProductVariantFields({super.key, required this.shop, required this.product,
    required this.onSaveOption, required this.onChanged, required this.onConfigure,
    this.enabled = true});

  String value(String field) => variantText(product[field]);

  Widget basic(BuildContext context, String field) {
    final isColor = field == 'color';
    final label = isColor ? 'Color' : 'Talla';
    final selected = value(field);
    final active = shop.data[isColor ? 'colorsEnabled' : 'sizesEnabled'] == true;
    final row = shop.find(isColor ? 'productColors' : 'productSizes', selected);
    return AppSelect(
      label: '$label (opcional)',
      value: selected.isEmpty ? 'Sin ' + label.toLowerCase() : selected,
      leading: isColor && selected.isNotEmpty ? colorDot(row ?? {'name': selected}, size: 22) : null,
      onTap: !enabled ? null : () async {
        final picked = active
            ? await pickVariant(context, shop, field, selected)
            : await selectOption(context, label, [noVariant, selected], selected: selected);
        if (context.mounted && picked != null) onChanged({field: variantText(picked)});
      },
      onAdd: active && enabled ? () async {
        final picked = await createProductVariantValue(context, shop, onSaveOption, field);
        if (context.mounted && picked != null) onChanged({field: picked});
      } : null,
      addTooltip: 'Agregar ' + label.toLowerCase(),
    );
  }

  void updateAttribute(String type, String selected) {
    final attributes = resolvedAttributes(shop, product);
    if (selected.isEmpty) {
      attributes.remove(type);
    } else {
      attributes[type] = selected;
    }
    onChanged(attributeChanges(attributes));
  }

  Widget additional(BuildContext context, String type, String current) {
    final active = variantTypeEnabled(shop.data, type);
    final options = <String>{noVariant, ...variationOptions(shop, type),
      if (current.isNotEmpty) current}.toList();
    return AppSelect(
      label: '$type (opcional)', value: current.isEmpty ? 'Seleccionar ' + type.toLowerCase() : current,
      onTap: !enabled ? null : () async {
        final picked = await selectOption(context, type, active ? options : [noVariant, if (current.isNotEmpty) current], selected: current);
        if (context.mounted && picked != null) updateAttribute(type, variantText(picked));
      },
      onAdd: active && enabled ? () async {
        final created = await createProductVariantValue(context, shop, onSaveOption, 'variantValue', type: type);
        if (context.mounted && created != null) updateAttribute(type, created);
      } : null,
      addTooltip: 'Agregar ' + type.toLowerCase(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final attributes = resolvedAttributes(shop, product);
    final types = <String>{...enabledVariantTypes(shop), ...attributes.keys.where((k) => k.isNotEmpty)};
    final size = shop.data['sizesEnabled'] == true || value('size').isNotEmpty;
    final color = shop.data['colorsEnabled'] == true || value('color').isNotEmpty;
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!size && !color && types.isEmpty && !attributes.containsKey(''))
        const Text('Activa las características que usas, como peso, talla o color.'),
      if (attributes.containsKey(''))
        ListTile(contentPadding: EdgeInsets.zero, title: Text(attributes['']!),
          subtitle: const Text('Presentación anterior sin clasificar'),
          trailing: IconButton(tooltip: 'Quitar presentación anterior', onPressed: enabled ? () => updateAttribute('', '') : null, icon: const Icon(Icons.close))),
      FormGrid(children: [
        if (size) basic(context, 'size'),
        if (color) basic(context, 'color'),
        for (final type in types) additional(context, type, attributes[type] ?? ''),
      ]),
      if (types.contains('Peso') || types.contains('Capacidad'))
        Padding(padding: const EdgeInsets.only(top: 10), child: Text(
          'El contenido del envase no cambia la unidad de venta: ${product['unit'] ?? 'Unidad'}.',
          style: theme.textTheme.bodySmall)),
      const SizedBox(height: 8),
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
        onPressed: enabled ? onConfigure : null, icon: const Icon(Icons.tune), label: const Text('Configurar variantes'))),
    ]);
  }
}

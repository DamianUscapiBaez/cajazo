// GUÍA DE MANTENIMIENTO: Interfaz del módulo variants. Busca build() o el método que devuelve Widget para cambiar la presentación; revisa los callbacks antes de modificar acciones.
// Cajazo | Configuración de variantes. Sin dependencias privadas del Shell.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/variants/models/variant_options.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';
import 'package:pos_pro/shared/widgets/app_input.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/cajazo_identity.dart';

import '../widgets/color_picker.dart';

typedef SaveVariant = Future<bool> Function(void Function());

const variantPalette = <String, String>{
  'Negro': '171717',
  'Blanco': 'FFFFFF',
  'Gris': '94A3B8',
  'Azul': '2563EB',
  'Celeste': '38BDF8',
  'Rojo': 'DC2626',
  'Rosado': 'EC4899',
  'Verde': '16A34A',
  'Amarillo': 'EAB308',
  'Naranja': 'F97316',
  'Morado': '9333EA',
  'Marrón': '92400E',
  'Beige': 'D6C2A2',
  'Azul marino': '172554',
};

Color variantColor(Data row) {
  final hex = (row['hex'] ?? variantPalette[row['name']] ?? '94A3B8')
      .toString()
      .replaceAll('#', '')
      .trim();
  return Color(0xFF000000 | (int.tryParse(hex, radix: 16) ?? 0x94A3B8));
}

// Ocultar un selector no altera las referencias visibles de productos existentes.
String variantSummary(Shop shop, Data product) => productPresentation(product);

Widget colorDot(Data option, {double size = 26}) => Container(
  width: size,
  height: size,
  decoration: BoxDecoration(
    color: variantColor(option),
    shape: BoxShape.circle,
    border: Border.all(color: colorSwatchOutline),
  ),
);

// Alias público conservado para módulos anteriores.
Future<T?> variantModal<T>(BuildContext context, Widget child) =>
    adaptiveModal<T>(context, child);

/// Selector de producto: elegir en modal, nunca escribir directamente en el formulario.
Future<String?> pickVariant(
  BuildContext context,
  Shop shop,
  String field,
  String value,
) {
  final color = field == 'color';
  final rows = shop.rows(color ? 'productColors' : 'productSizes');
  final items = <Data>[
    {'name': 'Sin especificar'},
    ...rows,
    if (value.isNotEmpty &&
        value != 'Sin especificar' &&
        !rows.any((r) => r['name'] == value))
      {'name': value},
  ];
  return variantModal<String>(
    context,
    Builder(
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * .65,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      color ? 'Seleccionar color' : 'Seleccionar talla',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                children: [
                  for (final row in items)
                    ListTile(
                      leading: color && row['name'] != 'Sin especificar'
                          ? colorDot(row)
                          : Icon(
                              color ? Icons.palette_outlined : Icons.straighten,
                            ),
                      title: Text(row['name'].toString()),
                      trailing:
                          (value.isEmpty ? 'Sin especificar' : value) ==
                              row['name']
                          ? Icon(
                              Icons.check_circle,
                              color: Theme.of(ctx).colorScheme.primary,
                            )
                          : null,
                      onTap: () => Navigator.pop(ctx, row['name'].toString()),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Crea un valor reutilizable desde el formulario, usando el mismo editor y commit.
Future<String?> createProductVariantValue(
  BuildContext context, Shop shop, SaveVariant commit, String field, {
  String? type,
}) async {
  final color = field == 'color';
  final collection = color ? 'productColors' : field == 'size' ? 'productSizes' : 'variantValues';
  bool matches(Data row) => collection != 'variantValues' || row['type'] == type;
  final result = await variantModal<Data>(context, _VariantEditor(
    color: color, old: null,
    attributeLabel: collection == 'variantValues' ? 'valor de $type' : null,
    taken: shop.rows(collection).where(matches).map((r) => r['name'].toString().trim().toLowerCase()).toSet(),
  ));
  if (result == null || !context.mounted) return null;
  final name = result['name'].toString().trim();
  final ok = await commit(() {
    final rows = shop.rows(collection);
    if (rows.where(matches).any((r) => r['name'].toString().trim().toLowerCase() == name.toLowerCase())) {
      throw StateError('Este valor ya existe');
    }
    rows.add({...result, if (collection == 'variantValues') 'type': type});
  });
  return ok ? name : null;
}

/// Pantalla propia con activación independiente de cada tipo de variante.
class VariantSettingsScreen extends StatefulWidget {
  final Shop shop;
  final SaveVariant onSave;
  final VoidCallback onBack;
  const VariantSettingsScreen({
    super.key,
    required this.shop,
    required this.onSave,
    required this.onBack,
  });
  @override
  State<VariantSettingsScreen> createState() => _VariantSettingsScreenState();
}

class _VariantSettingsScreenState extends State<VariantSettingsScreen> {
  Shop get shop => widget.shop;
  bool saving = false;
  final Map<String, bool> pendingSwitches = {};
  final Set<String> expanded = {};

  bool switchValue(String key) => pendingSwitches[key] ?? (shop.data[key] == true);

  // Una escritura a la vez; el resto de interruptores conserva su aspecto.
  Future<void> toggle(String key, bool value) async {
    if (saving) return;
    setState(() {
      saving = true;
      pendingSwitches[key] = value;
      if (value) expanded.add(key);
      else expanded.remove(key);
    });
    try {
      final ok = await widget.onSave(() => shop.data[key] = value);
      if (!ok && mounted) {
        showNotice(context, 'No se pudo guardar el cambio.');
      }
    } finally {
      if (mounted) setState(() {
        pendingSwitches.remove(key);
        saving = false;
      });
    }
  }

  Future<void> persist(void Function() change, String done) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      final ok = await widget.onSave(change);
      if (mounted && ok)
        showNotice(context, done);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> editOption(bool color, [Data? old]) async {
    final collection = color ? 'productColors' : 'productSizes';
    final field = color ? 'color' : 'size';
    final rows = shop.rows(collection);
    final result = await variantModal<Data>(
      context,
      _VariantEditor(
        color: color,
        old: old,
        taken: rows
            .where((r) => r != old)
            .map((r) => r['name'].toString().toLowerCase())
            .toSet(),
      ),
    );
    if (!mounted || result == null) return;
    await persist(() {
      if (old == null) {
        shop.rows(collection).add(result);
      } else {
        for (final p in shop.rows('products')) {
          if (p[field] == old['name']) p[field] = result['name'];
        }
        old.addAll(result);
      }
    }, '${old == null ? 'Se creó' : 'Se actualizó'} ${result['name']}');
  }

  Future<void> removeOption(bool color, Data row) async {
    final field = color ? 'color' : 'size';
    if (shop.rows('products').any((p) => p[field] == row['name'])) {
      showNotice(context, 'Hay productos asociados. Cambia su variante antes de eliminarla.');
      return;
    }
    final yes = await confirmDialog(
      context,
      title: '¿Eliminar ${row['name']}?',
      message: 'Dejará de aparecer en los productos nuevos.',
      action: 'Eliminar',
      danger: true,
    );
    if (mounted && yes == true)
      await persist(
        () => shop.rows(color ? 'productColors' : 'productSizes').remove(row), 'Se eliminó ${row['name']}');
  }

  // Una anatomía común para todas las características, con listas plegables.
  Widget optionGroup({
    required String preference,
    required String title,
    required IconData icon,
    required List<Data> options,
    required Widget Function(Data) rowBuilder,
    required VoidCallback onAdd,
    required String addLabel,
  }) {
    final open = expanded.contains(preference);
    final active = switchValue(preference);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: ToneIcon(icon, size: 36),
              title: Text(title),
              subtitle: Text(active ? 'Activo en productos' : 'Desactivado'),
              value: active,
              onChanged: (value) => toggle(preference, value),
            ),
            const Divider(height: 1),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                    onPressed: () => setState(() {
                      if (open) { expanded.remove(preference); }
                      else { expanded.add(preference); }
                    }),
                    child: Row(children: [
                      Flexible(child: Text(open ? 'Ocultar opciones' : 'Ver ${options.length} opciones')),
                      Icon(open ? Icons.expand_less : Icons.expand_more),
                    ]),
                  ),
                ),
                IconButton(
                  tooltip: addLabel,
                  onPressed: saving ? null : onAdd,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            if (open) ...[
              if (options.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Todavía no hay opciones.'),
                ),
              for (final option in options) rowBuilder(option),
              OutlinedButton.icon(
                onPressed: saving ? null : onAdd,
                icon: const Icon(Icons.add),
                label: Text(addLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget group(bool color) => optionGroup(
    preference: color ? 'colorsEnabled' : 'sizesEnabled',
    title: color ? 'Colores' : 'Tallas',
    icon: color ? Icons.palette_outlined : Icons.straighten,
    options: shop.rows(color ? 'productColors' : 'productSizes'),
    rowBuilder: (row) => ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: color ? colorDot(row, size: 23) : const Icon(Icons.straighten),
      title: Text(row['name'].toString()),
      trailing: PopupMenuButton<String>(
        tooltip: 'Opciones de ${row['name']}',
        enabled: !saving,
        onSelected: (v) => v == 'edit' ? editOption(color, row) : removeOption(color, row),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('Editar')),
          PopupMenuItem(value: 'delete', child: Text('Eliminar')),
        ],
      ),
    ),
    onAdd: () => editOption(color),
    addLabel: color ? 'Agregar color' : 'Agregar talla',
  );

  Future<void> editAttribute({String? type, Data? old}) async {
    final collection = type == null ? 'variantTypes' : 'variantValues';
    final rows = shop.rows(collection);
    final taken = rows.where((r) => r != old && (type == null || r['type'] == type))
        .map((r) => r['name'].toString().trim().toLowerCase()).toSet();
    if (type == null) taken.addAll(['talla', 'tallas', 'color', 'colores']);
    final result = await variantModal<Data>(context, _VariantEditor(
      color: false, old: old, taken: taken,
      attributeLabel: type == null ? 'tipo de variante' : 'valor de $type',
    ));
    if (!mounted || result == null) return;
    await persist(() {
      final name = result['name'];
      if (old == null) {
        rows.add({'name': name, if (type != null) 'type': type});
      } else {
        final previous = old['name'];
        for (final p in shop.rows('products')) {
          final attributes = resolvedAttributes(shop, p);
          if (type == null && attributes.containsKey(previous)) {
            attributes['$name'] = attributes.remove(previous)!;
            p.addAll(attributeChanges(attributes));
          } else if (type != null && attributes[type] == previous) {
            attributes[type] = '$name';
            p.addAll(attributeChanges(attributes));
          }
        }
        if (type == null) {
          for (final v in shop.rows('variantValues')) {
            if (v['type'] == previous) v['type'] = name;
          }
        }
        old['name'] = name;
      }
    }, '${old == null ? 'Se creó' : 'Se actualizó'} ${result['name']}');
  }

  Future<void> removeAttribute(Data row, {String? type}) async {
    final name = row['name'];
    if (shop.rows('products').any((p) => type == null
        ? resolvedAttributes(shop, p).containsKey(name)
        : resolvedAttributes(shop, p)[type] == name)) {
      showNotice(context, 'Hay productos asociados a esta opción.');
      return;
    }
    final yes = await confirmDialog(
      context,
      title: '¿Eliminar $name?',
      message: type == null ? 'También se eliminarán sus valores.' : 'Esta opción dejará de estar disponible.',
      action: 'Eliminar',
      danger: true,
    );
    if (!mounted || yes != true) return;
    await persist(() {
      shop.rows(type == null ? 'variantTypes' : 'variantValues').remove(row);
      if (type == null) shop.rows('variantValues').removeWhere((v) => v['type'] == name);
    }, 'Se eliminó $name');
  }

  Widget attributeMenu(Data row, {String? type}) => PopupMenuButton<String>(
    enabled: !saving,
    onSelected: (v) => v == 'edit' ? editAttribute(type: type, old: row) : removeAttribute(row, type: type),
    itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('Editar')), PopupMenuItem(value: 'delete', child: Text('Eliminar'))],
  );

  List<Widget> attributes() => [
      for (final type in defaultVariantValues.keys)
        optionGroup(
          preference: variantPreferenceKey(type),
          title: type,
          icon: switch (type) {
            'Peso' => Icons.monitor_weight_outlined,
            'Capacidad' => Icons.local_drink_outlined,
            'Porción' => Icons.restaurant_outlined,
            _ => Icons.label_outline,
          },
          options: shop.rows('variantValues').where((v) => v['type'] == type).toList(),
          rowBuilder: (row) => ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.label_outline),
            title: Text(row['name'].toString()),
            trailing: attributeMenu(row, type: type),
          ),
          onAdd: () => editAttribute(type: type),
          addLabel: 'Agregar valor',
        ),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) => ListView(
    padding: AppSpace.margins(box.maxWidth),
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Text(
          'Activa las variantes que necesitas. Puedes desactivarlas sin perder las asignaciones existentes.',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
      BlockColumns(blocks: [
        for (final block in [group(false), group(true), ...attributes()]) (1, block),
      ]),
    ],
  ));
}

/// Edición de nombre y muestra de color mediante un modal; no hay formulario permanente.
class _VariantEditor extends StatefulWidget {
  final bool color;
  final Data? old;
  final Set<String> taken;
  final String? attributeLabel;
  const _VariantEditor({
    required this.color,
    required this.old,
    required this.taken,
    this.attributeLabel,
  });
  @override
  State<_VariantEditor> createState() => _VariantEditorState();
}

class _VariantEditorState extends State<_VariantEditor> {
  final formKey = GlobalKey<FormState>();
  late final name = TextEditingController(
    text: widget.old?['name']?.toString() ?? '',
  );
  late HSVColor hsv = HSVColor.fromColor(
    variantColor(widget.old ?? {'hex': '2563EB'}),
  );
  late final hexController = TextEditingController(text: hex);
  String get hex => hsv
      .toColor()
      .toARGB32()
      .toRadixString(16)
      .padLeft(8, '0')
      .substring(2)
      .toUpperCase();

  // El formato persistido sigue siendo RRGGBB, sin #.
  void updateColor(HSVColor next) {
    setState(() {
      hsv = next;
      hexController.text = hex;
    });
  }

  void readHex(String value) {
    final clean = value.trim().replaceFirst('#', '');
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(clean)) return;
    setState(
      () => hsv = HSVColor.fromColor(
        Color(0xFF000000 | int.parse(clean, radix: 16)),
      ),
    );
  }

  @override
  void dispose() {
    name.dispose();
    hexController.dispose();
    super.dispose();
  }

  InputDecoration field(String hint, {String? prefix}) => cleanInputDecoration(
    context,
    hint: hint,
  ).copyWith(prefixText: prefix, counterText: '');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final type = widget.attributeLabel ?? (widget.color ? 'color' : 'talla');
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(
                    widget.color ? Icons.palette_outlined : Icons.straighten,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.old == null ? 'Nuevo $type' : 'Editar $type',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Personaliza tu catálogo',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),
            Text(
              widget.attributeLabel != null ? 'Nombre' : 'Nombre ${widget.color ? 'del color' : 'de la talla'}',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: name,
              maxLength: 45,
              decoration: field(switch (widget.attributeLabel) {
                'valor de Peso' => 'Ej. 150 g',
                'valor de Capacidad' => 'Ej. 350 ml',
                _ => widget.attributeLabel != null ? 'Escribe un nombre' : widget.color ? 'Ej. Azul petróleo' : 'Ej. 42',
              }),
              validator: (v) {
                final n = (v ?? '').trim().toLowerCase();
                if (n.isEmpty) return 'Escribe un nombre';
                if (n == 'sin especificar' || widget.taken.contains(n))
                  return 'Nombre reservado o repetido';
                return null;
              },
            ),
            if (widget.color) ...[
              const SizedBox(height: 20),
              Text('Selector de color', style: theme.textTheme.labelLarge),
              const SizedBox(height: 10),
              VariantColorPicker(hsv: hsv, onChanged: updateColor),
              const SizedBox(height: 12),
              Text('Código hexadecimal', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: hsv.toColor(),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: hexController,
                      decoration: field('2563EB', prefix: '#'),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'[0-9a-fA-F#]'),
                        ),
                        LengthLimitingTextInputFormatter(7),
                      ],
                      onChanged: readHex,
                      validator: (v) =>
                          RegExp(r'^#?[0-9a-fA-F]{6}$')
                              .hasMatch((v ?? '').trim())
                          ? null
                          : 'Usa 6 dígitos HEX',
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copiar HEX',
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: '#$hex')),
                    icon: const Icon(Icons.copy_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text('Colores frecuentes', style: theme.textTheme.labelLarge),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final entry in variantPalette.entries)
                    Tooltip(
                      message: entry.key,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.xl),
                        onTap: () {
                          updateColor(
                            HSVColor.fromColor(
                              variantColor({'hex': entry.value}),
                            ),
                          );
                          if (name.text.trim().isEmpty) name.text = entry.key;
                        },
                        child: Container(
                          width: 34,
                          height: 34,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: hex == entry.value
                                  ? scheme.primary
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: colorDot({'hex': entry.value}),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 12),
            ButtonPair(
              secondary: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
              primary: FilledButton(
                    onPressed: () {
                      if (formKey.currentState!.validate()) {
                        Navigator.pop(context, {
                          'name': name.text.trim(),
                          if (widget.color) 'hex': hex,
                        });
                      }
                    },
                    child: const Text('Guardar'),
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

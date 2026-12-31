// GUÍA DE MANTENIMIENTO: Componente visual reutilizable. Revisa su constructor para conocer los datos y callbacks que recibe; evita duplicar su diseño.
// Cajita | Campos reutilizables, validación, selección de imágenes y lectura de códigos.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:pos_pro/services/security/owner_pin.dart';
import 'package:pos_pro/shared/number_input.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/photos/screens/photo_editor_screen.dart';
import 'package:pos_pro/features/variants/screens/variants_screen.dart';
import 'package:pos_pro/services/photos/photo_run.dart';
import 'package:pos_pro/services/scanner/barcode_scanner.dart';
import 'package:pos_pro/shared/components.dart';
import 'package:pos_pro/shared/form_fields.dart';
import 'package:pos_pro/shared/widgets/adaptive_modal.dart';
import 'package:pos_pro/shared/widgets/option_picker.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';

/// Campos reutilizables, validación, selección de imágenes y lectura de códigos.
mixin FormsModule on WorkspaceState {
  /// Construye un diálogo de edición a partir de las definiciones de campos F.
  @override
  Future<Data?> form(
    String title,
    List<F> fields, {
    Data? initial,
    String? Function(Data)? check,
    String submit = 'Guardar',
    Widget Function(Data)? preview,
    Future<bool> Function(Data)? onSave,
  }) async {
    final d = <String, dynamic>{...?initial};
    final key = GlobalKey<FormState>();
    int scanId = 0;
    String? error;
    bool saving = false;
    for (final f in fields) {
      if (f.options != null && !f.options!.contains(d[f.key])) {
        d[f.key] = f.options!.firstOrNull;
      }
    }
    return adaptiveModal<Data>(
      context,
      StatefulBuilder(
        builder: (ctx, update) {
          void change(String k, dynamic v) => update(() {
            d[k] = v;
            error = null;
          });
          Future<void> image(ImageSource source) async {
            try {
              final file = await OwnerPin.instance.picking(() => ImagePicker().pickImage(
                source: source,
                maxWidth: s.data['photoMode'] == 'balanced' ? 900 : 700,
                maxHeight: s.data['photoMode'] == 'balanced' ? 900 : 700,
                imageQuality: 72,
              ));
              if (file == null) return;
              final bytes = await file.readAsBytes();
              if (bytes.length > 4000000)
                throw StateError('Foto demasiado grande');
              final compressed = await launchPhoto({'source': base64Encode(bytes), 'size': 800}).result;
              if (ctx.mounted) {
                update(() {
                  d.remove('_photoSpec');
                  d.remove('originalImage');
                  d['image'] = compressed;
                });
              }
            } catch (e) {
              if (ctx.mounted) {
                update(() => error = 'No se pudo cargar la foto');
              }
            }
          }

          Widget input(F f) {
            final k = f.key;
            final value = d[k]?.toString() ?? '';
            final label = f.label + (f.optional ? ' (opcional)' : '');
            if (k == 'newPrice' && d['updatePrice'] != 'Sí') return const SizedBox.shrink();
            if (f.type == 'heading') return section(f.label);
            if (f.type == 'image' || f.type == 'imageSimple') {
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      photo(d, size: 64),
                      IconButton.filledTonal(
                        tooltip: 'Tomar foto',
                        onPressed: () => image(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                      ),
                      IconButton.filledTonal(
                        tooltip: 'Galería',
                        onPressed: () => image(ImageSource.gallery),
                        icon: const Icon(Icons.image_outlined),
                      ),
                      if (value.isNotEmpty && f.type == 'image')
                        OutlinedButton.icon(
                          onPressed: () async {
                            final spec = await photoStudio(
                              ctx,
                              value,
                              performance:
                                  s.data['photoMode'] as String? ?? 'light',
                            );
                            if (ctx.mounted && spec?['preview'] is String)
                              change(k, spec!['preview'] as String);
                          },
                          icon: const Icon(Icons.crop_rotate),
                          label: Text(
                            d['_photoSpec'] != null
                                ? 'Edición programada'
                                : 'Editar foto',
                          ),
                        ),
                      if (value.isNotEmpty)
                        IconButton(
                          onPressed: () => update(() {
                            d[k] = '';
                            d.remove('_photoSpec');
                            d.remove('originalImage');
                          }),
                          icon: const Icon(Icons.close),
                        ),
                    ],
                  ),
                ),
              );
            }
            // Editor de códigos alternativos: cada código se guarda por separado.
            if (f.type == 'codes') {
              final codes = extraCodes(d);
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f.label), const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final code in codes) InputChip(label: Text(code), onDeleted: () => change(k, codes.where((v) => v != code).join('; '))),
                ]),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final mode in ['Escribir', 'Escanear', 'Generar'])
                    OutlinedButton(onPressed: () async {
                      String? code;
                      if (mode == 'Generar') { code = s.newBarcode(reserved: productCodes(d)); }
                      else if (mode == 'Escanear') { code = await camera(ctx); if (code == '' && ctx.mounted) { final result = await form('Agregar código', [const F('code', 'Código de barras')]); code = result?['code']; } }
                      else { final result = await form('Agregar código', [const F('code', 'Código de barras')]); code = result?['code']; }
                      if (!ctx.mounted || code == null || code.isEmpty) return;
                      if (RegExp(r'[;,\n]').hasMatch(code)) { update(() => error = 'El código no puede contener separadores'); return; }
                      final existing = s.product(code);
                      if (productCodes(d).contains(code) || (existing != null && existing['sku'] != d['sku'])) { update(() => error = 'Código ya registrado'); return; }
                      change(k, [...codes, code].join('; '));
                    }, child: Text(mode)),
                ]),
              ]);
            }
            if (f.type == 'switch') {
              return SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(f.label),
                value: value == 'Sí',
                onChanged: (v) => change(k, v ? 'Sí' : 'No'),
              );
            }
            if (f.type == 'variantChoice') {
              final row = s.find(k == 'color' ? 'productColors' : 'productSizes', value);
              return InkWell(
                borderRadius: BorderRadius.circular(AppRadius.md),
                onTap: () async {
                  final picked = await pickVariant(ctx, s, k, value);
                  if (ctx.mounted && picked != null) change(k, picked);
                },
                child: InputDecorator(
                  decoration: InputDecoration(labelText: label, floatingLabelBehavior: FloatingLabelBehavior.always, suffixIcon: const Icon(Icons.expand_more)),
                  child: Row(children: [
                    if (k == 'color' && row != null) ...[colorDot(row, size: 20), const SizedBox(width: 10)],
                    Expanded(child: Text(value.isEmpty ? 'Sin especificar' : value, overflow: TextOverflow.ellipsis)),
                  ]),
                ),
              );
            }
            if (f.type == 'catalogChoice') {
              final collection = k == 'variantType' ? 'variantTypes' : k == 'color' ? 'productColors' : k == 'category'
                  ? 'categories'
                  : k == 'subcategory'
                  ? 'subcategories'
                  : 'units';
              final items = <String>[
                if (k == 'variantType' || k == 'color') 'Sin especificar',
                if ((k == 'variantType' || k == 'color') && value.isNotEmpty && !s.names(collection).contains(value) && value != 'Sin especificar') value,
                if (k == 'category') 'Sin categoría',
                if (k == 'subcategory') 'Sin subcategoría',
                for (final r in s.rows(collection))
                  if (k != 'subcategory' || r['parent'] == d['category'])
                    r['name'].toString(),
              ];
              final current = items.contains(value) ? value : items.first;
              d[k] = current;
              return Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final picked = await choose(
                          ctx,
                          f.label,
                          items.toSet().toList(),
                        );
                        if (!ctx.mounted || picked == null) return;
                        update(() {
                          d[k] = picked;
                          if (k == 'category')
                            d['subcategory'] = 'Sin subcategoría';
                        });
                      },
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('${f.label} · $current'),
                      ),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Crear ${f.label}',
                    onPressed:
                        k == 'subcategory' && d['category'] == 'Sin categoría'
                        ? null
                        : () async {
                            final fresh = await form(
                              'Nueva ${f.label}',
                              [nameField],
                              check: (row) =>
                                  [
                                        'Sin categoría',
                                        'Sin subcategoría', 'Sin especificar',
                                      ].contains(row['name']) ||
                                      s
                                          .rows(collection)
                                          .any(
                                            (r) =>
                                                r['name']
                                                    .toString()
                                                    .toLowerCase() ==
                                                row['name']
                                                    .toString()
                                                    .toLowerCase(),
                                          )
                                  ? 'Nombre repetido o reservado'
                                  : null,
                            );
                            if (!ctx.mounted || fresh == null) return;
                            final ok = await save(
                              () => s.rows(collection).add({
                                'name': fresh['name'],
                                if (k == 'subcategory') 'parent': d['category'],
                              }),
                            );
                            if (ctx.mounted && ok)
                              update(() {
                                d[k] = fresh['name'];
                                if (k == 'category')
                                  d['subcategory'] = 'Sin subcategoría';
                              });
                          },
                    icon: const Icon(Icons.add),
                  ),
                ],
              );
            }
            if (f.options != null) {
              final items = f.options!.toSet().toList();
              if (items.length > 8) {
                return FormField<String>(
                  initialValue: d[k],
                  validator: (v) => validateField(f, v ?? '', d),
                  builder: (state) => InkWell(
                    onTap: () async {
                      final picked = await choose(ctx, f.label, items);
                      if (ctx.mounted && picked != null) {
                        state.didChange(picked);
                        change(k, picked);
                      }
                    },
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: label,
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        errorText: state.errorText,
                        suffixIcon: const Icon(Icons.search),
                      ),
                      child: Text(value),
                    ),
                  ),
                );
              }
              return DropdownButtonFormField<String>(
                initialValue: d[k],
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: label,
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  prefixIcon: const Icon(Icons.list_alt_rounded),
                ),
                items: [
                  for (final v in items)
                    DropdownMenuItem(
                      value: v,
                      child: Text(v, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => change(k, v),
                validator: (v) => validateField(f, v ?? '', d),
              );
            }
            final calendar = f.type == 'date',
                barcode = f.type == 'barcode',
                numeric = ['money', 'quantity'].contains(f.type);
            return TextFormField(
              key: ValueKey(
                calendar
                    ? '$k$value'
                    : barcode
                    ? '$k$scanId'
                    : k,
              ),
              initialValue: value,
              readOnly: calendar || f.type == 'locked',
              autofocus: k == 'code',
              maxLength: k == 'description' || k == 'extraCodes' ? 500 : 120,
              maxLines: k == 'description' || k == 'extraCodes' ? 2 : 1,
              decoration: InputDecoration(
                labelText: label,
                floatingLabelBehavior: FloatingLabelBehavior.always,
                counterText: '',
                prefixIcon: Icon(
                  numeric
                      ? Icons.numbers
                      : calendar
                      ? Icons.event
                      : Icons.edit_outlined,
                  size: 19,
                ),
                suffixIcon: barcode || k == 'code'
                    ? IconButton(
                        icon: const Icon(Icons.qr_code_scanner),
                        onPressed: () async {
                          var code = await camera(ctx);
                          if (code == '' && ctx.mounted) { final result = await form('Ingresar código', [const F('value', 'Código de barras')]); code = result?['value']; }
                          if (ctx.mounted && code != null && code.isNotEmpty) {
                            scanId++;
                            change(k, code);
                          }
                        },
                      )
                    : calendar
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => update(() {
                          d[k] = '';
                        }),
                      )
                    : null,
              ),
              inputFormatters: f.type == 'money' ? moneyInput
                  : f.type == 'quantity' ? quantityInput : null,
              keyboardType: numeric
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : f.type == 'email'
                  ? TextInputType.emailAddress
                  : f.key == 'ruc' || f.key == 'phone'
                  ? TextInputType.phone
                  : TextInputType.text,
              onTap: calendar
                  ? () async {
                      final day = await showDatePicker(
                        context: ctx,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                        initialDate: DateTime.tryParse(value) ?? DateTime.now(),
                      );
                      if (ctx.mounted && day != null) {
                        change(k, day.toIso8601String().substring(0, 10));
                      }
                    }
                  : null,
              onChanged: (v) => change(k, v.trim()),
              validator: (v) => validateField(f, v?.trim() ?? '', d),
            );
          }

          Future<void> finish() async {
            if (saving || !key.currentState!.validate()) return;
            final issue = check?.call(d);
            if (issue != null) {
              update(() => error = issue);
              return;
            }
            if (onSave != null) {
              FocusScope.of(ctx).unfocus();
              update(() { saving = true; error = null; });
              try {
                if (!await onSave(Map<String,dynamic>.from(d))) {
                  if (ctx.mounted) update(() => error = 'No se pudo guardar. Inténtalo nuevamente.');
                  return;
                }
              } catch (_) {
                if (ctx.mounted) update(() => error = 'No se pudo guardar. Revisa los datos.');
                return;
              } finally {
                if (ctx.mounted) update(() => saving = false);
              }
            }
            if (ctx.mounted) Navigator.pop(ctx, d);
          }

          return PopScope(canPop: !saving, child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: fields.length > 5 ? 820 : 500,
                maxHeight: MediaQuery.sizeOf(ctx).height * .9,
              ),
              child: Form(
                key: key,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                      child: Row(children: [
                        Expanded(child: section(title)),
                        IconButton(tooltip: 'Cerrar', onPressed: saving ? null : () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                      ]),
                    ),
                    const Divider(height: 1),
                    Flexible(
                      child: AbsorbPointer(absorbing: saving, child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(14, 16, 14, 6),
                        child: stack([
                          LayoutBuilder(builder: (_, b) {
                            final groups = <List<F>>[[]];
                            for (final f in fields) {
                              if (f.type == 'heading' && groups.last.isNotEmpty) groups.add([]);
                              groups.last.add(f);
                            }
                            return Column(children: [
                              for (final group in groups)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Card(
                                    child: Padding(
                                      padding: EdgeInsets.all(b.maxWidth >= 560 ? 20 : 14),
                                      child: LayoutBuilder(builder: (_, inner) {
                                        final width = inner.maxWidth;
                                        return Wrap(spacing: 16, runSpacing: 18, children: [
                                          for (final f in group)
                                            SizedBox(
                                              width: ['heading', 'image', 'imageSimple', 'barcode', 'codes'].contains(f.type) ||
                                                  ['name', 'description', 'note'].contains(f.key) || width < 520 ? width : (width - 16) / 2,
                                              child: input(f),
                                            ),
                                        ]);
                                      }),
                                    ),
                                  ),
                                ),
                            ]);
                          }),
                          if (preview != null) preview(d),
                          if (d['_photoSpec'] != null)
                            const Text('La fotografía se procesará después de guardar el producto. Revisa el resultado en Estudio.'),
                        ]),
                      )),
                    ),
                    if (error != null)
                      Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 8), child: Text(error!, style: TextStyle(color: colors.error))),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      child: Wrap(
                        alignment: WrapAlignment.end, spacing: 12, runSpacing: 8,
                        children: [
                          OutlinedButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Cancelar')),
                          FilledButton.icon(onPressed: saving ? null : finish, icon: const Icon(Icons.check), label: Text(saving ? 'Guardando…' : submit)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ));
        },
      ),
      dismissible: onSave == null,
      maxWidth: fields.length > 5 ? 820 : 500,
    );
  }

  /// Obtiene un código mediante el flujo de lectura disponible.
  @override
  Future<String?> readCode() async {
    final code = await camera(context);
    if (code == null || code.isNotEmpty || !mounted) return code;
    final result = await form('Buscar código', [
      const F('code', 'Código de barras o SKU', type: 'barcode'),
    ], submit: 'Buscar');
    return result?['code'];
  }
}

/// Selector adaptable: diálogo en escritorio, hoja modal en dispositivos móviles.

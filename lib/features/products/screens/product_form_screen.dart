// GUÍA DE MANTENIMIENTO: Formulario de alta y edición. draft contiene los cambios temporales; change actualiza un campo; save valida y llama al repositorio.
// Formulario real de producto. Cada campo está declarado explícitamente aquí.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:pos_pro/services/security/owner_pin.dart';
import 'package:pos_pro/features/learn/screens/lessons_screen.dart';
import 'package:pos_pro/shared/number_input.dart';
import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/classification_repository.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/brands/widgets/brand_selector.dart';
import 'package:pos_pro/features/classification/widgets/category_selector.dart';
import 'package:pos_pro/features/inventory/screens/inventory_detail_screen.dart';
import 'package:pos_pro/features/products/repositories/product_repository.dart';
import 'package:pos_pro/features/products/widgets/product_codes.dart';
import 'package:pos_pro/features/products/widgets/product_photo.dart';
import 'package:pos_pro/features/products/widgets/product_variant_fields.dart';
import 'package:pos_pro/features/units/widgets/unit_selector.dart';
import 'package:pos_pro/features/variants/models/variant_options.dart';
import 'package:pos_pro/features/variants/screens/variants_screen.dart';
import 'package:pos_pro/services/photos/photo_engine.dart';
import 'package:pos_pro/services/photos/photo_run.dart';
import 'package:pos_pro/services/scanner/barcode_scanner.dart';
import 'package:pos_pro/shared/widgets/app_dialog.dart';
import 'package:pos_pro/shared/widgets/app_input.dart';
import 'package:pos_pro/shared/widgets/app_select.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/form_card.dart';
import 'package:pos_pro/shared/widgets/product_image.dart';

class ProductFormScreen extends StatefulWidget {
  final ProductRepository repository;
  final ClassificationRepository classification;
  final Data? product;
  final Data? variantOf;
  final Future<bool> Function(Data)? onDelete;
  final String scannedCode;
  final Future<PhotoSpec?> Function(BuildContext context, String source)
  onPhotoStudio;
  const ProductFormScreen({
    super.key,
    required this.repository,
    required this.classification,
    required this.onPhotoStudio,
    this.product,
    this.variantOf,
    this.scannedCode = '',
    this.onDelete,
  });
  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final formKey = GlobalKey<FormState>();
  late final Data draft = widget.repository.draft(
    original: widget.product,
    code: widget.scannedCode,
  )..addAll(widget.variantOf == null ? <String, dynamic>{} : {
    for (final key in ['name','category','subcategory','brand','unit','image','description','galleryImages'])
      if (widget.variantOf!.containsKey(key)) key: widget.variantOf![key],
    if (widget.product == null) ...<String, dynamic>{'cost': '0', 'price': '0', 'stock': '0', 'min': '0'},
    'variantParent': productGroup(widget.variantOf!),
  });
  Shop get shop => widget.repository.shop;
  bool get editing => widget.product != null;
  bool dirty = false, saving = false, leaving = false, confirming = false;
  int barcodeRevision = 0;
  int sharedRevision = 0;
  bool get inherited => widget.variantOf != null || linkTarget != null;
  String? linkTarget;
  bool unlinkRequested = false;
  String groupKey(Data p) => productGroup(p);
  List<Data> get linkedProducts {
    if (unlinkRequested && linkTarget == null) return [];
    final target = linkTarget == null ? draft : shop.product(linkTarget!) ?? draft;
    return shop.rows('products').where((p) => p['sku'] != draft['sku'] && p['archived'] != true && groupKey(p) == groupKey(target)).toList();
  }
  Future<void> chooseLinkedProduct() async {
    final items = shop.rows('products').where((p) => p['sku'] != draft['sku'] && p['archived'] != true && !linkedProducts.any((r) => r['sku'] == p['sku'])).toList();
    if (items.isEmpty) { setState(() => error = 'No hay otros productos disponibles'); return; }
    final labels = [for (var i = 0; i < items.length; i++) '${i+1}. ${productDisplayName(items[i])}'];
    final selected = await selectOption(context, 'Vincular producto', labels);
    if (!mounted || selected == null || !labels.contains(selected)) return;
    final target = items[labels.indexOf(selected)];
    setState(() {
      linkTarget = '${target['sku']}';
      for (final key in ['name', 'category', 'subcategory', 'brand', 'description']) {
        draft[key] = target[key] ?? (key == 'category' ? 'Sin categoría' : key == 'subcategory' ? 'Sin subcategoría' : key == 'brand' ? 'Sin marca' : '');
      }
      if (value('image').isEmpty) draft['image'] = target['image'];
      sharedRevision++; unlinkRequested = false; dirty = true; error = null;
    });
  }
  Future<void> configureVariants() async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (ctx) => Scaffold(
        appBar: AppBar(title: const Text('Variantes')),
        body: SafeArea(child: VariantSettingsScreen(
          shop: shop,
          onSave: widget.repository.commit,
          onBack: () => Navigator.pop(ctx),
        )),
      ),
    ));
    if (mounted) setState(() {});
  }

  Widget linkedSection() => FormCard(
    contained: true,
    title: 'Variantes',
    icon: Icons.layers_outlined,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Align(alignment: Alignment.centerLeft, child: LessonHelp('variantes')),
        ProductVariantFields(
          shop: shop,
          product: draft,
          onSaveOption: widget.repository.commit,
          enabled: !saving,
          onConfigure: configureVariants,
          onChanged: (values) => setState(() {
            draft.addAll(values);
            dirty = true;
            error = null;
          }),
        ),
        const Divider(),
        Text('Presentaciones vinculadas',
          style: Theme.of(context).textTheme.titleSmall),
        if (linkedProducts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Vincula otra versión del mismo producto para elegirla al vender.'),
          ),
        for (final p in linkedProducts)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.inventory_2_outlined),
            title: Text(productDisplayName(p)),
            subtitle: Text('${money(cents(p['price']))} · Stock: ${p['stock']} ${p['unit']}'),
          ),
        OutlinedButton.icon(
          onPressed: saving ? null : chooseLinkedProduct,
          icon: const Icon(Icons.link),
          label: const Text('Vincular producto existente'),
        ),
        if (editing && linkedProducts.isNotEmpty)
          TextButton.icon(
            onPressed: saving ? null : () => setState(() {
              unlinkRequested = true;
              linkTarget = null;
              dirty = true;
              error = null;
            }),
            icon: const Icon(Icons.link_off),
            label: const Text('Desvincular este producto'),
          ),
        if (linkTarget != null || unlinkRequested)
          const Text('El cambio se aplicará al guardar.'),
      ],
    ),
  );
  String? error;
  String value(String key) => (draft[key] ?? '').toString();
  void change(String key, dynamic v) => setState(() {
    draft[key] = v;
    dirty = true;
    error = null;
  });

  String? numeric(
    String? text, {
    bool optional = false,
    bool quantity = false,
  }) {
    final raw = (text ?? '').trim();
    if (raw.isEmpty) return optional ? null : 'Completa este campo';
    if ((quantity ? quantityPattern : moneyPattern).hasMatch(raw)) return null;
    if (quantity && number(raw) >= 1000000) return 'Máximo 999999';
    if (!quantity && cents(raw) > maxMoney) return 'Máximo ${money(maxMoney)}';
    return 'Ingresa un número válido';
  }

  Future<void> pickImage(ImageSource source) async {
    try {
      final size = shop.data['photoMode'] == 'balanced' ? 900.0 : 700.0;
      final file = await OwnerPin.instance.picking(() => ImagePicker().pickImage(
        source: source,
        maxWidth: size,
        maxHeight: size,
        imageQuality: 72,
      ));
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length > 4000000) {
        setState(() => error = 'Foto demasiado grande');
        return;
      }
      final compressed = await launchPhoto({
        'source': base64Encode(bytes),
        'size': size.toInt(),
      }).result;
      if (!mounted) return;
      setState(() {
        draft['image'] = compressed;
        draft.remove('_photoSpec');
        draft.remove('originalImage');
        dirty = true;
      });
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudo abrir la imagen');
    }
  }

  List<String> get gallery =>
      List<String>.from(draft['galleryImages'] as List? ?? []);
  bool pickingGallery = false;
  Future<void> addGallery() async {
    if (gallery.length >= 4 || pickingGallery || saving) return;
    setState(() => pickingGallery = true);
    try {
      final files = await OwnerPin.instance.picking(() => ImagePicker().pickMultiImage(maxWidth: 800, maxHeight: 800, imageQuality: 75));
      final photos = gallery;
      for (final file in files.take(4 - photos.length)) {
        final bytes = await file.readAsBytes();
        if (bytes.length > 4000000) continue;
        final compressed = await launchPhoto({'source': base64Encode(bytes), 'size': 700}).result;
        if (!mounted) return;
        photos.add(compressed);
      }
      if (mounted) change('galleryImages', photos);
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudieron abrir todas las fotos');
    } finally {
      if (mounted) setState(() => pickingGallery = false);
    }
  }

  Future<void> editGallery(int index) async {
    final photos = gallery;
    final spec = await widget.onPhotoStudio(context, photos[index]);
    if (!mounted || spec?['preview'] is! String) return;
    photos[index] = spec!['preview'] as String;
    change('galleryImages', photos);
  }

  Future<String?> manualCode() async {
    String entered = '';
    final key = GlobalKey<FormState>();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AppDialog(
        title: 'Código de barras',
        icon: Icons.qr_code_2,
        secondary: OutlinedButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        primary: FilledButton(
          onPressed: () {
            if (key.currentState!.validate()) Navigator.pop(ctx, entered);
          },
          child: const Text('Aceptar'),
        ),
        child: Form(
          key: key,
          child: AppInput(
            label: 'Código',
            value: '',
            onChanged: (v) => entered = v.trim(),
            validator: (v) =>
                (v ?? '').trim().isEmpty ? 'Ingresa un código' : null,
          ),
        ),
      ),
    );
  }

  Future<String?> scan() async {
    final result = await camera(context);
    if (result == '' && mounted) return manualCode();
    return result;
  }

  Future<void> setPrimary({bool generate = false}) async {
    final code = (generate ? shop.newBarcode(reserved: productCodes(draft)) : await scan())?.trim();
    if (!mounted || code == null || code.isEmpty) return;
    final other = shop.product(code);
    if (RegExp(r'[;,\n]').hasMatch(code) || (other != null && other['sku'] != widget.product?['sku'])) {
      setState(() => error = 'Código ya registrado o inválido');
      return;
    }
    if (code == value('barcode')) return;
    if (value('barcode').trim().isNotEmpty) {
      final ok = await confirmDialog(
      context,
      title: '¿Reemplazar código?',
      message: 'Se cambiará ${value('barcode')} por $code.',
      action: 'Reemplazar',
      icon: Icons.qr_code_2,
    );
      if (!mounted || ok != true) return;
    }
    setState(() { draft['barcode'] = code; barcodeRevision++; dirty = true; error = null; });
  }

  Future<void> close() async {
    if (saving || leaving || confirming) return;
    if (dirty) {
      confirming = true;
      final ok = await confirmDialog(
      context,
      title: '¿Descartar cambios?',
      message: 'Lo que cambiaste en este producto no se ha guardado. Las categorías o marcas que creaste sí se conservan.',
      action: 'Descartar',
      cancel: 'Seguir aquí',
      danger: true,
      icon: Icons.edit_off_outlined,
    );
      confirming = false;
      if (ok != true || !mounted) return;
    }
    leaving = true;
    Navigator.pop(context);
  }

  Future<void> save({bool addAnother = false}) async {
    if (saving) return;
    if (!formKey.currentState!.validate()) {
      setState(() => error = 'Revisa los campos señalados');
      return;
    }
    // Mantiene los importes de ofertas/mayorista aunque se desactiven: los switches controlan su uso.
    final issue = widget.repository.validate(
      draft,
      originalSku: widget.product?['sku']?.toString(),
    );
    if (issue != null) {
      setState(() => error = issue);
      return;
    }
    final group = productGroup(linkTarget == null ? draft : shop.product(linkTarget!) ?? draft);
    final linkIssue = unlinkRequested && linkTarget == null ? null :
        linkedPresentationIssue(shop.rows('products'), draft,
          group: group,
          previous: widget.product,
          changedGroup: widget.product != null && productGroup(widget.product!) != group);
    if (linkIssue != null) {
      setState(() => error = linkIssue);
      return;
    }
    if (editing && (cents(widget.product!['price']) != cents(draft['price']) || cents(widget.product!['cost']) != cents(draft['cost']))) {
      final accepted = await confirmDialog(
      context,
      title: '¿Cambiar precio o costo?',
      message: 'Se usará en las próximas ventas. Las anteriores conservan sus importes; el stock y el historial no cambian.',
      action: 'Guardar',
      icon: Icons.sell_outlined,
    );
      if (!mounted || accepted != true) return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final result = await widget.repository.saveLinked(
        draft, linkTarget: linkTarget, unlink: unlinkRequested,
        originalSku: widget.product?['sku']?.toString(),
      );
      if (!mounted) return;
      if (result == null) {
        setState(() {
          saving = false;
          error = 'No se pudo guardar. Tus cambios siguen en pantalla.';
        });
        return;
      }
      leaving = true;
      Navigator.pop(context, <String, dynamic>{
        'product': result,
        'photoSpec': draft['_photoSpec'],
        'addAnother': addAnother,
      });
    } catch (e) {
      if (mounted)
        setState(() {
          saving = false;
          error = e.toString();
        });
    }
  }

  Widget priceInput(
    String key,
    String label, {
    bool optional = false,
    bool quantity = false,
  }) => AppInput(
    label: label,
    value: value(key),
    onChanged: (v) => change(key, v.trim()),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: quantity ? quantityInput : moneyInput,
    validator: (v) => numeric(v, optional: optional, quantity: quantity),
  );
  Widget lotControls([Data? target]) {
    final row = target ?? draft;
    final existing = shop.product('${row['sku']}') != null;
    String field(String key) => '${row[key] ?? ""}';
    void update(String key, String v) => setState(() { row[key] = v; dirty = true; });
    final mode = stockMode(row);
    final enabled = shop.data['lotsEnabled'] == true && !saving;
    final pending = existing ? lotUnits(row['stock']) - trackedUnits(row) : lotUnits(row['stock']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        const Row(children: [
          Expanded(child: FieldLabel('Control de existencias')),
          LessonHelp('lotes'),
        ]),
        SwitchListTile(contentPadding: EdgeInsets.zero,
          title: const Text('Controlar por lotes'),
          value: mode != 'simple',
          onChanged: enabled ? (v) => update('stockMode', v ? 'lots' : 'simple') : null),
        if (mode != 'simple') ...[
          SwitchListTile(contentPadding: EdgeInsets.zero,
            title: const Text('Controlar vencimientos'),
            subtitle: const Text('Prioriza los lotes próximos a vencer'),
            value: mode == 'expiry',
            onChanged: enabled ? (v) => update('stockMode', v ? 'expiry' : 'lots') : null),
          SwitchListTile(contentPadding: EdgeInsets.zero,
            title: const Text('Confirmar lotes al vender'),
            subtitle: const Text('Selecciona los lotes físicos antes del cobro. Desactivado: FIFO/FEFO automático.'),
            value: row['manualLots'] == 'Sí',
            onChanged: saving ? null : (v) => update('manualLots', v ? 'Sí' : 'No')),
          if (existing) ...[
            for (final lot in productLots(row))
              ListTile(contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.edit_calendar_outlined),
                onTap: saving ? null : () async {
                  final sku = '${row['sku']}';
                  final current = shop.product(sku);
                  if (current == null) return;
                  final match = productLots(current).where((l) => lotSnapshot(l) == lotSnapshot(lot)).firstOrNull;
                  if (match == null) return;
                  await editProductLot(context, shop, sku, match, widget.repository.commit);
                  if (!mounted) return;
                  setState(() { row['lots'] = productLots(shop.product(sku)!).map((l) => Map<String, dynamic>.of(l)).toList(); });
                },
                title: Text('${lot['numeroLote']}'),
                subtitle: Text('Vence: ${lotDisplayDate(lot['fechaVencimiento'])}'),
                trailing: Text('${lot['cantidad']} ${field('unit')}')),
            const Text('Toca un lote para corregir su número o vencimiento. Registra cantidades desde Inventario.'),
          ],
          if (pending > 0) ...[
            const SizedBox(height: 12),
            Text(existing ? 'Asignar saldo sin lote: ${qty(pending / 1000)} ${field('unit')}. No aumenta el stock.' : 'Datos del lote inicial'),
            AppInput(label: 'Nombre o número de lote', value: field('_initialLot'),
              onChanged: (v) => update('_initialLot', v),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Ingresa el lote' : null),
            if (mode == 'expiry') ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(field('_initialExpiry').isEmpty ? 'Fecha de vencimiento' : field('_initialExpiry')),
                onPressed: saving ? null : () async {
                  final selected = await showDatePicker(context: context,
                    initialDate: DateTime.tryParse(field('_initialExpiry')) ?? DateTime.now(),
                    firstDate: DateTime(2000), lastDate: DateTime(2100));
                  if (selected != null && mounted) update('_initialExpiry', selected.toIso8601String().substring(0, 10));
                },
              ),
            ],
          ],
        ],
      ],
    );
  }
  /// Celular: uno debajo del otro. Escritorio: a la derecha, en una línea.
  List<Widget> _saveButtons() {
    final wide = AppLayout.desk(context);
    final main = FilledButton.icon(
      onPressed: saving ? null : () => save(),
      icon: const Icon(Icons.check),
      label: Text(saving ? 'Guardando…' : 'Guardar producto'));
    final another = shop.variantsEnabled || productPresentation(draft).isNotEmpty ||
        linkedProducts.isNotEmpty ? TextButton.icon(
      onPressed: saving ? null : () => save(addAnother: true),
      icon: const Icon(Icons.add),
      label: const Text('Guardar y agregar otra variante')) : null;
    return wide
        ? [Align(alignment: Alignment.centerRight, child: Wrap(
            spacing: 12, runSpacing: 8, alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center, children: [?another, main]))]
        : [SizedBox(width: double.infinity, child: main), ?another];
  }

  Widget toggle(String key, String title) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    value: value(key) == 'Sí',
    onChanged: (v) => change(key, v ? 'Sí' : 'No'),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final title = editing ? 'Editar producto' : widget.variantOf != null ? 'Nueva variante' : 'Nuevo producto';
    return PopScope<Data>(
      canPop: !dirty && !saving || leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) close();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          leading: IconButton(
            tooltip: 'Volver',
            onPressed: saving ? null : close,
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        body: SafeArea(
          top: false,
          child: AbsorbPointer(
            absorbing: saving,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: _ProductSections(
                      children: [
                        FormCard(
                          contained: true,
                          title: inherited ? 'Datos del producto vinculado' : 'Producto',
                          icon: Icons.inventory_2_outlined,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (inherited) Padding(
                                padding: const EdgeInsets.only(bottom: 16),
                                child: Text('Nombre, categoría y marca ya completados. Puedes revisar los datos antes de guardar.', style: Theme.of(context).textTheme.bodySmall),
                              ),
                              ProductPhoto(
                                product: draft,
                                onPick: pickImage,
                                onRemove: () => setState(() {
                                  draft['image'] = '';
                                  draft.remove('originalImage');
                                  draft.remove('_photoSpec');
                                  dirty = true;
                                }),
                                onEdit: () async {
                                  final spec = await widget.onPhotoStudio(
                                    context,
                                    value('image'),
                                  );
                                  if (mounted && spec?['preview'] is String)
                                    setState(() {
                                      draft.remove('originalImage');
                                      draft['image'] = spec!['preview'];
                                      draft.remove('_photoSpec');
                                      dirty = true;
                                    });
                                },
                              ),
                              if (shop.data['multiplePhotosEnabled'] ==
                                  true) ...[
                                const SizedBox(height: 16),
                                Text(
                                  'Fotos adicionales (${gallery.length}/4)',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (var i = 0; i < gallery.length; i++)
                                      SizedBox(
                                        width: 112,
                                        child: Column(
                                          children: [
                                            StoredImage(gallery[i], width: 100, height: 100, cacheWidth: 240),
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                IconButton(
                                                  tooltip: 'Editar foto',
                                                  onPressed: () =>
                                                      editGallery(i),
                                                  icon: const Icon(
                                                    Icons.edit_outlined,
                                                  ),
                                                ),
                                                IconButton(
                                                  tooltip: 'Eliminar foto',
                                                  onPressed: () => change(
                                                    'galleryImages',
                                                    gallery..removeAt(i),
                                                  ),
                                                  icon: const Icon(
                                                    Icons.delete_outline,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            TextButton(
                                              onPressed: () => setState(() {
                                                final photos = gallery;
                                                final old = value('image');
                                                draft['image'] = photos
                                                    .removeAt(i);
                                                if (old.isNotEmpty)
                                                  photos.insert(i, old);
                                                draft['galleryImages'] = photos;
                                                draft.remove('originalImage');
                                                draft.remove('_photoSpec');
                                                dirty = true;
                                              }),
                                              child: const Text('Principal'),
                                            ),
                                          ],
                                        ),
                                      ),
                                    if (gallery.length < 4)
                                      OutlinedButton.icon(
                                        onPressed: pickingGallery ? null : addGallery,
                                        icon: const Icon(
                                          Icons.add_photo_alternate_outlined,
                                        ),
                                        label: const Text('Añadir fotos'),
                                      ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 20),
                              AppInput(
                                key: ValueKey('name-$sharedRevision'),
                                label: 'Nombre',
                                value: value('name'),
                                hint: 'Nombre del producto',
                                onChanged: (v) => change('name', v.trim()),
                                validator: (v) => (v ?? '').trim().isEmpty
                                    ? 'Completa este campo'
                                    : null,
                              ),
                              const SizedBox(height: 12),
                              AppInput(
                                key: ValueKey('description-$sharedRevision'),
                                label: 'Descripción (opcional)',
                                value: value('description'),
                                maxLines: 2,
                                onChanged: (v) =>
                                    change('description', v.trim()),
                              ),
                            ],
                          ),
                        ),
                        FormCard(
                          contained: true,
                          title: 'Código de barras',
                          icon: Icons.qr_code_2,
                          child: ProductCodes(
                            product: draft,
                            editing: editing,
                            revision: barcodeRevision,
                            onSku: (v) => change('sku', v.trim()),
                            onBarcode: (v) => change('barcode', v.trim()),
                            onScan: () => setPrimary(),
                            onGenerate: () => setPrimary(generate: true),
                            onAdd: () => setPrimary(),
                            onLink: null,

                            onRemove: (v) {
                              if (value('barcode') == v) {
                                change('barcode', '');
                              } else {
                                change(
                                  'extraCodes',
                                  extraCodes(draft)
                                      .where((code) => code != v)
                                      .join('; '),
                                );
                              }
                            },
                          ),
                        ),
                        FormCard(
                          contained: true,
                          key: ValueKey('classification-$sharedRevision'),
                          title: 'Clasificación',
                          icon: Icons.category_outlined,
                          child: FormGrid(
                            children: [
                              CategorySelector(
                                repo: widget.classification,
                                kind: ClassificationKind.category,
                                value: value('category'),
                                onChanged: (v) {
                                  if (v != value('category')) {
                                    setState(() {
                                      draft['category'] = v;
                                      draft['subcategory'] = 'Sin subcategoría';
                                      dirty = true;
                                      error = null;
                                    });
                                  }
                                },
                              ),
                              if (shop.subcategoriesEnabled)
                                CategorySelector(
                                  repo: widget.classification,
                                  kind: ClassificationKind.subcategory,
                                  parent: value('category'),
                                  value: value('subcategory'),
                                  onChanged: (v) => change('subcategory', v),
                                ),
                              BrandSelector(
                                repo: widget.classification,
                                value: value('brand'),
                                onChanged: (v) => change('brand', v),
                              ),
                              UnitSelector(
                                repo: widget.classification,
                                value: value('unit'),
                                onChanged: (v) => change('unit', v),
                              ),
                            ],
                          ),
                        ),
                        linkedSection(),
                          FormCard(contained: true, title: 'Precios', icon: Icons.payments_outlined, child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              FormGrid(
                                children: [
                                  priceInput('cost', 'Costo (S/)'),
                                  priceInput('price', 'Precio de venta (S/)'),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(AppRadius.md),
                                ),
                                child: Row(
                                  children: [
                                    const Expanded(
                                      child: Text('Margen por unidad'),
                                    ),
                                    Text(
                                      // Sin precio todavía no hay margen que mostrar.
                                      value('price').isEmpty ? '—' : money(
                                        cents(value('price')) -
                                            cents(value('cost')),
                                      ),
                                      style: TextStyle(
                                        color: scheme.onPrimaryContainer,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              toggle('offerEnabled', 'Precio de oferta'),
                              if (value('offerEnabled') == 'Sí')
                                priceInput(
                                  'offerPrice',
                                  'Precio de oferta (S/)',
                                ),
                              toggle('wholesaleEnabled', 'Venta por mayor'),
                              if (value('wholesaleEnabled') == 'Sí')
                                FormGrid(
                                  children: [
                                    priceInput(
                                      'wholesale',
                                      'Precio por mayor (S/)',
                                    ),
                                    priceInput(
                                      'wholesaleMin',
                                      'Cantidad mínima',
                                      quantity: true,
                                    ),
                                  ],
                                ),
                            ],
                          )),
                        FormCard(
                          contained: true,
                          title: 'Opciones adicionales',
                          icon: Icons.layers_outlined,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (editing)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: Text(
                                    'Stock actual: ${value('stock')} ${value('unit')} · se ajusta desde Inventario',
                                  ),
                                ),
                              if (!editing) priceInput('stock', 'Stock inicial', quantity: true),
                              priceInput('min', 'Stock mínimo', quantity: true),
                              if (shop.data['lotsEnabled'] == true || tracksLots(draft)) lotControls(),
                              if (shop.catalogEnabled) ...[
                                const SizedBox(height: 12),
                                toggle('publish', 'Mostrar en catálogo'),
                              ],
                              const SizedBox(height: 12),
                              AppInput(
                                label: 'Observaciones (opcional)',
                                value: value('note'),
                                maxLines: 2,
                                onChanged: (v) => change('note', v.trim()),
                              ),
                            ],
                          ),
                        ),
                        if (editing && widget.onDelete != null)
                          OutlinedButton.icon(
                            onPressed: saving
                                ? null
                                : () async {
                                    if (await widget.onDelete!(
                                          widget.product!,
                                        ) &&
                                        mounted) {
                                      setState(() => leaving = true);
                                      WidgetsBinding.instance
                                          .addPostFrameCallback((_) {
                                            if (mounted) Navigator.pop(context);
                                          });
                                    }
                                  },
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Eliminar / archivar producto'),
                          ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Material(
            color: scheme.surface,
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        error!,
                        style: TextStyle(color: scheme.error),
                      ),
                    ),
                  ..._saveButtons(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Una columna en celular y dos en escritorio, repartidas por alto para que no
/// queden huecos junto a la foto.
class _ProductSections extends StatelessWidget {
  final List<Widget> children;
  const _ProductSections({required this.children});

  int _height(Widget section) => section is! FormCard ? (section is OutlinedButton ? 1 : 6)
      : switch (section.title) {
        'Código de barras' => 3,
        'Clasificación' || 'Precios' => 5,
        _ => 6,
      };

  @override
  Widget build(BuildContext context) => BlockColumns(
    min: 412, max: 2, spacing: AppSpace.lg,
    blocks: [for (final section in children)
      if (section is! SizedBox) (_height(section), section)],
  );
}

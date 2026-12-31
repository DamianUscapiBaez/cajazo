// GUÍA DE MANTENIMIENTO: Conecta el formulario y listado con el shell; abre rutas y coordina movimientos. No es un repositorio independiente.
// Cajita | Gestión de productos, escaneo, movimientos y consultas de inventario.
import 'package:flutter/material.dart';

import 'package:pos_pro/features/security/owner_pin_ui.dart';
import 'package:pos_pro/features/subscriptions/screens/license_sheet.dart';
import 'package:pos_pro/app/app_layout.dart';
import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/classification_repository.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/inventory/screens/inventory_detail_screen.dart';
import 'package:pos_pro/features/photos/screens/photo_editor_screen.dart';
import 'package:pos_pro/features/products/repositories/product_repository.dart';
import 'package:pos_pro/features/products/screens/product_form_screen.dart';
import 'package:pos_pro/features/products/screens/products_screen.dart';
import 'package:pos_pro/services/photos/photo_engine.dart';
import 'package:pos_pro/services/sounds/sounds.dart';
import 'package:pos_pro/shared/form_fields.dart';
import 'package:pos_pro/shared/widgets/app_notice.dart';
import 'package:pos_pro/shared/widgets/app_ui.dart';
import 'package:pos_pro/shared/widgets/lot_selection.dart';
import 'package:pos_pro/shared/widgets/option_picker.dart';

/// Gestión de productos, escaneo, movimientos y consultas de inventario.
mixin ProductsModule on WorkspaceState {
  /// Solicita confirmación antes de retirar un producto individual.
  @override
  Future<void> retireOne(Data p) async {
    if (cart.containsKey(p['sku'])) {
      toast('Retira el producto del carrito primero.');
      return;
    }
    await _retire(p);
  }

  /// Misma pregunta y mismo aviso desde la lista y desde el formulario.
  Future<bool> _retire(Data p) async {
    if (!await ownerAccess(context, detail: 'Para retirar productos') || !mounted) return false;
    final permanent = s.canDeleteProduct(p);
    final name = productDisplayName(p);
    if (!await confirm(
      permanent ? '¿Eliminar $name?' : '¿Archivar $name?',
      detail: permanent
          ? 'Esta acción no se puede deshacer.'
          : 'Se oculta de ventas y catálogo. Conserva las existencias y el Kardex.',
      action: permanent ? 'Eliminar' : 'Archivar',
      danger: permanent,
      icon: permanent ? null : Icons.archive_outlined,
    )) return false;
    final ok = await save(() => s.retireProduct(p));
    if (ok) toast(permanent ? 'Se eliminó $name' : 'Se archivó $name');
    return ok;
  }

  /// Adaptador de navegación. El formulario y repositorio ya son independientes.
  @override
  Future<Data?> editProduct({
    Data? product,
    String code = '',
    Data? variantOf,
  }) async {
    Data? lastSaved;
    while (mounted) {
    if (product == null && !await allowProduct(context, s)) return lastSaved;
    if (!mounted) return lastSaved;
    if (product != null && !await ownerAccess(context, detail: 'Para cambiar un producto')) return lastSaved;
    if (!mounted) return lastSaved;
    final screen = ProductFormScreen(
          repository: ProductRepository(s, save),
          classification: ClassificationRepository(s, save),
          product: product,
          scannedCode: code,
          variantOf: variantOf,
          onDelete: (p) async {
            if (cart.containsKey(p['sku'])) {
              toast('Retira el producto del carrito primero');
              return false;
            }
            return _retire(p);
          },
          onPhotoStudio: (ctx, source) => photoStudio(
            ctx,
            source,
            performance: s.data['photoMode'] as String? ?? 'light',
          ),
        );
    if (!mounted) return lastSaved;
    final pageContext = context;
    if (!pageContext.mounted) return lastSaved;
    final result = AppLayout.desk(pageContext)
        ? await showDialog<Data>(
            context: pageContext,
            barrierDismissible: false,
            builder: (ctx) => Dialog(
              clipBehavior: Clip.antiAlias,
              insetPadding: const EdgeInsets.all(24),
              child: SizedBox(
                width: 1120,
                height: MediaQuery.sizeOf(ctx).height - 64,
                child: screen,
              ),
            ),
          )
        : await Navigator.of(pageContext).push<Data>(
            MaterialPageRoute(builder: (_) => screen),
          );
    if (result == null || !mounted) return lastSaved;
    final saved = result['product'] as Data;
    final spec = result['photoSpec'] as PhotoSpec?;
    toast('${product == null ? 'Se creó' : 'Se actualizó'} ${productDisplayName(saved)}');
    if (spec != null) await enqueuePhoto(saved, spec);
    lastSaved = saved;
    if (result['addAnother'] != true) return saved;
    variantOf = saved;
    product = null;
    code = '';
    }
    return lastSaved;
  }

  /// Solicita cantidad y datos del movimiento de inventario antes de guardarlo.
  @override
  Future<void> movement(Data p, {bool purchase = false}) =>
      stockMovement(p, purchase: purchase);

  @override
  Future<void> stockMovement(
    Data p, {
    bool purchase = false,
    String? direction,
  }) async {
    p = s.product(p['sku'].toString()) ?? p;
    final active = tracksLots(p);
    final type = purchase
        ? 'Compra'
        : direction ??
              await choose(context, 'Movimiento', [
                'Entrada',
                'Salida',
                if (!active) 'Conteo físico',
              ]);
    if (!mounted || type == null) return;
    // Reponer lo puede hacer cualquiera; sacar o corregir existencias, el dueño.
    if (type != 'Entrada' && type != 'Compra' &&
        (!await ownerAccess(context, detail: 'Para sacar o corregir existencias') || !mounted)) return;
    final incoming = type == 'Entrada' || type == 'Compra';
    num delta(Data v) => switch (type) {
      'Salida' => -number(v['qty']),
      'Conteo físico' => number(v['qty']) - number(p['stock']),
      _ => number(v['qty']),
    };
    final productId = p['sku'].toString();
    final mode = stockMode(p);
    final existingLots = productLots(p);
    Data? chosenLot;
    if (active && incoming && existingLots.isNotEmpty) {
      final options = ['Nuevo lote', for (var i = 0; i < existingLots.length; i++) '${i + 1}. ${existingLots[i]['numeroLote']} · ${existingLots[i]['fechaVencimiento'] ?? ''}'];
      final choice = await choose(context, 'Destino de la entrada', options);
      if (choice == null || !mounted) return;
      final index = options.indexOf(choice) - 1;
      if (index >= 0) chosenLot = Map<String, dynamic>.of(existingLots[index]);
    }
    final d = await form(
      '$type · ${productDisplayName(p)}',
      [
        const F('_quantityHeading', 'Cantidad y costo', type: 'heading'),
        F('qty', 'Cantidad (${p['unit']})', type: 'quantity'),
        if (incoming) const F('cost', 'Costo unitario (S/)', type: 'money'),
        if (incoming) const F('updatePrice', 'Actualizar precio de venta', type: 'switch'),
        if (incoming) const F('newPrice', 'Nuevo precio de venta (S/)', type: 'money', optional: true),
        if (incoming) const F('doc', 'Comprobante', optional: true),
        if (active && incoming && chosenLot == null) ...[
          const F('_lotHeading', 'Lote y vencimiento', type: 'heading'),
          const F('numeroLote', 'Nombre o número de lote'),
          if (stockMode(p) == 'expiry')
            const F('fechaVencimiento', 'Fecha de vencimiento', type: 'date'),
        ],
        const F('_detailsHeading', 'Detalles del movimiento', type: 'heading'),
        if (incoming && s.suppliersEnabled)
          F(
            'supplier',
            'Proveedor',
            optional: true,
            options: ['Sin proveedor', ...s.names('suppliers')],
          ),
        if (!purchase)
          F(
            'reason',
            'Motivo',
            options: incoming
                ? [
                    'Reposición',
                    'Compra de mercancía',
                    'Devolución de cliente',
                    'Ajuste positivo',
                  ]
                : type == 'Salida'
                ? [
                    'Merma',
                    'Uso interno',
                    'Vencimiento',
                    'Daño / rotura',
                    if (s.suppliersEnabled) 'Devolución al proveedor',
                    'Ajuste negativo',
                  ]
                : ['Corrección por conteo'],
          ),
        noteField,
      ],
      initial: {'cost': p['lastPurchaseCost'] ?? p['cost'], 'qty': '1', 'newPrice': p['price'], 'updatePrice': 'No', if (chosenLot != null) 'fechaVencimiento': chosenLot['fechaVencimiento']},
      preview: (v) {
        final colors = Theme.of(context).colorScheme;
        return Card(
          color: colors.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Resumen del movimiento', style: TextStyle(fontWeight: FontWeight.w700, color: colors.onPrimaryContainer)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Stock actual', style: TextStyle(color: colors.onPrimaryContainer)),
                  Text('${p['stock']}', style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: colors.onPrimaryContainer)),
                ])),
                Icon(Icons.arrow_forward, color: colors.onPrimaryContainer),
                const SizedBox(width: 16),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Nuevo stock', style: TextStyle(color: colors.onPrimaryContainer)),
                  Text(qty(number(p['stock']) + delta(v)).toString(), style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: colors.onPrimaryContainer)),
                ])),
              ]),
              if (incoming) ...[
                const Divider(),
                Text('Precio actual: ${money(cents(p['price']))}'),
                Text('Nuevo costo ${active ? 'del lote' : 'promedio'}: ${money(active ? cents(v['cost']) : incomingAverage(p, number(v['qty']), cents(v['cost'])))}'),
                Text('Ganancia bruta estimada por unidad: ${money((v['updatePrice'] == 'Sí' ? cents(v['newPrice']) : cents(p['price'])) - (active ? cents(v['cost']) : incomingAverage(p, number(v['qty']), cents(v['cost']))))}'),
                Text('Costo total: ${money((cents(v['cost']) * number(v['qty'])).round())}', style: TextStyle(color: colors.onPrimaryContainer)),
              ],
              if (type == 'Conteo físico') Text('Escribe el saldo final contado.', style: TextStyle(color: colors.onPrimaryContainer)),
            ]),
          ),
        );
      },
      check: (v) =>
          incoming && (number(v['qty']) <= 0 || number(v['cost']) < 0) ? 'Revisa cantidad y costo' :
          incoming && v['updatePrice'] == 'Sí' && (cents(v['newPrice']) <= 0 || (p['offerEnabled'] == 'Sí' && cents(p['offerPrice']) > cents(v['newPrice'])) || (p['wholesaleEnabled'] == 'Sí' && cents(p['wholesale']) > cents(v['newPrice']))) ? 'Revisa el nuevo precio y los precios de oferta y mayorista' :
          stockMode(p) == 'expiry' &&
              incoming &&
              DateTime.tryParse('${v['fechaVencimiento']}') == null
          ? 'Fecha inválida (AAAA-MM-DD)'
          : delta(v) == 0
          ? 'No hay cambios'
          : delta(v) < 0 && number(p['stock']) + delta(v) < 0
          ? 'Stock insuficiente'
          : null,
      submit: incoming ? 'Registrar entrada' : type == 'Salida' ? 'Registrar salida' : 'Guardar conteo',
      onSave: (d) async {
      List<Data>? selection;
      if (active && !incoming && type == 'Salida') {
        selection = await selectLots(context, p, number(d['qty']));
        if (selection == null) return false;
      }
      return save(() {
      final current = s.product(productId);
      if (current == null || current['archived'] == true || stockMode(current) != mode) throw StateError('El producto cambió. Vuelve a abrir el movimiento.');
      final previousPrice = cents(current['price']);
      s.move(
        current,
        type == 'Conteo físico' ? number(d['qty']) - number(current['stock']) : delta(d),
        stockMovementType(type, d['reason']?.toString()),
        cost: incoming ? cents(d['cost']) : null,
        selectedLots: selection,
        lot: active && incoming
            ? {
                'numeroLote': chosenLot?['numeroLote'] ?? d['numeroLote'],
                'fechaVencimiento': chosenLot?['fechaVencimiento'] ?? d['fechaVencimiento'] ?? '',
                if (chosenLot != null) 'existingSnapshot': lotSnapshot(chosenLot),
              }
            : null,
        supplier: d['supplier'] == 'Sin proveedor'
            ? ''
            : (d['supplier'] ?? '').toString(),
        doc: d['doc'] ?? '',
        note: "${d['reason'] ?? ''} ${d['note'] ?? ''}".trim(),
      );
      if (incoming && d['updatePrice'] == 'Sí') {
        current['price'] = (cents(d['newPrice']) / 100).toStringAsFixed(2);
        s.rows('log').first.addAll({'previousPrice': previousPrice, 'newPrice': cents(current['price'])});
      }
      });
      },
    );
    if (d == null || !mounted) return;
    final updated = s.product(productId);
    if (updated != null) toast("Se actualizó ${productDisplayName(updated)} · ${updated['stock']} ${updated['unit']}");
  }

  @override
  Widget search(String hint) => TextField(
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: const Icon(Icons.search),
    ),
    onSubmitted: (v) {
      if (page == 1) {
        final product = s.product(v.trim());
        if (product != null) {
          /// Agrega un producto al carrito aplicando las restricciones de disponibilidad.
          addProductToCart(product, sound: AppSound.scan);
        }
      }
    },
    onChanged: (v) {
      query = v.trim().toLowerCase();
      productLimit = 12;
      refresh();
    },
  );
  @override
  Widget products({bool inventory = false, bool alert = false}) =>
      ProductsScreen(
        shop: s,
        inventory: inventory,
        alert: alert,
        onLotEdit: (p, lot) => editProductLot(context, s, '${p['sku']}', lot, save),
        onKardex: inventory ? () => go(6) : null,
        onNew: () => editProduct(),
        onReceive: () => scanAction(receive: true),
        onImport: () => run(importProducts),
        onExport: () => run(exportProducts),
        onEdit: (p) => editProduct(product: p),
        onStock: (p) => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => InventoryDetailScreen(
              shop: s,
              sku: '${p['sku']}',
              save: save,
              onEntry: () => stockMovement(p, direction: 'Entrada'),
              onExit: () => stockMovement(p, direction: 'Salida'),
            ),
          ),
        ),
        onEntry: (p) => stockMovement(p, direction: 'Entrada'),
        onExit: (p) => stockMovement(p, direction: 'Salida'),
        onBulk: (ids, all) async {
          if (!await confirm('¿Retirar ${plural(ids.length, 'producto')}?',
              detail: 'Los que tienen ventas o movimientos se archivan; los demás se eliminan.',
              action: 'Retirar', danger: true))
            return false;
          if (all &&
              !await confirm(
                '¿Seguro que quieres retirar todos?',
                detail: 'Te quedarás sin productos activos para vender.',
                action: 'Retirar todos',
                danger: true,
              ))
            return false;
          if (!mounted) return false;
          if (ids.any(cart.containsKey)) {
            toast('Retira los productos del carrito primero');
            return false;
          }
          final ok = await save(() {
            for (final p
                in s
                    .rows('products')
                    .where((p) => ids.contains(p['sku']))
                    .toList()) {
              s.retireProduct(p);
            }
          });
          if (ok && mounted) toast('Se retiraron ${plural(ids.length, 'producto')}', tone: NoticeTone.success);
          return ok;
        },
        onHistory: (p) {
          go(6);
          sku = p['sku'];
        },
        onPhoto: configurePhoto,
        onRestore: (p) async {
          if (await confirm('¿Restaurar la foto original?', action: 'Restaurar', icon: Icons.restore) &&
              await save(() => p['image'] = p['originalImage'])) {
            toast('Se restauró la foto');
          }
        },
        onRetire: retireOne,
        onReactivate: (p) async {
          final ok = await save(() => p['archived'] = false);
          if (ok) toast('Se reactivó ${productDisplayName(p)}');
        },
      );
}

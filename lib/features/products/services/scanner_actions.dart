// GUÍA DE MANTENIMIENTO: Implementación del servicio scanner actions. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
// POS PRO | Flujo de escaneo y asociación de códigos.
import 'package:flutter/material.dart';

import 'package:pos_pro/app/workspace_state.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/scanner/barcode_scanner.dart';
import 'package:pos_pro/shared/widgets/option_picker.dart';

mixin ScannerActionsModule on WorkspaceState {
  Future<Data?> _resolveNewCode(String code) async {
    final choice = await choose(context, 'Código no registrado · $code', [
      'Registrar producto',
      'Vincular producto existente',
      'Agregar presentación vinculada',
      'Continuar escaneando',
    ]);
    if (!mounted || choice == null || choice == 'Continuar escaneando') return null;
    if (choice == 'Registrar producto') {
      await editProduct(code: code);
      return s.product(code);
    }
    final items = s.rows('products').where((p) => p['archived'] != true && (choice == 'Agregar presentación vinculada' || ('${p['barcode'] ?? ''}'.trim().isEmpty && extraCodes(p).isEmpty))).toList();
    if (items.isEmpty) { toast('No hay productos activos'); return null; }
    final labels = [for (final p in items) "${productDisplayName(p)} · ${p['barcode'] ?? ''} [${p['sku']}]"];
    final selected = await choose(context, 'Seleccionar producto', labels);
    if (!mounted || selected == null) return null;
    final index = labels.indexOf(selected);
    if (index < 0) return null;
    final target = items[index];
    if (choice == 'Agregar presentación vinculada') {
      await editProduct(code: code, variantOf: target);
      return s.product(code);
    }
    final id = target['sku'].toString();
    final ok = await save(() {
      if (s.product(code) != null) throw StateError('Código ya registrado');
      final current = s.product(id);
      if (current == null || current['archived'] == true) throw StateError('Producto no disponible');
      if ((current['barcode'] ?? '').toString().trim().isEmpty && extraCodes(current).isEmpty) {
        current['barcode'] = code;
      } else {
        throw StateError('Edita el producto para reemplazar su código');
      }
    });
    return ok ? s.product(code) : null;
  }

  /// Resuelve un código escaneado y dirige al flujo de venta o recepción correspondiente.
  @override
  Future<void> scanAction({bool receive = false, bool purchase = false}) async {
    if (!receive && !purchase && page == 1) {
      final review = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => SaleScannerScreen(
        onCode: (code) async {
          var p = s.product(code);
          if (p == null) p = await _resolveNewCode(code);
          if (!mounted || p == null) return 'Código no agregado';
          if (p['archived'] == true) return 'Producto archivado';
          final id = p['sku'].toString();
          if (['kg','gramo','litro','mililitro','metro'].contains('${p['unit']}'.toLowerCase())) {
            await quantity(p);
            return cart.containsKey(id) ? null : 'Cantidad no agregada';
          }
          if (!stockAvailable(p, (cart[id] ?? 0) + 1)) {
            final action = await choose(context, 'Stock insuficiente · ${p['name']}', ['Registrar entrada', 'Continuar escaneando']);
            if (!mounted || action != 'Registrar entrada') return 'Stock insuficiente';
            await stockMovement(p, direction: 'Entrada');
            if (!mounted) return 'Operación cancelada';
            p = s.product(id);
            if (p == null || !stockAvailable(p, (cart[id] ?? 0) + 1)) return 'Stock insuficiente';
          }
          // El lector ya suena al aceptar el código.
          addProductToCart(p, sound: null);
          return null;
        },
        lines: (redraw) => [for (final code in cart.keys.toList()) cartLine(code, redraw)],
        totalLabel: () => money(total),
        countLabel: () => '${cart.length} productos',
        hasCart: () => cart.isNotEmpty,
        onVariable: variableSale,
      )));
      if (mounted) {
        refresh();
        if (review == true && cart.isNotEmpty) await checkout();
      }
      return;
    }
    final code = await readCode();
    if (code == null || !mounted) return;
    Data? p = s.product(code);
    if (p == null) p = await _resolveNewCode(code);
    if (p == null || !mounted) return;
    final found = p;
    if (found['archived'] == true) {
      toast('Producto archivado. Reactívalo en Productos.');
      return;
    }
    if (receive || purchase) {
      /// Solicita cantidad y datos del movimiento de inventario antes de guardarlo.
      await stockMovement(found, purchase: purchase, direction: 'Entrada');
      return;
    }
    if (page == 1) {
      /// Agrega un producto al carrito aplicando las restricciones de disponibilidad.
      addProductToCart(found);
      return;
    }
    final option = await choose(context, found['name'], [
      'Agregar a venta',
      'Ingresar stock',
      'Ver Kardex',
    ]);
    if (!mounted) return;
    if (option == 'Agregar a venta') {
      /// Agrega un producto al carrito aplicando las restricciones de disponibilidad.
      addProductToCart(found);
      go(1);
    }
    if (option == 'Ingresar stock') await stockMovement(found, direction: 'Entrada');
    if (option == 'Ver Kardex') {
      go(6);
      sku = found['sku'];
    }
  }
}

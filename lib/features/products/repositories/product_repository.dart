// GUÍA DE MANTENIMIENTO: Construye borradores, valida campos y guarda productos. El stock inicial se registra con Shop.move.
// Validaciones y persistencia de productos, sin widgets ni dependencia de _Home.
import 'package:pos_pro/data/classification_repository.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/variants/models/variant_options.dart';

class ProductRepository {
  final Shop shop;
  final CommitChanges commit;
  const ProductRepository(this.shop, this.commit);

  Data draft({Data? original, String code = ''}) => {
    'sku': 'P-${uid().substring(8)}', 'name': '', 'barcode': code, 'stock': '0',
    'min': '0',
    'cost': '0',
    'category': 'Sin categoría',
    'subcategory': 'Sin subcategoría',
    'brand': 'Sin marca', 'unit': shop.names('units').firstOrNull ?? 'Unidad',
    'offerEnabled': 'No',
    'wholesaleEnabled': 'No',
    'allowBackorder': 'No',
    'publish': 'Sí',
    ...?original,
    // Los registros antiguos con precio mayorista activo no deben perderlo al migrar.
    if (original != null &&
        original['wholesaleEnabled'] == null &&
        cents(original['wholesale']) > 0)
      'wholesaleEnabled': 'Sí',
  };

  String? validate(Data value, {String? originalSku}) {
    if ((value['name'] ?? '').toString().trim().isEmpty)
      return 'Ingresa el nombre';
    if ((value['sku'] ?? '').toString().trim().isEmpty) return 'Ingresa el SKU';
    if (originalSku != null && value['sku'] != originalSku)
      return 'No puedes cambiar el SKU de un producto existente';
    for (final key in [
      'cost',
      'price',
      'min',
      if (originalSku == null) 'stock',
    ]) {
      final raw = (value[key] ?? '').toString().trim();
      final pattern = (key == 'min' || key == 'stock')
          ? r'^\d{1,8}([.,]\d{1,3})?$'
          : r'^\d{1,8}([.,]\d{1,2})?$';
      if (!RegExp(pattern).hasMatch(raw)) return 'Revisa el campo $key';
    }
    if (cents(value['price']) <= 0) return 'El precio debe ser positivo';
    if (value['wholesaleEnabled'] == 'Sí' &&
        (cents(value['wholesale']) <= 0 ||
            number(value['wholesaleMin']) <= 0 ||
            cents(value['wholesale']) > cents(value['price'])))
      return 'Revisa el precio y la cantidad mayorista';
    if (value['offerEnabled'] == 'Sí' &&
        (cents(value['offerPrice']) <= 0 ||
            cents(value['offerPrice']) > cents(value['price'])))
      return 'Revisa el precio de oferta';
    if (number(value['max']) > 0 && number(value['max']) < number(value['min']))
      return 'Revisa los límites de stock';
    final previous = originalSku == null ? null : shop.product(originalSku);
    final mode = stockMode(value);
    final oldMode = previous == null ? 'simple' : stockMode(previous);
    if (!['simple', 'lots', 'expiry'].contains(mode)) return 'Modo de stock inválido';
    if (mode != oldMode) {
      if (mode != 'simple' && shop.data['lotsEnabled'] != true)
        return 'Activa lotes en Ajustes';
      if (previous != null && mode == 'simple' && trackedUnits(previous) > 0)
        return 'Existen lotes con saldo';
      if (previous != null && mode != 'simple' && number(previous['stock']) < 0)
        return 'Regulariza el saldo negativo';
    }
    final pending = previous == null ? lotUnits(value['stock']) : lotUnits(previous['stock']) - trackedUnits(previous);
    if (mode == 'expiry' && previous != null && productLots(previous).any((l) => lotUnits(l['cantidad']) > 0 && DateTime.tryParse('${l['fechaVencimiento'] ?? ''}') == null)) return 'Regulariza las fechas de los lotes existentes antes de activar vencimientos';
    if (mode != 'simple' && pending > 0) {
      if ('${value['_initialLot'] ?? ''}'.trim().isEmpty) return 'Ingresa el número de lote';
      if (mode == 'expiry') {
        final raw = '${value['_initialExpiry'] ?? ''}';
        final parsed = DateTime.tryParse(raw);
        if (parsed == null || parsed.toIso8601String().substring(0, 10) != raw)
          return 'Selecciona una fecha de vencimiento válida';
      }
    }
    final barcode = '${value['barcode'] ?? ''}'.trim();
    if (RegExp(r'[;,\n]').hasMatch(barcode)) return 'Ingresa un solo código de barras';
    final alternatives = extraCodes(value);
    if (alternatives.any((c) => previous == null || !extraCodes(previous).contains(c))) return 'Solo se permite un código nuevo por referencia';
    if (alternatives.toSet().length != alternatives.length ||
        alternatives.contains(value['barcode']) ||
        alternatives.contains(value['sku']))
      return 'Hay códigos alternativos repetidos';
    for (final code in productCodes(value)) {
      final other = shop.product(code);
      if (other != null && other['sku'] != originalSku)
        return 'Código o SKU ya registrado: $code';
    }
    final category = value['category']?.toString() ?? 'Sin categoría';
    if (category != 'Sin categoría' &&
        shop.find('categories', category) == null)
      return 'Selecciona una categoría válida';
    if (value['subcategory'] != null &&
        value['subcategory'] != 'Sin subcategoría' &&
        !shop
            .rows('subcategories')
            .any(
              (r) =>
                  r['name'] == value['subcategory'] && r['parent'] == category,
            ))
      return 'Selecciona una subcategoría de la categoría elegida';
    if (value['brand'] != 'Sin marca' &&
        shop.find('brands', value['brand'].toString()) == null)
      return 'Selecciona una marca válida';
    if (shop.find('units', value['unit'].toString()) == null)
      return 'Selecciona una unidad válida';
    return null;
  }

  /// La edición conserva el stock real y el Kardex. El stock inicial se registra como movimiento.
  Future<Data?> save(Data draft, {String? originalSku}) async {
    final value = Map<String, dynamic>.of(draft)..remove('_photoSpec');
    if (validate(value, originalSku: originalSku) != null) return null;
    Data? result;
    final ok = await commit(() { result = persist(value, originalSku: originalSku); });
    return ok ? result : null;
  }
  // La relación es independiente de las existencias y se guarda en la misma transacción.
  Future<Data?> saveLinked(Data draft, {String? originalSku, String? linkTarget, bool unlink = false}) async {
    Data? result;
    final ok = await commit(() {
      final value = Map<String, dynamic>.of(draft)..remove('_photoSpec');
      final rows = shop.rows('products');
      String group(Data p) => productGroup(p);
      final old = originalSku == null ? null : shop.product(originalSku);
      final target = linkTarget == null ? null : shop.product(linkTarget);
      final targetGroup = group(target ?? value);
      value.addAll(attributeChanges(resolvedAttributes(shop, value)));
      final issue = unlink && linkTarget == null ? null : linkedPresentationIssue(
        rows, value, group: targetGroup, previous: old, shop: shop,
        changedGroup: old != null && group(old) != targetGroup,
      );
      if (issue != null) throw StateError(issue);
      if (unlink && old != null) {
        final key = group(old);
        final remaining = rows.where((p) => p['sku'] != originalSku && group(p) == key).toList();
        final next = remaining.length <= 1 ? null : '${remaining.first['sku']}';
        for (final p in remaining) { p['variantParent'] = next; }
        value['variantParent'] = null;
      }
      if (linkTarget != null) {
        final target = shop.product(linkTarget);
        if (target == null || target['archived'] == true || target['sku'] == value['sku']) throw StateError('Producto no disponible');
        final targetKey = group(target);
        final oldKey = old == null ? group(value) : group(old);
        if (!unlink && oldKey != targetKey) {
          final targetMembers = rows.where((p) => group(p) == targetKey && p['archived'] != true);
          final targetPresentations = targetMembers.map((p) => presentationKey(p, shop: shop)).toSet();
          final moving = rows.where((p) => group(p) == oldKey && p['sku'] != value['sku'] && p['archived'] != true);
          if (moving.any((p) => targetPresentations.contains(presentationKey(p, shop: shop)))) {
            throw StateError('Los grupos contienen variantes repetidas');
          }
          for (final member in rows.where((p) => group(p) == oldKey).toList()) {
            member['variantParent'] = targetKey;
          }
        }
        value['variantParent'] = targetKey;
      }
      result = persist(value, originalSku: originalSku);
      // Solo clasificación común; nunca modificar precios, stock ni lotes.
      final saved = result!;
      final key = group(saved);
      for (final member in shop.rows('products')) {
        if (group(member) != key || member['sku'] == saved['sku']) continue;
        for (final field in ['category', 'subcategory', 'brand']) {
          member[field] = saved[field];
        }
      }
    });
    return ok ? result : null;
  }

  Data persist(Data value, {String? originalSku}) {
    value.addAll(attributeChanges(resolvedAttributes(shop, value)));
    Data? result;
    {
      final issue = validate(value, originalSku: originalSku);
      if (issue != null) throw StateError(issue);
      if (originalSku != null) {
        final previous = shop.product(originalSku);
        if (previous == null) throw StateError('El producto ya no existe');
        value['stock'] = previous['stock'];
        final lots = productLots(previous).map((l) => Map<String, dynamic>.of(l)).toList();
        final pending = lotUnits(previous['stock']) - trackedUnits(previous);
        value['lots'] = lots;
        final mode = stockMode(value);
        if (mode != stockMode(previous)) shop.setStockMode(previous, mode);
        value['stockMode'] = stockMode(previous);
        value['lotsActive'] = tracksLots(previous);
        // Clasifica saldo existente; no es una entrada ni modifica el Kardex.
        if (mode != 'simple' && pending > 0) {
          lots.add({
            'numeroLote': '${value['_initialLot']}'.trim(),
            'fechaIngreso': date(),
            'fechaVencimiento': mode == 'expiry' ? value['_initialExpiry'] : '',
            'cantidad': qty(pending / 1000),
            'costoUnitario': inventoryCost(previous).round(),
          });
        }
        value.remove('_initialLot');
        value.remove('_initialExpiry');
        value['max'] = previous['max'];
        value['allowBackorder'] = previous['allowBackorder'];
        value['expiry'] = previous['expiry'];
        if (!value.containsKey('originalImage'))
          previous.remove('originalImage');
        final oldPrice = cents(previous['price']);
        final oldCost = cents(previous['cost']);
        if (cents(value['cost']) != oldCost) {
          value['averageCostCents'] = cents(value['cost']).toDouble();
        } else if (previous.containsKey('averageCostCents')) {
          value['averageCostCents'] = previous['averageCostCents'];
        }
        for (final key in ['size', 'color', 'variantType', 'variantValue']) {
          if (!value.containsKey(key)) previous.remove(key);
        }
        previous.addAll(value);
        if (oldPrice != cents(previous['price']) || oldCost != cents(previous['cost'])) {
          shop.rows('log').insert(0, {
            'syncId': newOperationId(), 'at': stamp(), 'sku': previous['sku'],
            'name': previous['name'], 'type': 'Cambio de precio/costo',
            'delta': '0', 'balance': previous['stock'], 'unit': previous['unit'],
            'cost': cents(previous['cost']), 'previousCost': oldCost,
            'previousPrice': oldPrice, 'newPrice': cents(previous['price']),
            'note': 'Edición de producto', 'supplier': '', 'doc': '',
          });
        }
        result = previous;
      } else {
        final initialStock = number(value['stock']);
        value['stock'] = '0';
        final mode = stockMode(value);
        final initialLot = value.remove('_initialLot');
        final initialExpiry = value.remove('_initialExpiry');
        shop.setStockMode(value, mode);
        shop.rows('products').add(value);
        if (initialStock > 0) shop.move(value, initialStock, 'Inicial',
          lot: mode == 'simple' ? null : {
            'numeroLote': initialLot.toString().trim(),
            'fechaVencimiento': mode == 'expiry' ? initialExpiry : '',
          });
        result = value;
      }
    }
    return result;
  }

}

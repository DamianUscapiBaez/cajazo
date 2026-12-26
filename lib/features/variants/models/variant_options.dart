// Adaptador de variantes: reutiliza los campos existentes, sin migrar el stock.
import 'package:pos_pro/data/store.dart';

const noVariant = 'Sin especificar';
String variantText(Object? value) {
  final text = (value ?? '').toString().trim();
  return text == noVariant ? '' : text;
}

/// Solo interpreta coincidencias inequívocas de presentaciones antiguas.
String assignedVariantType(Shop shop, Data product) {
  final stored = variantText(product['variantType']);
  if (stored.isNotEmpty) return stored;
  final value = variantText(product['variantValue']);
  if (value.isEmpty) return '';
  final matches = shop.rows('variantValues')
      .where((row) => variantText(row['name']).toLowerCase() == value.toLowerCase())
      .map((row) => variantText(row['type']))
      .where((type) => type.isNotEmpty).toSet();
  if (matches.length == 1) return matches.single;
  if (matches.isNotEmpty) return '';
  final normalized = value.toLowerCase();
  if (RegExp(r'^\d+(?:[.,]\d+)?\s*(?:g|kg|mg)$').hasMatch(normalized)) return 'Peso';
  if (RegExp(r'^\d+(?:[.,]\d+)?\s*(?:ml|l)$').hasMatch(normalized)) return 'Capacidad';
  return '';
}

List<String> enabledVariantTypes(Shop shop) => defaultVariantValues.keys
    .where((type) => variantTypeEnabled(shop.data, type)).toList();

List<String> variationOptions(Shop shop, String type) => shop.rows('variantValues')
    .where((row) => row['type'] == type && row['status'] != 'Inactivo')
    .map((row) => variantText(row['name'])).where((name) => name.isNotEmpty).toSet().toList();

Map<String, String> resolvedAttributes(Shop shop, Data product) {
  final attributes = productAttributes(product);
  if (product['variantAttributes'] is! Map && attributes.containsKey('')) {
    final inferred = assignedVariantType(shop, product);
    if (inferred.isNotEmpty) attributes[inferred] = attributes.remove('')!;
  }
  return attributes;
}

String presentationKey(Data product, {Shop? shop}) {
  String norm(Object? value) => variantText(value).toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  final attributes = shop == null ? productAttributes(product) : resolvedAttributes(shop, product);
  final entries = [for (final e in attributes.entries) '${norm(e.key)}:${norm(e.value)}',
    if (norm(product['size']).isNotEmpty) 'talla:${norm(product['size'])}',
    if (norm(product['color']).isNotEmpty) 'color:${norm(product['color'])}']..sort();
  return entries.join(' | ');
}

/// Valida nuevas referencias o cambios de combinación. Los datos anteriores,
/// aunque tengan duplicados, permanecen editables sin modificar la variante.
String? linkedPresentationIssue(Iterable<Data> rows, Data draft, {
  required String group, Data? previous, bool changedGroup = false, Shop? shop,
}) {
  final others = rows.where((p) => p['archived'] != true &&
      p['sku'] != draft['sku'] && productGroup(p) == group).toList();
  if (others.isEmpty) return null;
  final key = presentationKey(draft, shop: shop);
  if (previous != null && !changedGroup && presentationKey(previous, shop: shop) == key) return null;
  if (key.isEmpty) return 'Selecciona una variante para distinguir este producto.';
  if (others.any((p) => presentationKey(p, shop: shop) == key)) {
    return 'Ya existe una variante con esta combinación. Elige otra.';
  }
  return null;
}

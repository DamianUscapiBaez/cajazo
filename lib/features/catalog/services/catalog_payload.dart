// GUÍA DE MANTENIMIENTO: Implementación del servicio catalog payload. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
import 'package:pos_pro/data/store.dart';

/// Selecciona los campos que se exponen al catálogo público.
Data publicCatalogPayload(Data company, List<Data> products) => {
  'name': company['name']?.toString() ?? 'Mi negocio',
  'tagline': company['tagline']?.toString() ?? '',
  'whatsapp': (company['whatsapp'] ?? company['phone'] ?? '')
      .toString()
      .replaceAll(RegExp(r'[^0-9]'), ''),
  'products': [
    for (final p in products)
      if (p['archived'] != true && p['publish'] != 'No')
        {
          'name': productDisplayName(p),
          'group': productGroup(p),
          'groupName': p['name'],
          'price': cents(p['price']),
          'category': p['category'],
          'unit': p['unit'],
          'image': p['image'] ?? '',
        },
  ],
};

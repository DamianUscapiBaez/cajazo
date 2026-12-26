// GUÍA DE MANTENIMIENTO: Implementación del servicio product import service. Revisa sus funciones públicas y sus llamadas antes de cambiar el comportamiento.
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';

/// Importa dentro de la transacción del llamador; vuelve a validar el CSV.
class ProductImportService {
  final Shop shop;
  const ProductImportService(this.shop);

  List<Data> preview(String raw) => parseProducts(raw, shop);

  void apply(String raw) {
    final result = preview(raw);
    for (final p in result) {
      for (final key in ['category', 'brand']) {
        final target = key == 'brand' ? 'brands' : 'categories';
        if (shop.find(target, p[key]) == null)
          shop.rows(target).add({'name': p[key]});
      }
      final stock = number(p['stock']);
      p['stock'] = '0';
      p['stockMode'] = 'simple';
      p['lotsActive'] = false;
      shop.rows('products').add(p);
      if (stock > 0) shop.move(p, stock, 'Inicial', note: 'Importación CSV');
    }
  }
}

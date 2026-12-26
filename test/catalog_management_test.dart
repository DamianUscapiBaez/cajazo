import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/main.dart';
import 'package:pos_pro/data/store.dart';

void main() {
  test('Eliminar solo un producto libre y archivar los que tienen stock', () {
    final s = Shop();
    final a = <String, dynamic>{'sku': 'A', 'stock': '0'};
    final b = <String, dynamic>{'sku': 'B', 'stock': '4'};
    s.rows('products').addAll([a, b]);
    s.retireProduct(a);
    expect(s.rows('products'), [b]);
    s.retireProduct(b);
    expect(b['archived'], true);
    expect(s.rows('products').length, 1);
    expect(b['stock'], '4');
  });
  test(
    'Catalogo excluye archivados, originales, costos y registros privados',
    () {
      final payload = publicCatalogPayload(
        {'name': 'Mercado', 'ruc': '12345678901'},
        [
          {
            'name': 'A',
            'price': '2',
            'cost': '1',
            'image': 'new',
            'originalImage': 'old',
            'sku': 'a',
          },
          {'name': 'B', 'price': '3', 'archived': true},
          {'name': 'C', 'price': '4', 'publish': 'No'},
        ],
      );
      final published = payload['products'] as List;
      expect(published.length, 1);
      expect(published.first['image'], 'new');
      expect(published.first.containsKey('cost'), false);
      expect(published.first.containsKey('originalImage'), false);
      expect(payload.containsKey('ruc'), false);
    },
  );
}

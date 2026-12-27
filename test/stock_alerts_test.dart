import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/notifications/stock_alerts.dart';

void main() {
  test('Avisa agotado y stock bajo, no exceso', () {
    final shop = Shop();
    shop.data['products'] = <Data>[
      {'sku': 'A', 'name': 'Arroz', 'stock': 2, 'min': 5},
      {'sku': 'B', 'name': 'Azúcar', 'stock': 0, 'min': 5},
      {'sku': 'C', 'name': 'Leche', 'stock': 50, 'min': 5, 'max': 20},
      {'sku': 'D', 'name': 'Sal', 'stock': 10, 'min': 5},
    ];
    expect(stockWarnings(shop).keys, ['A', 'B']);
    expect(stockMessage([('Arroz', 'Stock bajo')]), ('Arroz', 'Stock bajo'));
    expect(stockMessage([for (var i = 1; i < 8; i++) ('P$i', 'Agotado')]),
      ('7 productos por revisar',
        'P1: Agotado\nP2: Agotado\nP3: Agotado\nP4: Agotado\nP5: Agotado\ny 2 más'));
  });
}

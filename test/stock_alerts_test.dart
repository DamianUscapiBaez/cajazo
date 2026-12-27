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
    final notices = stockWarnings(shop);
    expect(notices['A']!.title, 'Queda poco: Arroz');
    expect(notices['A']!.detail, 'Te quedan 2 y tu mínimo es 5.');
    expect(notices['B']!.title, 'Se agotó Azúcar');
    expect(stockMessage(notices.values.toList()),
      ('2 productos por reponer o revisar', 'Azúcar: agotado\nArroz: quedan 2'));
  });
}

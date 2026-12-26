import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';

void main() {
  test('Entradas simples conservan el costo promedio y el costo histórico', () async {
    final shop = Shop();
    final p = <String, dynamic>{'sku':'C1','name':'Gaseosa','stock':'0','cost':'2','price':'4','unit':'Unidad'};
    shop.rows('products').add(p);
    await shop.commit(() {
      shop.move(p, 10, 'Entrada', cost: 200);
      shop.move(p, 20, 'Entrada', cost: 300);
      expect(inventoryCost(p), closeTo(8000 / 30, 0.000001));
      expect(p['lastPurchaseCost'], '3.00');
      shop.move(p, -3, 'Salida');
      expect(shop.rows('log').first['totalCost'], 800);
      expect(p['stock'], '27');
      expect(p['price'], '4');
    });
  });
  test('FIFO respeta ingreso incluso si otro lote vence antes', () async {
    final shop = Shop();
    final p = <String,dynamic>{'sku':'C2','name':'Leche','stock':'0','cost':'2','unit':'Unidad'};
    shop.rows('products').add(p);
    shop.setLotsEnabled(true);
    shop.setStockMode(p, 'lots');
    await shop.commit(() {
      shop.move(p, 2, 'Entrada', cost: 200, lot: {'numeroLote':'A','fechaVencimiento':'2099-12-31'});
      shop.move(p, 2, 'Entrada', cost: 300, lot: {'numeroLote':'B','fechaVencimiento':'2098-12-31'});
      shop.move(p, -3, 'Salida');
      expect(shop.rows('log').first['totalCost'], 700);
    });
  });
}

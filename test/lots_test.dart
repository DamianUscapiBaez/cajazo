import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';

void main() {
  test('FEFO descuenta primero el lote más próximo', () async {
    final shop = Shop();
    final p = <String,dynamic>{'sku':'P1','name':'Producto','stock':'0','cost':'2','unit':'Unidad'};
    shop.rows('products').add(p);
    shop.setLotsEnabled(true);
    shop.setStockMode(p, "expiry");
    await shop.commit(() {
      shop.move(p, 4, 'Entrada', lot: {'numeroLote':'B','fechaVencimiento':'2099-12-31'});
      shop.move(p, 3, 'Entrada', lot: {'numeroLote':'A','fechaVencimiento':'2098-12-31'});
      shop.move(p, -4, 'Salida');
    });
    expect(p['stock'], '3');
    expect(productLots(p).first['cantidad'], '3');
    expect(productLots(p).last['cantidad'], '0');
  });
  test('venta no consume lote vencido y desactivar conserva stock', () async {
    final shop = Shop();
    final p = <String,dynamic>{'sku':'P1','name':'Producto','stock':'0','cost':'2','unit':'Unidad'};
    shop.rows('products').add(p);
    shop.setLotsEnabled(true);
    shop.setStockMode(p, "expiry");
    await shop.commit(() => shop.move(p, 2, 'Entrada', lot: {'numeroLote':'A','fechaVencimiento':'2000-01-01'}));
    expect(stockAvailable(p, 1), false);
    shop.setLotsEnabled(false);
    expect(p['stock'], '2');
    await shop.commit(() => shop.move(p, -1, 'Salida'));
    shop.setLotsEnabled(true);
    shop.setStockMode(p, "expiry");
    expect(trackedUnits(p), 1000);
    expect(stockAvailable(p, 1), false);
  });
}

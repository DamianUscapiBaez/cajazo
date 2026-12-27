import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/sales/models/checkout_amounts.dart';

void main() {
  test('Descuentos de importe y porcentaje, con validación estricta', () {
    expect(checkoutDiscount(6630, '10', percent: true), 663);
    expect(checkoutDiscount(6630, '6,30', percent: false), 630);
    expect(checkoutDiscount(6630, '101', percent: true), isNull);
    expect(checkoutDiscount(6630, '66.30', percent: false), isNull);
    expect(checkoutDiscount(6630, 'abc', percent: false), isNull);
  });

  test('Pago mixto: solo importes positivos y resto exacto', () {
    final draft = mixedAmounts({'Efectivo': '50', 'Yape': '16,30', 'Plin': ''})!;
    expect(draft, {'Efectivo': 5000, 'Yape': 1630});
    expect(amountSum(draft), 6630);
    expect(remainingFor(6630, {'Efectivo': 5000}, 'Yape'), 1630);
    expect(mixedAmounts({'Efectivo': '50', 'Yape': '-1'}), isNull);
    expect(mixedAmounts({'Efectivo': 'error'}), isNull);
  });

  test('El vuelto sale de lo que hay en la caja', () {
    // Caja en cero, venta de S/ 12 y billete de S/ 20: faltan los S/ 8.
    expect(missingChange(received: 2000, due: 1200, inBox: 0), 800);
    expect(missingChange(received: 2000, due: 1200, inBox: 300), 500);
    expect(missingChange(received: 2000, due: 1200, inBox: 800), 0);
    expect(missingChange(received: 1200, due: 1200, inBox: 0), 0);
  });

  test('El sencillo agregado cuadra la caja', () {
    final shop = Shop();
    shop.rows('products').add({'sku': 'A', 'name': 'Tari', 'price': '4', 'cost': '2', 'stock': '10', 'unit': 'Unidad'});
    shop.rows('sessions').add({'box': 'Caja principal', 'opening': 0, 'cash': 0, 'total': 0});
    shop.cashMove('Caja principal', 800, 'Sencillo para vuelto', type: 'Ingreso');
    shop.sell({'A': 3}, 'Caja principal', 'Administrador', 'Público general',
      {'Efectivo': 1200}, discount: 0, received: 2000);
    // 8 de sencillo + 20 recibidos - 8 de vuelto.
    expect(shop.session('Caja principal')!['cash'], 2000);
    expect(shop.session('Caja principal')!['total'], 1200);
  });
}

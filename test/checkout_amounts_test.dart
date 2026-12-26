import 'package:flutter_test/flutter_test.dart';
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
}

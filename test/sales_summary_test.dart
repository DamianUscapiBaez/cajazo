import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/features/reports/models/sales_summary.dart';

void main() {
  test('Indicadores calculados desde ventas, sin mezclar medidas', () {
    final summary = SalesSummary.from([
      {'total': 900, 'discount': 100, 'at': '2026-12-20 10:00',
        'payments': {'Efectivo': 500, 'Yape': 400},
        'lines': [
          {'name': 'Aceite', 'unit': 'Litro', 'qty': .5, 'cost': 200},
          {'name': 'Pan', 'unit': 'Unidad', 'qty': 2, 'cost': 100},
        ]},
      {'total': 100, 'at': '2026-12-20 11:00', 'payments': {},
        'lines': [{'name': 'Pan', 'unit': 'Unidad', 'qty': 1, 'cost': 50}]},
    ]);
    expect(summary.total, 1000);
    expect(summary.average, 500);
    expect(summary.profit, 650);
    expect(summary.margin, 65);
    expect(summary.discounts, 100);
    expect(summary.collected, 900);
    expect(summary.quantities, {'Litro': .5, 'Unidad': 3});
    expect(summary.peakHour, '10');
  });
  test('No divide por cero en un período vacío', () {
    final summary = SalesSummary.from([]);
    expect(summary.average, 0);
    expect(summary.margin, 0);
    expect(summary.peakHour, isNull);
  });
}

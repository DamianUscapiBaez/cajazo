// Cálculos de reportes independientes de la interfaz. Importes en céntimos.
import 'package:pos_pro/data/store.dart';

class SalesSummary {
  final int total, cost, discounts, count;
  final Map<String, int> payments, hours;
  final Map<String, num> quantities, ranking;

  const SalesSummary({
    required this.total, required this.cost, required this.discounts,
    required this.count, required this.payments, required this.hours,
    required this.quantities, required this.ranking,
  });

  int get profit => total - cost;
  int get average => count == 0 ? 0 : (total / count).round();
  double get margin => total == 0 ? 0 : profit * 100 / total;
  int get collected => payments.values.fold(0, (a, b) => a + b);
  String? get peakHour => (hours.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value))).firstOrNull?.key;

  factory SalesSummary.from(List<Data> sales) {
    int total = 0, cost = 0, discounts = 0;
    final payments = <String, int>{}, hours = <String, int>{};
    final quantities = <String, num>{}, ranking = <String, num>{};
    for (final sale in sales) {
      final amount = number(sale['total']).round();
      total += amount;
      discounts += number(sale['discount']).round();
      final time = DateTime.tryParse('${sale['at']}');
      if (time != null) {
        final hour = time.hour.toString().padLeft(2, '0');
        hours.update(hour, (v) => v + amount, ifAbsent: () => amount);
      }
      for (final raw in (sale['lines'] as List? ?? [])) {
        final line = raw as Map;
        cost += number(line['cost']).round();
        final unit = (line['unit'] ?? 'Unidad').toString();
        final amount = number(line['qty']);
        final label = '${line['name']} · $unit';
        // No mezclar kilos, litros y unidades en un único contador.
        quantities.update(unit, (v) => v + amount, ifAbsent: () => amount);
        ranking.update(label, (v) => v + amount, ifAbsent: () => amount);
      }
      for (final entry in (sale['payments'] as Map? ?? {}).entries) {
        final method = entry.key.toString();
        final amount = number(entry.value).round();
        payments.update(method, (v) => v + amount, ifAbsent: () => amount);
      }
    }
    return SalesSummary(total: total, cost: cost, discounts: discounts,
      count: sales.length, payments: payments, hours: hours,
      quantities: quantities, ranking: ranking);
  }
}

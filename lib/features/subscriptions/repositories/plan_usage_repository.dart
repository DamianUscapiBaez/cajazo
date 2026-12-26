import 'package:pos_pro/data/store.dart';

import '../models/plan.dart';

/// Adaptador de solo lectura: usa las colecciones existentes, sin duplicar
/// registros ni crear contadores que se desincronicen con ventas o productos.
class PlanUsageRepository {
  final Shop shop;
  const PlanUsageRepository(this.shop);

  PlanUsage read({DateTime? now}) {
    final day = (now ?? DateTime.now()).toIso8601String().substring(0, 10);
    return PlanUsage(
      salesToday: shop.rows('sales').where((row) {
        final at = (row['at'] ?? '').toString();
        return at.startsWith(day);
      }).length,
      activeProducts: shop.rows('products')
          .where((row) => row['archived'] != true).length,
    );
  }
}

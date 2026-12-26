import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/subscriptions/models/plan.dart';
import 'package:pos_pro/features/subscriptions/repositories/plan_usage_repository.dart';

void main() {
  test('Local permite un dispositivo y no impone cupo de ventas/productos', () {
    final plan = plans.singleWhere((p) => p.id == PlanId.local);
    expect(plan.allowsNewDevice(0), isTrue);
    expect(plan.allowsNewDevice(1), isFalse);
    expect(plan.allowsNewDevice(2), isFalse);
    expect(plan.allowsSale(100000), isTrue);
    expect(plan.allowsProduct(100000), isTrue);
    expect(plan.allowsWebOrder(0), isFalse);
    expect(plan.cloud, isFalse);
  });

  test('Los límites comerciales se calculan en el borde exacto', () {
    final free = plans.singleWhere((p) => p.id == PlanId.free);
    expect(free.allowsSale(4), isTrue);
    expect(free.allowsSale(5), isFalse);
    expect(free.allowsProduct(9), isTrue);
    expect(free.allowsProduct(10), isFalse);
    expect(free.allowsWebOrder(4), isTrue);
    expect(free.allowsWebOrder(5), isFalse);
    final monthly = plans.singleWhere((p) => p.id == PlanId.cloudMonthly);
    expect(monthly.allowsProduct(199), isTrue);
    expect(monthly.allowsProduct(200), isFalse);
  });

  test('Uso real: filtra ventas por fecha y productos archivados', () {
    final shop = Shop();
    shop.rows('sales').addAll([
      {'at': '2026-12-21 09:00'},
      {'at': '2026-12-21 11:00'},
      {'at': '2026-12-20 23:59'},
      {'at': null},
    ]);
    shop.rows('products').addAll([
      {'sku': 'A'},
      {'sku': 'B', 'archived': true},
      {'sku': 'C', 'archived': false},
    ]);
    final repo = PlanUsageRepository(shop);
    final usage = repo.read(now: DateTime(2026, 12, 21));
    expect(usage.salesToday, 2);
    expect(usage.activeProducts, 2);
    expect(shop.rows('sales').length, 4);
    expect(shop.rows('products').length, 3);
    shop.rows('products').last['archived'] = true;
    expect(repo.read().activeProducts, 1);
  });
}

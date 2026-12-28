import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/subscriptions/screens/license_sheet.dart';
import 'package:pos_pro/services/license/license_service.dart';
import 'package:runia/runia.dart';

void main() {
  test('Sin Runia configurado nada se limita', () {
    expect(licensingEnabled, isFalse);
    expect(LicenseService.instance.canSell(Shop()), isTrue);
  });

  test('La gracia cuenta solo las ventas posteriores a la instalación', () {
    final shop = Shop();
    shop.rows('sales').addAll([
      {'id': 1, 'at': '2026-12-20 10:00'}, {'id': 2, 'at': '2026-12-27 10:00'},
      {'id': 3, 'at': '2026-12-28 09:00'},
    ]);
    expect(salesSince(shop, '2026-12-27 09:59'), 2);
  });

  test('Cada situación decide si se puede vender', () {
    final now = DateTime(2026, 12, 27, 12);
    RuniaLicense at({String status = 'active', int days = 10, int check = 15, bool trial = true}) =>
      RuniaLicense.fromClaims({
        'sub': 'x', 'status': status, 'trial': trial, 'max_installations': 2,
        'license_expires_at': now.add(Duration(days: days)).millisecondsSinceEpoch ~/ 1000,
        'exp': now.add(Duration(days: check)).millisecondsSinceEpoch ~/ 1000,
      }, now);
    expect(at().status, RuniaStatus.trial);
    expect(at().daysLeft, 10);
    expect(at(trial: false).status, RuniaStatus.active);
    expect(at(days: 0).status, RuniaStatus.expired);
    expect(at(check: 0).status, RuniaStatus.offline);
    expect(at(status: 'suspended').status, RuniaStatus.blocked);
    expect([at(days: -1), at(check: -1), at(status: 'suspended')].any((l) => l.canOperate), isFalse);
  });

  test('Un plan incompleto se ignora', () {
    expect(RuniaPlan.parse({'code': 'x', 'name': 'X'}), isNull);
    final plan = RuniaPlan.parse({'code': 'anual', 'name': 'Anual', 'price_minor': 20000,
      'currency': 'PEN', 'cycle': 'yearly', 'devices': 2, 'features': ['Copia en la nube', 3]})!;
    expect(planPrice(plan), 'S/ 200.00 al año');
    expect(plan.features, ['Copia en la nube']);
    expect(planTitle(plan), 'Plan Anual');
    expect(planTitle(const RuniaPlan(code: 'x', name: 'Plan mensual', price: 1)), 'Plan mensual');
  });

  testWidgets('Los planes se ven en un celular angosto y se pueden elegir', (tester) async {
    tester.view..physicalSize = const Size(320, 640)..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    RuniaPlan? chosen;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: PlanOptions(
      current: 'mensual', onChoose: (p) => chosen = p, plans: const [
        RuniaPlan(code: 'mensual', name: 'Mensual', price: 2000),
        RuniaPlan(code: 'anual', name: 'Anual con nombre muy largo para probar', price: 20000,
          cycle: 'yearly', devices: 2, features: ['Copia en la nube']),
      ])))));
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Tu plan actual'), findsOneWidget);
    await tester.tap(find.text('S/ 200.00 al año'));
    expect(chosen?.code, 'anual');
  });
}

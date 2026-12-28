import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/subscriptions/screens/license_gate.dart';
import 'package:pos_pro/features/subscriptions/screens/license_sheet.dart';
import 'package:pos_pro/services/license/license_service.dart';
import 'package:runia/runia.dart';

void main() {
  test('Sin Runia configurado nada se limita', () {
    expect(licensingEnabled, isFalse);
    expect(LicenseService.instance.canSell(Shop()), isTrue);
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

  test('Un error de Runia no se confunde con falta de clave', () {
    final service = LicenseService()..problem = const RuniaException('product', 'x');
    expect(licenseText(service, Shop(workspace: 'cuenta')).$1, 'Tu prueba gratis no empezó');
    service.problem = const RuniaException('needs_key', 'x');
    expect(licenseText(service, Shop(workspace: 'cuenta')).$1, 'Activa tu plan');
  });

  test('La prueba del equipo dura 15 días y no depende de Internet', () {
    final from = DateTime(2026, 12, 27, 12);
    RuniaLicense on(Duration later) => LicenseService.localTrial(from.millisecondsSinceEpoch, from.add(later));
    expect(on(Duration.zero).daysLeft, 15);
    expect(on(const Duration(days: 14, hours: 23)).canOperate, isTrue);
    expect(on(const Duration(days: 15)).status, RuniaStatus.expired);
  });

  test('El modo gratis cuenta las ventas de hoy y los productos activos', () {
    final shop = Shop();
    shop.rows('sales').addAll([{'at': '2026-12-27 10:00'}, {'at': '2026-12-27 11:00', 'voided': true}, {'at': '2026-12-26 10:00'}]);
    shop.rows('products').addAll([{'sku': 'a'}, {'sku': 'b', 'archived': true}]);
    expect(salesOn(shop, '2026-12-27'), 2);
    expect(activeProducts(shop), 1);
    final service = LicenseService();
    expect(service.isFree(shop), isTrue);
    expect(service.isFree(Shop(workspace: 'cuenta')), isFalse);
  });

  testWidgets('La bienvenida sale una vez y luego se entra', (tester) async {
    tester.view..physicalSize = const Size(320, 640)..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> pump(bool started, Shop shop) async {
      await tester.pumpWidget(MaterialApp(home: LicenseGate(key: UniqueKey(), shop: shop,
        service: _FakeService(started), builder: () => const Text('DENTRO'))));
      await tester.pump();
    }
    await pump(true, Shop());
    expect(find.text('Tu prueba gratis empezó'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Empezar'));
    await tester.pump();
    expect(find.text('DENTRO'), findsOneWidget);
    await pump(false, Shop());
    expect(find.text('DENTRO'), findsOneWidget);
    final used = Shop()..rows('sales').add({'id': 1, 'at': '2026-12-20 10:00'});
    await pump(true, used);
    expect(find.text('DENTRO'), findsOneWidget);
  });
}

class _FakeService extends LicenseService {
  final bool started;
  _FakeService(this.started);
  @override
  Future<bool> open(Shop shop) async => started;
}

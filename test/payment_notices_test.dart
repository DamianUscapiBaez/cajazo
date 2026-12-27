import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/sales/screens/checkout_screen.dart';
import 'package:pos_pro/services/payments/payment_notices.dart';

void main() {
  PaymentNotice pay(String id, int cents, [String app = 'yape']) =>
      PaymentNotice(id: id, app: app, cents: cents, at: DateTime.now(), sender: 'Ana P.', code: '849');

  test('Solo calza el mismo método y el mismo importe', () {
    final all = [pay('a', 1500), pay('b', 1400), pay('c', 1500, 'plin')];
    expect(matchingPayments(all, 'yape', 1500).map((p) => p.id), ['a']);
    expect(matchingPayments(all, 'yape', 1500, except: {'a'}), isEmpty);
  });

  testWidgets('Un pago que llega mientras se cobra confirma la venta', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var arrived = <PaymentNotice>[];
    await tester.pumpWidget(MaterialApp(home: CheckoutScreen(
      shop: Shop(), subtotal: 1500, discount: 0, note: '', credit: false,
      lines: [{'name': 'Producto', 'qty': 1, 'unit': 'Unidad', 'amount': 1500}],
      ensureOpen: (_) async => false, arrivals: () async => arrived)));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Yape'));
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Tomar foto'), findsOneWidget);
    arrived = [pay('a', 1400)];
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(find.text('Esperabas S/ 15.00 por Yape.'), findsOneWidget);
    arrived = [pay('a', 1400), pay('b', 1500)];
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(find.text('Llegó S/ 15.00 de Ana P.'), findsOneWidget);
    expect(tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value, isTrue);
    expect(find.text('Tomar foto'), findsNothing);
  });
}

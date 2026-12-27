import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/sales/screens/checkout_screen.dart';
import 'package:pos_pro/features/sales/widgets/pending_payments.dart';
import 'package:pos_pro/services/payments/payment_notices.dart';
import 'package:pos_pro/services/payments/payment_watch.dart';

void main() {
  PaymentNotice pay(String id, int cents, [String app = 'yape']) =>
      PaymentNotice(id: id, app: app, cents: cents, 
        at: DateTime.now().subtract(Duration(milliseconds: 9000 - cents)), sender: 'Ana P.', code: '849');

  test('El importe exacto va primero y no se mezclan Yape y Plin', () {
    final all = [pay('a', 3000), pay('b', 500), pay('c', 500, 'plin')];
    expect(paymentsFor(all, 'yape', 500).map((p) => p.id), ['b', 'a']);
    expect(paymentsFor(all, 'yape', 500, except: {'b'}).map((p) => p.id), ['a']);
  });

  test('Avisa lo que llega después de abrir, una sola vez', () async {
    var found = <PaymentNotice>[pay('a', 500)];
    final told = <String>[];
    final watch = PaymentWatch((fresh) => told.add(arrivalMessage(fresh)),
      source: () async => [...found]);
    await watch.check();
    expect(told, isEmpty);
    expect(watch.pending, hasLength(1));
    found = [...found, pay('b', 1000)];
    await watch.check();
    await watch.check();
    expect(told, ['Llegó S/ 10.00 de Ana P. por Yape']);
    PaymentNotices.checkoutOpen = true;
    found = [...found, pay('c', 700)];
    await watch.check();
    PaymentNotices.checkoutOpen = false;
    expect(told, hasLength(1)); // El cobro ya lo muestra.
    expect(watch.pending, hasLength(3));
    watch.dispose();
  });

  testWidgets('Pagan dos a la vez: muestra ambos y no elige solo', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shop = Shop();
    shop.rows('sessions').add({'box': 'Caja principal', 'cash': 1000, 'total': 0});
    Data? sold;
    var arrived = <PaymentNotice>[];
    await tester.pumpWidget(MaterialApp(theme: style(false), home: CheckoutScreen(
      shop: shop, subtotal: 500, discount: 0, note: '', credit: false,
      lines: [{'name': 'Producto', 'qty': 1, 'unit': 'Unidad', 'amount': 500}],
      ensureOpen: (_) async => true, arrivals: () async => arrived,
      onComplete: (draft) async { sold = draft; return false; })));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Yape'));
    await tester.pump(const Duration(seconds: 4));
    arrived = [pay('a', 3000), pay('b', 500), pay('c', 900)];
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    bool checked() => tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value!;
    expect(find.text('S/ 30.00 de Ana P.'), findsOneWidget);
    expect(find.text('S/ 5.00 de Ana P.'), findsOneWidget);
    expect(checked(), isFalse);
    await tester.tap(find.text('Es este'));
    await tester.pump();
    expect(checked(), isTrue);
    await tester.tap(find.text('Cambiar'));
    await tester.pump();
    expect(checked(), isFalse);
    // 25 soles de vuelto no alcanzan con 10 en caja; 4 soles sí.
    await tester.tap(find.text('Dar vuelto').first);
    await tester.pump();
    expect(checked(), isFalse);
    await tester.tap(find.text('Dar vuelto').last);
    await tester.pump();
    expect(find.text('Dale S/ 4.00 de vuelto en efectivo.'), findsOneWidget);
    await tester.tap(find.textContaining('Confirmar venta'));
    await tester.pumpAndSettle();
    expect(sold!['overpaid'], {'Yape': 400});
  });
}

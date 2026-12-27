import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/sales/screens/checkout_screen.dart';

void main() {
  testWidgets('Revisa orden sin caja abierta y activa solo medios elegidos', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shop = Shop();
    bool asked = false;
    await tester.pumpWidget(MaterialApp(theme: style(false), home: CheckoutScreen(
      shop: shop, subtotal: 6630, discount: 0, note: '', credit: false,
      lines: [{'name': 'Producto', 'qty': 1, 'unit': 'Unidad', 'amount': 6630}],
      ensureOpen: (_) async { asked = true; return false; },
    )));
    expect(asked, isFalse);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Mixto'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Yape'), findsNothing);
    await tester.tap(find.widgetWithText(FilterChip, 'Yape'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Efectivo'), '50');
    final rest = find.widgetWithText(OutlinedButton, 'Resto').last;
    await tester.ensureVisible(rest);
    await tester.tap(rest);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Yape'), findsOneWidget);
    expect(find.text('Mostrar QR de Yape'), findsOneWidget);
    expect(find.text('Mostrar QR de Plin'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

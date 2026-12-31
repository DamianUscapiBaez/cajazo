import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/products/widgets/product_card.dart';
import 'package:pos_pro/services/sync/cloud_copy.dart';
import 'package:pos_pro/shared/number_input.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

String type(DecimalInput input, String from, String to) => input.formatEditUpdate(
  TextEditingValue(text: from), TextEditingValue(text: to)).text;

void main() {
  test('Un importe no acepta puntos repetidos, letras ni decimales de más', () {
    final input = DecimalInput();
    expect(type(input, '', '4'), '4');
    expect(type(input, '4', '4.'), '4.');
    expect(type(input, '4.', '4..'), '4.');
    expect(type(input, '4.8', '4.8.'), '4.8');
    expect(type(input, '4.8', '4,80'), '4,80');
    expect(type(input, '4.80', '4.805'), '4.80');
    expect(type(input, '4', '4a'), '4');
    // Un valor antiguo mal escrito se puede borrar.
    expect(type(input, '4.8...', '4.8..'), '4.8..');
  });

  test('El código que crea Cajita no se muestra como código comercial', () {
    expect(commercialCodes({'barcode': 'POS1798418782067848'}), isEmpty);
    expect(commercialCodes({'barcode': '7751271011', 'extraCodes': 'POS-A'}), ['7751271011', 'POS-A']);
  });

  test('El error al eliminar la cuenta dice la causa', () {
    expect(accountDeletionIssue(Exception('SocketException: x'), 'a@b.c'), contains('Internet'));
    expect(accountDeletionIssue(const PostgrestException(message: 'x', code: 'PGRST202'), 'a@b.c'),
      allOf(contains('PGRST202'), contains('a@b.c')));
  });

  testWidgets('La ficha cabe en un celular angosto y la variante no repite el nombre', (tester) async {
    tester.view..physicalSize = const Size(320, 640)..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    void none() {}
    Widget card(bool child) => ProductCard(shop: Shop(), child: child, inventory: true, alert: false,
      product: {'sku': 'POS1', 'barcode': 'POS1', 'name': 'leche normal', 'category': 'lácteos',
        'price': '4.40', 'stock': '12', 'unit': 'Unidad'},
      onEntry: none, onExit: none, onEdit: none, onStock: none, onHistory: none, onPhoto: none,
      onRestore: none, onRetire: none, onReactivate: none);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: Column(children: [card(false), card(true)])))));
    expect(tester.takeException(), isNull);
    expect(find.text('12 unidades'), findsNWidgets(2));
    expect(find.textContaining('POS1'), findsNothing);
    expect(find.text('lácteos'), findsOneWidget);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/directories/repositories/contact_repository.dart';
import 'package:pos_pro/features/directories/widgets/quick_client_sheet.dart';

void main() {
  testWidgets('El alta rápida conserva el formulario y devuelve el cliente guardado', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shop = Shop();
    var fail = true;
    final repo = ContactRepository(shop, (edit) async {
      if (fail) return false;
      await shop.commit(edit);
      return true;
    });
    String? selected;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      FilledButton(onPressed: () async {
        selected = await showQuickClientSheet(context, repo);
      }, child: const Text('Abrir cliente'))))));
    await tester.tap(find.text('Abrir cliente'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Cliente de prueba');
    await tester.ensureVisible(find.text('Guardar cliente'));
    await tester.tap(find.text('Guardar cliente'));
    await tester.pumpAndSettle();
    expect(find.text('No se guardó el contacto. Intenta nuevamente.'), findsOneWidget);
    expect(find.text('Cliente de prueba'), findsOneWidget);
    expect(shop.rows('customers'), isEmpty);
    expect(selected, isNull);
    fail = false;
    await tester.tap(find.text('Guardar cliente'));
    await tester.pumpAndSettle();
    expect(selected, 'Cliente de prueba');
    expect(shop.rows('customers').single['name'], selected);
    expect(find.byType(QuickClientSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

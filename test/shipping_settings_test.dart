import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/main.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  test('Preferencias de rótulos persisten y no alteran el historial', () async {
    final db = await databaseFactoryMemory.openDatabase('shipping-prefs');
    addTearDown(db.close);
    final shop = Shop()..db = db;
    await shop.commit(() {
      shop.rows('shippingLabels').add({
        'id': 'ENV-1', 'recipient': 'Ana', 'format': 'A6', 'showDni': 'No',
      });
      shop.data['shippingLabelSettings'] = {
        'format': 'A4', 'showContact': 'Sí', 'showDni': 'Sí',
      };
    });
    final restored = Shop()..db = db;
    restored.data = await restored.readData(db);
    expect(shippingLabelPreferences(restored.data)['format'], 'A4');
    expect(restored.rows('shippingLabels').single['format'], 'A6');
    expect(restored.rows('shippingLabels').single['showDni'], 'No');
    final old = initialData()..remove('shippingLabelSettings');
    final copied = decodeBackup(jsonEncode(old));
    expect(shippingLabelPreferences(copied), shippingLabelDefaults);
  });

  testWidgets('Configuración de rótulos abre desde abajo', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shop = Shop();
    await tester.pumpWidget(PosProApp(store: shop));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Menú'));
    await tester.pumpAndSettle();
    final shipping = find.text('Rótulos');
    await tester.scrollUntilVisible(shipping, 120,
      scrollable: find.descendant(of: find.byType(BottomSheet),
        matching: find.byType(Scrollable)).first);
    await tester.tap(shipping);
    await tester.pumpAndSettle();
    expect(find.text('Historial'), findsOneWidget);
    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    expect(find.text('Historial de rótulos'), findsOneWidget);
    await tester.tap(find.text('Nuevo rótulo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configuración de rótulos'));
    await tester.pumpAndSettle();
    final bottom = find.byType(BottomSheet);
    expect(bottom, findsOneWidget);
    final showDni = find.descendant(of: bottom,
      matching: find.widgetWithText(SwitchListTile, 'Mostrar DNI'));
    await tester.ensureVisible(showDni);
    await tester.tap(showDni);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar configuración'));
    await tester.pumpAndSettle();
    expect(shippingLabelPreferences(shop.data)['showDni'], 'Sí');
    expect(shop.rows('shippingLabels'), isEmpty);
    expect(tester.takeException(), isNull);
  });
}

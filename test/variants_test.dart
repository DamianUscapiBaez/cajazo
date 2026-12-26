import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:pos_pro/main.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:pos_pro/features/variants/screens/variants_screen.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  test('Versión anterior: conserva tallas y colores existentes', () {
    final old = initialData()
      ..remove('sizesEnabled')
      ..remove('colorsEnabled')
      ..remove('variantTypesEnabled')
      ..remove('productSizes')
      ..remove('productColors')
      ..remove('variantTypes');
    old['products'] = [
      {'sku': 'A', 'name': 'Polo', 'size': '42', 'color': 'Turquesa'}
    ];
    final migrated = decodeBackup(jsonEncode(old));
    final shop = Shop()..data = migrated;
    expect(shop.data['sizesEnabled'], false);
    expect(shop.data['colorsEnabled'], false);
    expect(shop.names('productSizes'), contains('42'));
    expect(shop.names('productColors'), contains('Turquesa'));
    expect(variantSummary(shop, shop.product('A')!), '42 · Turquesa');
    shop.data['sizesEnabled'] = true;
    expect(variantSummary(shop, shop.product('A')!), '42 · Turquesa');
    shop.data['colorsEnabled'] = true;
    expect(variantSummary(shop, shop.product('A')!), '42 · Turquesa');
  });

  test('Configuración persistente y aislada por negocio', () async {
    final db = await databaseFactoryMemory.openDatabase('variants');
    final shop = Shop(workspace: 'negocio-a')..db = db;
    await shop.commit(() {
      shop.data['sizesEnabled'] = true;
      shop.rows('productSizes').add({'name': '42'});
      shop.rows('productColors').add({'name': 'Turquesa', 'hex': '14B8A6'});
    });
    final reopened = Shop(workspace: 'negocio-a')..db = db;
    reopened.data = await reopened.readData(db);
    expect(reopened.data['sizesEnabled'], true);
    expect(reopened.names('productSizes'), contains('42'));
    expect(reopened.find('productColors', 'Turquesa')!['hex'], '14B8A6');
    final other = Shop(workspace: 'negocio-b')..db = db;
    other.data = await other.readData(db);
    expect(other.data['sizesEnabled'], false);
    expect(other.names('productSizes'), isNot(contains('42')));
    await db.close();
  });

  testWidgets('Activar tallas y agregar opción mediante modal', (tester) async {
    tester.view.physicalSize = const Size(390, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final shop = Shop();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: VariantSettingsScreen(
      shop: shop,
      onSave: (edit) async { await shop.commit(edit); return true; },
      onBack: () {},
    ))));
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(shop.data['sizesEnabled'], true);
    expect(shop.data['colorsEnabled'], false);
    await tester.ensureVisible(find.text('Agregar talla'));
    await tester.tap(find.text('Agregar talla'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '42');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(shop.names('productSizes'), contains('42'));
  });

  testWidgets('Producto muestra únicamente los selectores habilitados', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final shop = Shop()..data['sizesEnabled'] = true;
    await tester.pumpWidget(PosProApp(store: shop));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Inventario').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear producto'));
    await tester.pumpAndSettle();
    expect(find.text('Talla (opcional)'), findsOneWidget);
    expect(find.text('Color (opcional)'), findsNothing);
  });
}

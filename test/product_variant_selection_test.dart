import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/app/theme.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/products/repositories/product_repository.dart';
import 'package:pos_pro/features/products/widgets/product_variant_fields.dart';
import 'package:pos_pro/features/variants/models/variant_options.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  test('Peso de envase no se confunde con unidad, lotes ni precio', () async {
    final db = await databaseFactoryMemory.openDatabase('weight-packages');
    addTearDown(db.close);
    final shop = Shop(workspace: 'acestore')..db = db;
    Future<bool> commit(void Function() write) async {
      try {
        await shop.commit(write);
        return true;
      } on StateError {
        return false;
      }
    }
    await shop.commit(() {
      shop.setLotsEnabled(true);
      shop.data[variantPreferenceKey('Peso')] = true;
      shop.rows('variantValues').addAll([
        {'name': '150 g', 'type': 'Peso'},
        {'name': '350 g', 'type': 'Peso'},
      ]);
    });
    final repo = ProductRepository(shop, commit);
    Data package(String sku, String weight, String price, String stock) =>
        repo.draft()..addAll({
          'sku': sku, 'barcode': '789' + sku, 'name': 'Ace',
          'variantType': 'Peso', 'variantValue': weight, 'unit': 'Unidad',
          'cost': '2', 'price': price, 'stock': stock,
          'stockMode': 'expiry', '_initialLot': 'LOTE-' + sku,
          '_initialExpiry': '2099-12-31',
        });
    final a = (await repo.saveLinked(package('150', '150 g', '3', '12')))!;
    final b = (await repo.saveLinked(package('350', '350 g', '6', '8'),
      linkTarget: '150'))!;
    expect(productGroup(a), productGroup(b));
    expect(productDisplayName(a), 'Ace · 150 g');
    expect(productDisplayName(b), 'Ace · 350 g');
    expect(shop.lineTotal(a, 1), 300);
    expect(shop.lineTotal(b, 1), 600);
    expect(a['unit'], 'Unidad');
    expect(b['unit'], 'Unidad');
    await shop.commit(() => shop.move(shop.product('150')!, -1, 'Venta'));
    expect(number(shop.product('150')!['stock']), 11);
    expect(number(shop.product('350')!['stock']), 8);
    expect(trackedUnits(shop.product('150')!), 11000);
    expect(trackedUnits(shop.product('350')!), 8000);
    expect(await repo.saveLinked(package('duplicate', '150 g', '3', '1'),
      linkTarget: '150'), isNull);

    final reopened = Shop(workspace: 'acestore')..db = db;
    reopened.data = await reopened.readData(db);
    expect(reopened.product('789150')!['variantValue'], '150 g');
    expect(reopened.product('789350')!['price'], '6');
    expect(number(reopened.product('789350')!['stock']), 8);
    expect(variationOptions(reopened, 'Peso'), containsAll(['150 g', '350 g']));
  });

  test('Presentaciones anteriores se reconocen sin cambiar su contenido', () {
    final shop = Shop();
    expect(assignedVariantType(shop, {'variantValue': '150g'}), 'Peso');
    expect(assignedVariantType(shop, {'variantValue': '180 g'}), 'Peso');
    expect(assignedVariantType(shop, {'variantValue': '500 ml'}), 'Capacidad');
    expect(assignedVariantType(shop, {'variantValue': 'Edición especial'}), '');
    expect(assignedVariantType(shop, {'variantType': 'Sabor', 'variantValue': 'Limón'}), 'Sabor');
  });

  testWidgets('Seleccionar y crear peso desde el producto', (tester) async {
    final shop = Shop()..data[variantPreferenceKey('Peso')] = true;
    shop.rows('variantValues').insert(0, {'name': '150 g', 'type': 'Peso'});
    final product = <String, dynamic>{'unit': 'Unidad'};
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(false),
      home: Scaffold(body: StatefulBuilder(builder: (context, setState) =>
        SingleChildScrollView(child: ProductVariantFields(
          shop: shop, product: product,
          onSaveOption: (write) async { await shop.commit(write); return true; },
          onChanged: (changes) => setState(() => product.addAll(changes)),
          onConfigure: () {},
        )),
      )),
    ));
    await tester.tap(find.text('Seleccionar peso'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('150 g'));
    await tester.pumpAndSettle();
    expect(product['variantType'], 'Peso');
    expect(product['variantValue'], '150 g');
    expect(product['unit'], 'Unidad');
    await tester.tap(find.byTooltip('Agregar peso'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '350 g');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(product['variantValue'], '350 g');
    expect(variationOptions(shop, 'Peso'), contains('350 g'));
    expect(product['unit'], 'Unidad');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:pos_pro/features/products/repositories/product_repository.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/variants/models/variant_options.dart';

void main() {
  test('Persiste peso y aroma con stock y lotes separados', () async {
    final db = await databaseFactoryMemory.openDatabase('multi-attributes');
    addTearDown(db.close);
    final shop = Shop(workspace: 'multi')..db = db;
    await shop.commit(() => shop.setLotsEnabled(true));
    final repo = ProductRepository(shop, (write) async {
      try { await shop.commit(write); return true; } on StateError { return false; }
    });
    Data draft(String sku, String aroma) => repo.draft()..addAll({
      'sku': sku, 'name': 'Ace', 'barcode': 'code-$sku', 'unit': 'Unidad',
      'price': '3', 'cost': '2', 'stock': '5', 'stockMode': 'expiry',
      '_initialLot': 'lot-$sku', '_initialExpiry': '2099-12-31',
      ...attributeChanges({'Peso': '150 g', 'Aroma': aroma}),
    });
    expect(await repo.saveLinked(draft('A', 'Limón')), isNotNull);
    expect(await repo.saveLinked(draft('B', 'Floral'), linkTarget: 'A'), isNotNull);
    expect(await repo.saveLinked(draft('C', 'Limón'), linkTarget: 'A'), isNull);
    await shop.commit(() => shop.move(shop.product('A')!, -1, 'Venta'));
    final reopened = Shop(workspace: 'multi')..db = db;
    reopened.data = await reopened.readData(db);
    expect(productAttributes(reopened.product('A')!), {'Peso': '150 g', 'Aroma': 'Limón'});
    expect(trackedUnits(reopened.product('A')!), 4000);
    expect(trackedUnits(reopened.product('B')!), 5000);
  });

  test('Combina atributos y conserva el formato anterior', () {
    final shop = Shop();
    final old = <String, dynamic>{'name': 'Ace', 'variantValue': '150 g'};
    expect(resolvedAttributes(shop, old), {'Peso': '150 g'});
    final product = <String, dynamic>{'name': 'Ace', 'unit': 'Unidad',
      ...attributeChanges({'Peso': '150 g', 'Aroma': 'Limón'})};
    expect(productAttributes(product), {'Peso': '150 g', 'Aroma': 'Limón'});
    expect(productDisplayName(product), contains('150 g'));
    expect(productDisplayName(product), contains('Limón'));
    expect(product['unit'], 'Unidad');
    expect(presentationKey(product), presentationKey(attributeChanges({'Aroma': 'Limón', 'Peso': '150 g'})));
    expect(presentationKey(product), isNot(presentationKey(attributeChanges({'Peso': '150 g', 'Aroma': 'Floral'}))));
    expect(productAttributes(attributeChanges({})), isEmpty);
  });
}

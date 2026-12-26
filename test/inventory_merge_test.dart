import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  test('Compra desde entrada persiste en el mismo Kardex', () async {
    final db = await databaseFactoryMemory.openDatabase('unified-inventory');
    addTearDown(db.close);
    final shop = Shop()..db = db;
    await shop.commit(() {
      final p = <String,dynamic>{
        'sku': 'A', 'name': 'Café', 'stock': '0', 'cost': '4.50',
        'price': '6', 'unit': 'Unidad', 'barcode': '77512345',
      };
      shop.rows('products').add(p);
      shop.move(p, 40, stockMovementType('Entrada', 'Compra de mercancía'),
        cost: 450, supplier: 'Distribuidora', doc: 'F001-3');
    });
    final restored = Shop()..db = db;
    restored.data = await restored.readData(db);
    expect(restored.product('A')!['stock'], '40');
    final row = restored.rows('log').single;
    expect(row['type'], 'Compra');
    expect(row['cost'], 450);
    expect(row['doc'], 'F001-3');
    expect(row['supplier'], 'Distribuidora');
    expect(restored.rows('sessions'), isEmpty);
    expect(stockMovementType('Entrada', 'Reposición'), 'Entrada');
    expect(stockMovementType('Salida', 'Merma'), 'Salida');
  });

  test('Etiquetas excluyen SKU interno y conservan códigos alternativos', () {
    final p = <String,dynamic>{'sku':'P-001','barcode':'12345',
      'extraCodes':'12345; 54321'};
    expect(labelCodes(p), {'12345','54321'});
    expect(productCodes(p), {'P-001','12345','54321'});
    expect(labelCodes({'sku':'P-002'}), isEmpty);
  });
}

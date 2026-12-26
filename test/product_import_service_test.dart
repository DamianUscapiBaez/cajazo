import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/products/services/product_import_service.dart';

void main() {
  test('Importación independiente registra stock y Kardex una sola vez', () async {
    final shop = Shop();
    final service = ProductImportService(shop);
    const csv = 'sku,name,price,stock\nIMPORT-1,Cafe,5,3';
    expect(service.preview(csv).length, 1);
    expect(shop.product('IMPORT-1'), isNull);
    await shop.commit(() => service.apply(csv));
    expect(number(shop.product('IMPORT-1')!['stock']), 3);
    expect(shop.rows('log').length, 1);
    await expectLater(shop.commit(() => service.apply(csv)), throwsFormatException);
    expect(number(shop.product('IMPORT-1')!['stock']), 3);
    expect(shop.rows('log').length, 1);
  });
}

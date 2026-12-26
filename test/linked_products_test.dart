import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/catalog/services/catalog_payload.dart';

void main() {
  test('Presentaciones vinculadas conservan lotes y stock independientes', () {
    final shop = Shop();
    shop.setLotsEnabled(true);
    final a = <String,dynamic>{'sku':'A','name':'Crema','variantValue':'180 g','stock':'0','cost':'2','price':'12','unit':'Unidad'};
    final b = <String,dynamic>{'sku':'B','variantParent':'A','name':'Crema','variantValue':'360 g','stock':'0','cost':'3','price':'20','unit':'Unidad'};
    shop.rows('products').addAll([a,b]);
    for (final p in [a,b]) {
      shop.setStockMode(p,'expiry');
      shop.move(p, 5, 'Entrada', lot: {'numeroLote':'L1','fechaVencimiento':'2099-12-31'});
    }
    expect(productGroup(a), productGroup(b));
    shop.move(a,-2,'Venta');
    expect(number(a['stock']),3);
    expect(number(b['stock']),5);
    expect(trackedUnits(a),3000);
    expect(trackedUnits(b),5000);
    final payload = publicCatalogPayload({}, [a,b]);
    final products = payload['products'] as List;
    expect(products[0]['group'],products[1]['group']);
    expect(products[0]['name'], 'Crema · 180 g');
  });
}

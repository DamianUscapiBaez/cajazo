import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/data/classification_repository.dart';
import 'package:pos_pro/features/products/repositories/product_repository.dart';

void main() {
  test('Renombrar y eliminar categoría conserva SKU y stock', () async {
    final shop = Shop();
    shop.rows('subcategories').add({'name': 'Básicos', 'parent': 'General'});
    shop.rows('products').add({'sku': 'A', 'name': 'Polo', 'category': 'General', 'subcategory': 'Básicos', 'stock': '5'});
    final repo = ClassificationRepository(shop, (edit) async {await shop.commit(edit); return true;});
    expect(await repo.upsert(ClassificationKind.category, 'Ropa', original: 'General'), true);
    expect(shop.product('A')!['category'], 'Ropa');
    expect(shop.find('subcategories', 'Básicos')!['parent'], 'Ropa');
    expect(await repo.remove(ClassificationKind.category, {'Ropa'}), true);
    expect(shop.product('A')!['category'], 'Sin categoría');
    expect(shop.product('A')!['subcategory'], 'Sin subcategoría');
    expect(shop.product('A')!['stock'], '5');
    expect(shop.rows('subcategories'), isEmpty);
  });

  test('Subcategoría editada propaga su categoría; unidad en uso no se elimina', () async {
    final shop = Shop();
    shop.rows('categories').add({'name': 'Ropa'});
    shop.rows('subcategories').add({'name': 'Básicos', 'parent': 'General'});
    shop.rows('products').add({'sku': 'A', 'name': 'Polo', 'category': 'General', 'subcategory': 'Básicos', 'stock': '5', 'unit': 'Unidad'});
    final repo = ClassificationRepository(shop, (edit) async {await shop.commit(edit); return true;});
    expect(await repo.upsert(ClassificationKind.subcategory, 'Polos', original: 'Básicos', parent: 'Ropa'), true);
    expect(shop.product('A')!['category'], 'Ropa');
    expect(shop.product('A')!['subcategory'], 'Polos');
    expect(repo.deletionIssue(ClassificationKind.unit, {'Unidad'}), isNotNull);
  });

  test('Producto nuevo registra entrada, edición conserva stock y códigos únicos', () async {
    final shop = Shop();
    final repo = ProductRepository(shop, (edit) async {await shop.commit(edit); return true;});
    final draft = repo.draft()..addAll({'sku': 'A', 'name': 'Polo', 'price': '10', 'cost': '3', 'stock': '5'});
    final product = await repo.save(draft);
    expect(product, isNotNull);
    expect(shop.product('A')!['stock'], '5');
    expect(shop.rows('log').length, 1);
    final edited = repo.draft(original: product)..addAll({'name': 'Polo azul', 'stock': '999'});
    expect(await repo.save(edited, originalSku: 'A'), isNotNull);
    expect(shop.product('A')!['stock'], '5');
    expect(repo.validate(repo.draft()..addAll({'sku': 'A', 'name': 'Duplicado', 'price': '5'})), isNotNull);
  });
}

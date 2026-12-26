import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:pos_pro/data/classification_repository.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/features/categories/screens/categories_screen.dart';

void main() {
  ClassificationRepository makeRepo(Shop shop) => ClassificationRepository(
    shop, (edit) async { await shop.commit(edit); return true; },
  );

  test('Alta de categoría y subcategorías en una sola escritura', () async {
    final shop = Shop();
    var writes = 0;
    final repo = ClassificationRepository(shop, (edit) async {
      writes++;
      await shop.commit(edit);
      return true;
    });
    expect(await repo.upsertCategoryTree('Ropa', ['Polos', 'Pantalones']), isTrue);
    expect(writes, 1);
    expect(repo.names(ClassificationKind.subcategory, parent: 'Ropa'),
      unorderedEquals(['Polos', 'Pantalones']));
    expect(await repo.upsertCategoryTree('Otro', ['Duplicado', ' duplicado ']), isFalse);
    expect(await repo.upsertCategoryTree('Otro', ['polos']), isFalse);
    expect(repo.names(ClassificationKind.category), isNot(contains('Otro')));
    expect(writes, 1);
  });

  test('Renombrar rama principal y añadir hijos conserva referencias', () async {
    final shop = Shop();
    final repo = makeRepo(shop);
    await repo.upsertCategoryTree('Ropa', ['Polos']);
    shop.rows('products').add({'sku': 'A', 'name': 'Polo', 'stock': '5', 'category': 'Ropa', 'subcategory': 'Polos'});
    expect(await repo.upsertCategoryTree('Moda', ['Pantalones'], original: 'Ropa'), isTrue);
    expect(shop.product('A')!['category'], 'Moda');
    expect(shop.product('A')!['stock'], '5');
    expect(repo.names(ClassificationKind.subcategory, parent: 'Moda'),
      unorderedEquals(['Polos', 'Pantalones']));
  });

  test('Borrado mixto conserva mercancía y Kardex', () async {
    final shop = Shop();
    final repo = makeRepo(shop);
    await repo.upsertCategoryTree('Ropa', ['Polos']);
    await repo.upsertCategoryTree('Calzado', ['Botas']);
    shop.rows('products').addAll([
      {'sku': 'A', 'name': 'Polo', 'stock': '5', 'category': 'Ropa', 'subcategory': 'Polos'},
      {'sku': 'B', 'name': 'Bota', 'stock': '2', 'category': 'Calzado', 'subcategory': 'Botas'},
    ]);
    shop.rows('log').add({'sku': 'A', 'qty': 5, 'type': 'Entrada'});
    expect(await repo.removeTreeSelection({'Ropa'}, {'Botas'}), isTrue);
    expect(shop.product('A')!['category'], 'Sin categoría');
    expect(shop.product('A')!['subcategory'], 'Sin subcategoría');
    expect(shop.product('B')!['category'], 'Calzado');
    expect(shop.product('B')!['subcategory'], 'Sin subcategoría');
    expect(shop.product('A')!['stock'], '5');
    expect(shop.rows('log').length, 1);
  });

  testWidgets('Crear árbol en un modal y mostrar sus ramas', (tester) async {
    tester.view.physicalSize = const Size(400, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final shop = Shop()..data['subcategoriesEnabled'] = true;
    final repo = makeRepo(shop);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: CategoriesScreen(repo: repo))));
    await tester.tap(find.text('Nueva categoría'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Ropa');
    final child = find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField)).last;
    await tester.enterText(child, 'Polos');
    await tester.tap(find.byTooltip('Agregar subcategoría al borrador'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.names(ClassificationKind.subcategory, parent: 'Ropa'), ['Polos']);
    expect(find.text('Ropa'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

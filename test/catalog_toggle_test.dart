import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_pro/app/app_features.dart';
import 'package:pos_pro/data/store.dart';
import 'package:pos_pro/main.dart';
import 'package:pos_pro/services/documents/documents.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  test('Preferencias de catálogo se conservan sin ocultar el módulo', () async {
    final db = await databaseFactoryMemory.openDatabase('catalog-prefs');
    addTearDown(db.close);
    final shop = Shop()..db = db;
    await shop.commit(() {
      shop.data['catalogEnabled'] = false; // copia de una versión anterior
      shop.data['catalogStockOnly'] = true;
      shop.data['company']['catalogLink'] = 'https://example.com/?catalog=1';
      shop.rows('products').add({
        'sku': 'A', 'name': 'Café', 'stock': '1', 'publish': 'No',
      });
    });
    final restored = Shop()..db = db;
    restored.data = await restored.readData(db);
    expect(restored.catalogEnabled, isTrue);
    expect(restored.catalogStockOnly, isTrue);
    expect(restored.rows('products').single['publish'], 'No');
    expect(restored.data['company']['catalogLink'], 'https://example.com/?catalog=1');
    final copied = Shop()..data = decodeBackup(jsonEncode(restored.data));
    expect(copied.catalogStockOnly, isTrue);
  });

  test('Una copia antigua recibe el valor predeterminado', () {
    final old = initialData()..remove('catalogStockOnly');
    final restored = Shop()..data = decodeBackup(jsonEncode(old));
    expect(restored.catalogStockOnly, isFalse);
  });

  testWidgets('El catálogo se abre desde el menú principal en móvil', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final shop = Shop()..data['catalogEnabled'] = false;
    shop.rows('products').add({
      'sku': 'A', 'barcode': '001', 'name': 'Café', 'category': 'Bebidas',
      'price': '5', 'cost': '3', 'stock': '1', 'min': '1', 'unit': 'Unidad',
    });
    await tester.pumpWidget(PosProApp(store: shop));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Menú'));
    await tester.pumpAndSettle();
    final menu = find.byType(BottomSheet);
    final catalog = find.descendant(of: menu, matching: find.text('Catálogo'));
    await tester.scrollUntilVisible(catalog, 140, scrollable: find.descendant(of: menu, matching: find.byType(Scrollable)).first);
    await tester.tap(catalog);
    await tester.pumpAndSettle();
    expect(find.text('Diseño del PDF'), findsOneWidget);
    // Sin dominio, la publicación web permanece oculta.
    expect(AppFeatures.webCatalog, isFalse);
    expect(find.text('Enlace público del catálogo'), findsNothing);
    // El diseño elegido queda guardado.
    await tester.ensureVisible(find.text('Minimalista'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minimalista'));
    await tester.pumpAndSettle();
    expect(shop.data['catalogTemplate'], 'Minimal');
    await tester.ensureVisible(find.byTooltip('Verde'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Verde'));
    await tester.pumpAndSettle();
    expect(shop.data['catalogAccent'], 0xff28796e);
    expect(tester.takeException(), isNull);
  });

  test('PDF permanece habilitado en pruebas nativas', () {
    expect(AppFeatures.pdfAvailable, isTrue);
    expect(AppFeatures.enablePdfWeb, isTrue);
  });
}
